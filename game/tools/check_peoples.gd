extends SceneTree
## The peoples (design 3; systems/peoples.gd, world format 14): the data, each trait doing
## what it says through the machinery it hangs off, saves and older worlds, who arrives as
## what, determinism, and the world's invariants. tests/test_peoples.py runs it:
##   godot --headless --path game --script res://tools/check_peoples.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Body := preload("res://sim/systems/body.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Far := preload("res://sim/systems/far.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Store := preload("res://sim/save/store.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const V := "check"

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors: %s" % "; ".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_data_holds_four_peoples", "need_rates_are_lasting_modifiers_never_doubled", "aptitudes_speed_work_and_learning",
			"attributes_and_guard_at_creation", "the_body_settles_at_the_peoples_baseline", "break_chance_follows_the_people",
			"elves_and_dwarves_live_longer", "walking_by_people_and_ground", "beasts_take_to_an_orc", "kin_among_strangers",
			"a_save_keeps_everyone_as_they_are", "older_worlds_are_human", "who_arrives_as_what", "children_take_a_parents_people",
			"the_same_seed_the_same_peoples", "invariants_hold_with_every_people"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


## A grown newcomer of a people, settled at the homestead (as a migrant or a child would be).
func _one(w: World, pid: String, name := "") -> Variant:
	var cfg: Dictionary = defs.config.newcomers
	return Chronicle._new_adult(w, defs, name if name != "" else Peoples.name_for(w, defs, pid, cfg.names), w.time - 30 * Clock.year_seconds(defs.config.calendar), "homestead", pid)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, V)
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var json := JSON.new()
	json.parse(Codec.to_json(Codec.to_dict(w, defs, V)))
	var d: Dictionary = json.data
	if Migrate.run(d) != "":
		return null
	return Codec.from_dict(d, defs).world


func _people_mods(e) -> Array:
	return e.modifiers.filter(func(m): return String(m.get("source", "")).begins_with(Peoples.SOURCE))


# --- scenarios -------------------------------------------------------------------------------

func the_data_holds_four_peoples() -> String:
	var ids: Array = defs.ids("peoples")
	if ids != ["dwarf", "elf", "human", "orc"]:
		return "expected dwarf, elf, human, orc, got %s" % [ids]
	if Peoples.default_id(defs) != "human":
		return "human is the default people, got \"%s\"" % Peoples.default_id(defs)
	if not Peoples.words(defs, "human").is_empty():
		return "a human has no traits: %s" % [Peoples.words(defs, "human")]
	for pid in ["elf", "dwarf", "orc"]:
		if Peoples.words(defs, pid).size() < 5:
			return "%s should have its traits in words: %s" % [pid, Peoples.words(defs, pid)]
	var w := _world()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.people != "human":
			return "%s, of the map, should be human, is \"%s\"" % [e.name, e.people]
		if e.kind != "person" and e.people != "":
			return "only people are of a people (%s)" % e.name
	return ""


func need_rates_are_lasting_modifiers_never_doubled() -> String:
	var w := _world()
	var human = _one(w, "human", "Hugh")
	var elf = _one(w, "elf")
	var orc = _one(w, "orc")
	var dwarf = _one(w, "dwarf")
	if not _people_mods(human).is_empty():
		return "a human carries no people's modifier"
	var em := _people_mods(elf)
	if em.size() != 1 or em[0].need != "food" or not is_equal_approx(float(em[0].rate_mult), 0.85) or em[0].source != "people:elf":
		return "an elf's food runs at 0.85 (people:elf): %s" % [elf.modifiers]
	for i in 3:
		Peoples.sync(defs, elf)
	if _people_mods(elf).size() != 1:
		return "syncing again doubled it: %s" % [elf.modifiers]
	if _people_mods(dwarf).size() != 1 or _people_mods(dwarf)[0].need != "warmth":
		return "a dwarf's warmth is lost slower: %s" % [dwarf.modifiers]
	# The need itself: an awake hour of food each.
	for e in [human, elf, orc]:
		e.needs["food"] = 100.0
		e.action = null
		Needs.tick(w, defs, e, 10 * Clock.HOUR)
	var h_drop: float = 100.0 - human.needs.food
	var e_drop: float = 100.0 - elf.needs.food
	var o_drop: float = 100.0 - orc.needs.food
	if not is_equal_approx(e_drop, h_drop * 0.85) or not is_equal_approx(o_drop, h_drop * 1.15):
		return "food over 10 h: human -%.3f, elf -%.3f (x0.85), orc -%.3f (x1.15)" % [h_drop, e_drop, o_drop]
	# Hardening joins it on the same list, and both count.
	elf.modifiers.append({"need": "food", "rate_mult": 0.9, "source": "hardening"})
	if not is_equal_approx(Needs.rate_mult(elf, "food"), 0.85 * 0.9):
		return "hardening and a people multiply: %s" % Needs.rate_mult(elf, "food")
	var w2 := _reload(w)
	var elf2 = w2.entities[elf.id]
	if _people_mods(elf2).size() != 1 or not is_equal_approx(Needs.rate_mult(elf2, "food"), 0.85 * 0.9):
		return "after a save: %s" % [elf2.modifiers]
	return ""


func _forage_process() -> String:
	for pid in defs.ids("processes"):
		if String(defs.get_def("processes", pid).get("skill", "")) == "foraging":
			return pid
	return ""


func aptitudes_speed_work_and_learning() -> String:
	var w := _world()
	var human = _one(w, "human", "Hugh")
	var elf = _one(w, "elf")
	var pid := _forage_process()
	if pid == "":
		return "the data should have foraging work"
	var hs := Work.labour_seconds(defs, human, pid)
	var es := Work.labour_seconds(defs, elf, pid)
	# The elf: an aptitude of 1.25 and Dexterity 12 (+6%).
	var want := float(hs) / (1.25 * Body.speed(defs, human, "foraging") * (1.0 + Body.SPEED_PER_POINT * 2.0))
	if absf(float(es) - want) > 2.0:
		return "foraging: human %d s, elf %d s (expected about %d)" % [hs, es, roundi(want)]
	var before_h: float = human.skills.get("foraging", 0.0)
	var before_e: float = elf.skills.get("foraging", 0.0)
	Work.grow_skill(defs, human, "foraging", 2.0)
	Work.grow_skill(defs, elf, "foraging", 2.0)
	var gh: float = (human.skills.foraging - before_h) / Work.beginners_mult(defs, "foraging", before_h)   # 0.60: as quick as their level makes it
	var ge: float = (elf.skills.foraging - before_e) / Work.beginners_mult(defs, "foraging", before_e)
	if not is_equal_approx(ge, gh * 1.25):
		return "learning by doing: human +%.3f, elf +%.3f (x1.25)" % [gh, ge]
	if Work.labour_seconds(defs, human, pid) != Work.labour_seconds(defs, _one(w, "human", "Hal"), pid):
		return "two humans work alike"
	return ""


func attributes_and_guard_at_creation() -> String:
	var w := _world()
	var base: int = int(defs.config.combat.base_hp)
	var want := {
		"human": [10, 10, 10, base, {}],
		"elf": [9, 12, 10, base - 1, {"foraging": 1.0, "ranged": 1.0}],
		"dwarf": [11, 10, 12, base + 2, {"construction": 1.0, "crafting": 1.0}],
		"orc": [12, 10, 9, base + 1, {"melee": 2.0, "hunting": 1.0}],
	}
	var start: Dictionary = defs.config.newcomers.get("skills", {})
	for pid in want:
		var e = _one(w, pid)
		var x: Array = want[pid]
		if [int(e.attributes.strength), int(e.attributes.dexterity), int(e.attributes.willpower)] != [x[0], x[1], x[2]]:
			return "%s: Strength, Dexterity, Willpower %s, got %s" % [pid, [x[0], x[1], x[2]], e.attributes]
		if e.hp_max != x[3] or e.hp != x[3]:
			return "%s: HP %d of %d, expected %d" % [pid, e.hp, e.hp_max, x[3]]
		for sk in x[4]:
			if not is_equal_approx(float(e.skills.get(sk, 0.0)), float(start.get(sk, 0.0)) + float(x[4][sk])):
				return "%s: %s should start at %s, is %s" % [pid, sk, float(start.get(sk, 0.0)) + float(x[4][sk]), e.skills.get(sk, 0.0)]
		if e.people != pid:
			return "%s came out as \"%s\"" % [pid, e.people]
	return ""


func the_body_settles_at_the_peoples_baseline() -> String:
	var w := _world()
	var dwarf = _one(w, "dwarf")
	var elf = _one(w, "elf")
	for d in Body.ATROPHY_DAYS * 3:
		w.time += Clock.DAY
		Body.day(w, defs)
	if int(dwarf.attributes.willpower) < 12 and Needs.worst(defs, dwarf).is_empty():
		return "a dwarf's Willpower settles at 12, not 10 (is %d)" % dwarf.attributes.willpower
	if int(dwarf.attributes.strength) != 11:
		return "a dwarf's Strength settles at 11, is %d" % dwarf.attributes.strength
	if int(elf.attributes.strength) != 9:
		return "an elf's Strength stays at 9 unused, is %d" % elf.attributes.strength
	return ""


func break_chance_follows_the_people() -> String:
	var w := _world()
	var rates := {}
	var cfg: Dictionary = defs.config.person
	for pid in ["human", "dwarf", "orc"]:
		var e = _one(w, pid)
		for n in defs.ids("needs"):
			e.needs[n] = 0.0   # as low as mood goes
		var mood := Needs.mood(defs, e)
		var expect: float = float(cfg.break_chance_per_hour) * (float(cfg.break_below_mood) - mood) / float(cfg.break_below_mood) * Body.break_mult(e) * Peoples.break_mult(defs, e)
		var n := 0
		var trials := 3000
		for i in trials:
			e.in_break = false
			e.break_state = {}
			e.moodlets = []
			Breaks.tick(w, defs, e, Clock.HOUR)
			if e.in_break:
				n += 1
		var got := float(n) / trials
		if absf(got - expect) > 0.03:
			return "%s: broke %.3f of hours, expected %.3f" % [pid, got, expect]
		rates[pid] = got
	if not (rates.dwarf < rates.human and rates.human < rates.orc):
		return "dwarves are hardest to break and orcs quickest: %s" % [rates]
	return ""


func elves_and_dwarves_live_longer() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var died := {}
	for pid in ["human", "elf", "dwarf"]:
		var e = _one(w, pid)
		e.born = w.time - 90 * year
		var n := 0
		for i in 4000:
			e.alive = true
			if Chronicle._dies_of_old_age(w, defs, e):
				n += 1
		e.alive = true
		died[pid] = n
	# At 90 a human is far into old age (60 to 95); an elf counts as 60 (x1.5): none yet; a
	# dwarf as 72 (x1.25): a few.
	if died.human < 10 or died.elf != 0 or not (died.dwarf > 0 and died.dwarf < died.human):
		return "deaths of old age in 4000 days at 90: %s" % [died]
	var elf = _one(w, "elf")
	elf.born = w.time - 70 * year
	var before := [int(elf.attributes.strength), int(elf.attributes.dexterity)]
	for d in 200:
		w.time += Clock.DAY
		Body.day(w, defs)
	if [int(elf.attributes.strength), int(elf.attributes.dexterity)] != before:
		return "an elf of 70 counts as under 50: no decline yet (%s -> %s)" % [before, elf.attributes]
	return ""


## A walkable forest tile beside a walkable tile.
func _forest_step(w: World) -> Array:
	for y in range(1, w.map.height - 1):
		for x in range(1, w.map.width - 1):
			var to := Vector2i(x, y)
			if w.map.has_tag(to, "forest") and w.map.walkable(to) and w.map.walkable(to + Vector2i(-1, 0)):
				return [to + Vector2i(-1, 0), to]
	return []


func walking_by_people_and_ground() -> String:
	var w := _world()
	var st := _forest_step(w)
	if st.is_empty():
		return "no forest to walk into"
	var secs := {}
	for pid in ["human", "elf", "dwarf"]:
		var e = _one(w, pid)
		e.pos = st[0]
		e.action = {"type": "walk", "path": [[st[1].x, st[1].y]], "progress": 0}
		secs[pid] = Movement.seconds_left(w, defs, e)
	if absf(float(secs.elf) - float(secs.human) / 1.25) > 1.0 or absf(float(secs.dwarf) - float(secs.human) / 0.9) > 1.0:
		return "a step into forest: %s (elf x1/1.25, dwarf x1/0.9)" % [secs]
	# And the step really is taken sooner: an elf is there when a human is not.
	var h = _one(w, "human", "Hal")
	var e2 = _one(w, "elf", "Mirel")
	for e in [h, e2]:
		e.pos = st[0]
		e.action = {"type": "walk", "path": [[st[1].x, st[1].y]], "progress": 0}
		Movement.tick(w, defs, e, int(float(secs.human) * 0.85))
	if h.pos != st[0] or e2.pos != st[1]:
		return "after 85%% of a human's step: the human at %s, the elf at %s" % [h.pos, e2.pos]
	return ""


func beasts_take_to_an_orc() -> String:
	var got := {}
	for pid in ["human", "orc"]:
		var w := _world()
		var pc := w.pc_entity()
		pc.people = pid
		var spot: Vector2i = pc.pos + Vector2i(2, 0)
		while not w.map.walkable(spot):
			spot += Vector2i(0, 1)
		var dog = Animals.spawn_at(w, defs, "dog", spot)
		Inventory.add(pc.inventory, "dried_meat", 2)
		w.ledger_change("dried_meat", 2)
		dog.pos = spot
		var why := Commands.apply(w, defs, {"type": "toss_food", "target": dog.id})
		if why != "":
			return "%s: %s" % [pid, why]
		got[pid] = Social.opinion(w, dog.id, pc.id)
	if not is_equal_approx(float(got.orc), float(got.human) * 1.5):
		return "a stray's regard for one meal: %s (an orc's x1.5)" % [got]
	return ""


func kin_among_strangers() -> String:
	var w := _world()
	var a = _one(w, "elf")
	var b = _one(w, "elf")
	var h = _one(w, "human", "Hugh")
	var h2 = _one(w, "human", "Hal")
	var by: float = defs.config.person.chat_opinion
	Social.chatted(w, defs, a.id, b.id)
	Social.chatted(w, defs, a.id, h.id)
	Social.chatted(w, defs, h.id, h2.id)
	if not is_equal_approx(Social.opinion(w, b.id, a.id), by + Peoples.KIN_CHAT):
		return "two elves warm by %s, got %s" % [by + Peoples.KIN_CHAT, Social.opinion(w, b.id, a.id)]
	if not is_equal_approx(Social.opinion(w, h.id, a.id), by) or not is_equal_approx(Social.opinion(w, h2.id, h.id), by):
		return "an elf and a human, two humans: as ever (%s)" % by
	return ""


func a_save_keeps_everyone_as_they_are() -> String:
	var w := _world()
	for pid in ["elf", "dwarf", "orc"]:
		_one(w, pid)
	Commands.apply(w, defs, {"type": "wait", "hours": 3})
	var w2 := _reload(w)
	if w2 == null:
		return "didn't load"
	if _form(w2) != _form(w):
		return "the loaded world differs from the saved one"
	for id in w.entity_ids():
		if w.entities[id].people != w2.entities[id].people:
			return "%s was %s, is %s" % [w.entities[id].name, w.entities[id].people, w2.entities[id].people]
	Commands.apply(w, defs, {"type": "wait", "hours": 6})
	Commands.apply(w2, defs, {"type": "wait", "hours": 6})
	return "" if _form(w2) == _form(w) else "a loaded world doesn't continue as the one saved"


func older_worlds_are_human() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v13_quality_care.json"), defs)
	if r.world == null:
		return "v13: %s" % r.error
	for id in r.world.entity_ids():
		var e = r.world.entities[id]
		if e.kind == "person" and not Places.home_id(r.world, e) in ["homestead", "brackenford", "hermitage", "eastmere"]:
			continue   # (0.56: the grown land's villagers, gained on load, are of their own peoples)
		if e.kind == "person" and e.people != "human":
			return "v13: %s should be human, is \"%s\"" % [e.name, e.people]
		if e.kind == "person" and not _people_mods(e).is_empty():
			return "v13: a human has no people's modifiers"
	var r8 := Store.read_world_file(fixtures.path_join("v8_pending.json"), defs)
	if r8.world == null:
		return "v8: %s" % r8.error
	for child in r8.world.pending:
		if String(child.get("people", "")) != "human":
			return "v8: a child being raised should be human: %s" % child
	if not r8.world.pending.is_empty():
		r8.world._defs = defs
		r8.world.pending[0].arrive = r8.world.time
		var before: Array = r8.world.entity_ids().duplicate()
		Chronicle._arrivals(r8.world, defs)
		for id in r8.world.entity_ids():
			if not id in before and r8.world.entities[id].people != "human":
				return "v8: the child came of age as %s" % r8.world.entities[id].people
	var r14 := Store.read_world_file(fixtures.path_join("v14_peoples.json"), defs)
	if r14.world == null:
		return "v14: %s" % r14.error
	var seen := {}
	for id in r14.world.entity_ids():
		var e = r14.world.entities[id]
		if e.kind == "person":
			seen[e.people] = true
			if e.people != "human" and _people_mods(e).size() != 1:
				return "v14: %s, %s, should have one people's modifier: %s" % [e.name, e.people, e.modifiers]
	if seen.keys().size() != 4:
		return "v14: the fixture has every people: %s" % [seen.keys()]
	# A people the data no longer has: the default, and said.
	var d := Codec.to_dict(_world(), defs, V)
	for ed in d.entities:
		if ed.kind == "person":
			ed.people = "giant"
	var lr := Codec.from_dict(d, defs)
	if lr.world.pc_entity().people != "human" or not lr.problems.any(func(p): return "giant" in p):
		return "an unknown people loads as the default and is reported: %s" % [lr.problems]
	return ""


func who_arrives_as_what() -> String:
	var w := _world()
	var counts := {}
	for i in 900:
		var p := Peoples.pick(w, defs)
		counts[p] = int(counts.get(p, 0)) + 1
	if counts.size() != 4 or float(counts.human) / 900.0 < 0.55 or float(counts.human) / 900.0 > 0.78:
		return "by weight (6:1:1:1) humans are most of who comes: %s" % [counts]
	# A new character may be of any people, and of their name.
	var seen := {}
	for i in 12:
		var e = Newcomer.arrive(w, defs)
		seen[e.people] = true
		if not defs.has("peoples", e.people):
			return "a newcomer of no people"
		var names: Array = preload("res://sim/systems/tongues.gd").names(defs, preload("res://sim/systems/tongues.gd").for_people(defs, String(e.people)))   # 0.93: the culture their people leans to (no village to take one from)
		if not names.is_empty() and not e.name in names:
			return "%s, %s, should have one of their culture's names" % [e.name, e.people]
	if seen.size() < 2:
		return "twelve newcomers, one people: %s" % [seen.keys()]
	# The wider world: each far place has a people of its own, drawn on its day.
	var w2 := _world(11)
	Far.ensure(w2, defs)
	Far.day(w2, defs, false)
	for p in w2.far.places:
		if not defs.has("peoples", String(p.get("folk", ""))):
			return "far place %s has no people: %s" % [p.name, p]
	var p0: Dictionary = w2.far.places[0]
	var own := 0
	for i in 200:
		if Peoples.for_far(w2, defs, p0) == p0.folk:
			own += 1
	if own < 130:
		return "a far place's travellers are mostly its own (%d of 200)" % own
	var band = Far._refugee(w2, defs, p0, "Rook", w2.time - 25 * Clock.year_seconds(defs.config.calendar), w2.map.spawn, 60.0, "orc")
	if band.people != "orc" or int(band.attributes.strength) != 12:
		return "one of a far band of orcs: %s %s" % [band.people, band.attributes]
	for p in w2.far.places:
		p.erase("folk")   # a far world from before the peoples
	Far.day(w2, defs, false)
	if not w2.far.places.all(func(p): return defs.has("peoples", String(p.get("folk", "")))):
		return "an older far world draws its peoples on its next day"
	# A passer-by.
	var cfg: Dictionary = defs.maps[w.map_id].meta.passers_by
	Tiers._spawn_passer(w, defs, cfg, Places.area(w, cfg.place))
	var passer = w.entities.get(int(w.passer.get("id", -1)))
	if passer == null or not defs.has("peoples", passer.people):
		return "a passer-by is of a people"
	return ""


func children_take_a_parents_people() -> String:
	var w := _world()
	var a = _one(w, "elf")
	var b = _one(w, "elf")
	# 0.84: a child is born at home, an entity (sim/systems/children.gd), and grows up there.
	var Children = preload("res://sim/systems/children.gd")
	var child = Children.bear(w, defs, a, b, "homestead")
	if child == null or child.people != "elf":
		return "two elves' child is an elf: %s" % [child.people if child != null else null]
	if not child.name in preload("res://sim/systems/tongues.gd").names(defs, preload("res://sim/systems/tongues.gd").of_place(w, defs, "homestead")):   # 0.93: named by the village they're born in, not their people
		return "an elf's child born at the homestead has its culture's name: %s" % child.name
	var d = _one(w, "dwarf")
	var seen := {}
	for i in 40:
		seen[Children.bear(w, defs, a, d, "homestead").people] = true
	if seen.keys().size() != 2 or not seen.has("elf") or not seen.has("dwarf"):
		return "an elf and a dwarf's children are one or the other: %s" % [seen.keys()]
	Children.grow_up(w, defs, child)
	var e = child
	if e.people != "elf" or int(e.attributes.dexterity) != 12 or _people_mods(e).size() != 1:
		return "the child came of age as %s %s %s" % [e.people, e.attributes, e.modifiers]
	return ""


func the_same_seed_the_same_peoples() -> String:
	var runs := []
	for k in 2:
		var w := _world(42)
		var out := []
		for i in 30:
			out.append(Peoples.pick(w, defs))
		for i in 4:
			var e = Newcomer.arrive(w, defs)
			out.append("%s %s" % [e.name, e.people])
		Far.ensure(w, defs)
		Far.day(w, defs, false)
		for p in w.far.places:
			out.append(p.folk)
		runs.append(out)
	return "" if runs[0] == runs[1] else "two worlds of one seed differ: %s vs %s" % [runs[0], runs[1]]


func invariants_hold_with_every_people() -> String:
	var w := _world(5)
	w.checks = true
	for pid in ["elf", "dwarf", "orc"]:
		_one(w, pid)
	Commands.apply(w, defs, {"type": "wait", "hours": 12})
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % [p]
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and not defs.has("peoples", e.people):
			return "%s has no people" % e.name
	return ""
