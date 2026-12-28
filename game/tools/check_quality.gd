extends SceneTree
## Item quality and materials saved by skill (0.30, systems/quality.gd): the chances by
## skill, plain work in a bad state, what a grade does (damage, warmth, worth), stacks that
## keep grades apart, the grade surviving every kind of move and a save, the ledger staying
## exact, old worlds loading, the day step's crafts, and the same seed giving the same
## result. tests/test_quality.py runs it.
##   godot --headless --path game --script res://tools/check_quality.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Far := preload("res://sim/systems/far.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["what_carries_a_grade_and_the_chances", "skill_makes_better_gear", "no_fine_work_in_a_bad_state",
			"a_grade_is_damage_warmth_and_worth", "stacks_keep_grades_apart", "store_take_and_drop_a_named_grade",
			"trade_gifts_and_dressing_carry_the_grade", "other_moves_carry_the_grade", "grades_survive_a_save",
			"old_worlds_load_and_the_new_fixture_has_grades", "skill_saves_materials", "only_materials_are_saved",
			"the_day_step_grades_and_saves_too", "the_same_seed_makes_the_same_things", "the_words_for_the_screen"]:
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
	w.checks = true
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, qty: int, q := 0) -> void:
	Inventory.add(stacks, item, qty, 0.0, q)
	w.ledger_change(item, qty)


func _clear(w: World, e, item: String) -> void:
	var n := Inventory.count(e.inventory, item)
	if n > 0:
		Inventory.take(e.inventory, item, n)
		w.ledger_change(item, -n)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _beside(w: World, pc, other) -> void:
	pc.pos = Places.free_beside(w, Rect2i(other.pos, Vector2i.ONE), other.pos)


## `rounds` rounds of a craft by `e` at a fixed skill level, the inputs given first (the
## skill is put back each round: it grows with the work). Returns [plain, good, fine] of
## the first output made, and leaves the things in the pack.
func _craft(w: World, e, pid: String, level: float, rounds: int) -> Array:
	var d: Dictionary = defs.get_def("processes", pid)
	for i in rounds:
		for inp in d.inputs:
			_give(w, e.inventory, inp.item, int(inp.qty))
		e.skills[String(d.skill)] = level
		Work._complete(w, defs, e, pid, null)
	e.skills[String(d.skill)] = level
	var out: String = d.outputs[0].item
	return [Inventory.count_grade(e.inventory, out, 0), Inventory.count_grade(e.inventory, out, 1), Inventory.count_grade(e.inventory, out, 2)]


func _total(counts: Array) -> int:
	return int(counts[0]) + int(counts[1]) + int(counts[2])


# --- scenarios ------------------------------------------------------------------------

func what_carries_a_grade_and_the_chances() -> String:
	for item in ["club", "spear", "sling", "reed_cape", "hide_cloak", "axe", "knife", "iron_spear", "lantern"]:
		if not defs.has("items", item):
			return "the data should have %s" % item
		if not Quality.gradable(defs, item):
			return "%s is made to be used: it carries a grade" % item
	for item in ["torch", "roots", "poles", "iron", "barley_seed", "dried_meat", "coin", "hay", "milk"]:
		if defs.has("items", item) and Quality.gradable(defs, item):
			return "%s is used up or is a material: no grade" % item
	# 1.3 (smith_quality_rate, skill_pace): keyed to master at 50 and the second step at 75
	var want := {0.0: [0.0, 0.0], 5.0: [0.0, 0.0], 10.0: [0.075, 0.0], 20.0: [0.225, 0.0], 30.0: [0.375, 0.08], 50.0: [0.675, 0.24],
			65.0: [0.9, 0.36], 75.0: [0.9, 0.4]}
	for level in want:
		if absf(Quality.chance_good(level) - want[level][0]) > 1e-9 or absf(Quality.chance_fine(level) - want[level][1]) > 1e-9:
			return "at level %s good-or-better should be %s and fine %s, not %s and %s" % [level, want[level][0], want[level][1],
					Quality.chance_good(level), Quality.chance_fine(level)]
	if absf(Quality.chance_saved(0.0)) > 1e-9 or absf(Quality.chance_saved(5.0) - 0.1) > 1e-9 or absf(Quality.chance_saved(20.0) - 0.4) > 1e-9:
		return "materials are saved 2% a level"
	return ""


func skill_makes_better_gear() -> String:
	var seen := {}
	for level in [0.0, 5.0, 20.0, 75.0]:
		var w := _world(11)
		var pc := w.pc_entity()
		var rng_before: int = w.rng.state
		var c := _craft(w, pc, "make_club", level, 300)
		seen[level] = c
		if _total(c) < 300:
			return "300 rounds make at least 300 clubs: %s" % [c]
		var p := _problems(w)
		if p != "":
			return "level %s: %s" % [level, p]
		var graded := _events(w, "made").filter(func(ev): return ev.data.has("q"))
		if level <= 5.0 and (c[1] + c[2] != 0 or not graded.is_empty()):
			return "at level %s everything is plain: %s" % [level, c]
		if level > 5.0 and (graded.is_empty() or graded.size() > c[1] + c[2]):  # (a round at high skill can make two)
			return "each better-than-plain club's `made` event carries its grade: %d events for %s" % [graded.size(), c]
		if level == 0.0 and w.rng.state == rng_before:
			return "(the yield still draws: the test's own check that crafting ran)"
	var mid: Array = seen[20.0]
	if mid[2] != 0 or mid[1] < 45 or mid[1] > 95:
		return "at level 20 about 22%% of 300 are good and none fine: %s" % [mid]
	var top: Array = seen[75.0]
	var n := float(_total(top))
	if top[2] / n < 0.32 or top[2] / n > 0.48 or top[1] / n < 0.42 or top[1] / n > 0.58 or top[0] / n < 0.05 or top[0] / n > 0.16:
		return "at level 75 about 40%% are fine, 50%% good, 10%% plain: %s" % [top]
	return ""


func no_fine_work_in_a_bad_state() -> String:
	var w := _world(11)
	var pc := w.pc_entity()
	pc.needs["food"] = 0.0   # 0.86: starving (capacity 0.5, Quality.PLAIN_AT); weak from hunger (0.7) now only makes good work rarer
	if Needs.capacity(defs, pc) >= 1.0 or Quality.fit(defs, pc):
		return "starving should lower capacity (%s)" % Needs.capacity(defs, pc)
	var state: int = w.rng.state
	if Quality.roll(w, defs, pc, "crafting") != 0 or w.rng.state != state:
		return "no roll at all in a bad state"
	var c := _craft(w, pc, "make_club", 50.0, 100)   # (1.3: a master is 50)
	if c[1] + c[2] != 0:
		return "a starving master's work is plain: %s" % [c]
	pc.needs["food"] = 100.0
	pc._stages = {}
	if not Quality.fit(defs, pc):
		return "fed again, they are fit for fine work"
	c = _craft(w, pc, "make_club", 50.0, 100)
	if c[1] + c[2] < 60:
		return "and fed again a master's work is mostly good or fine: %s" % [c]
	return _problems(w)


func a_grade_is_damage_warmth_and_worth() -> String:
	var w := _world(7, true)
	var pc := w.pc_entity()
	_clear(w, pc, "club")
	_give(w, pc.inventory, "spear", 1)
	if Needs.weapon_grade(defs, pc, "melee") != 0 or Combat.weapon_of(defs, pc, "melee").has("bonus"):
		return "a plain spear has no bonus"
	var plain_threat := Combat.threat_of(defs, pc)
	_give(w, pc.inventory, "spear", 1, 2)
	var wp := Combat.weapon_of(defs, pc, "melee")
	if Needs.carried_weapon(defs, pc, "melee").id != "spear" or Needs.weapon_grade(defs, pc, "melee") != 2 or int(wp.get("bonus", 0)) != 2 or String(wp.damage) != "d8":
		return "the fine spear is the one in hand, d8+2: %s" % [wp]
	if absf(Combat.threat_of(defs, pc) - plain_threat - 2.0) > 1e-9:
		return "a fine weapon is +2 on every blow"
	# A fine club (d6+2, 5.5 a blow) beats a plain spear (d8, 4.5).
	_clear(w, pc, "spear")
	_give(w, pc.inventory, "spear", 1)
	_give(w, pc.inventory, "club", 1, 2)
	if Needs.carried_weapon(defs, pc, "melee").id != "club" or int(Combat.weapon_of(defs, pc, "melee").get("bonus", 0)) != 2:
		return "a fine club is a better weapon than a plain spear: %s" % Needs.carried_weapon(defs, pc, "melee").id
	# The blows themselves: a wolf's worth of rounds with each, same seed. (1.2, tools_wear: a blow
	# landed wears the weapon, and a spear breaks one blow in a hundred, so over 200 it is put back in
	# hand as it was whenever it breaks: this measures the grade, not the wear. The wear's draw comes
	# with every blow either way, so both runs roll the same dice.)
	var dealt := []
	for q in [0, 2]:
		var x := _world(3, true)
		var a = x.pc_entity()
		var b = _who(x, "Hale")
		_clear(x, a, "club")
		_give(x, a.inventory, "spear", 1, q)
		a.skills["melee"] = 0.0
		var sum := 0
		for i in 200:
			b.hp = 1000
			b.hp_max = 1000
			if Inventory.count(a.inventory, "spear") == 0:
				_give(x, a.inventory, "spear", 1, q)
			sum += int(Combat.attack(x, defs, a, b).damage)
		dealt.append(sum)
	if dealt[1] - dealt[0] < 380 or dealt[1] - dealt[0] > 400:
		return "200 blows with a fine spear do about 400 more than with a plain one (armour aside): %s" % [dealt]
	# Warmth.
	for item in ["hide_cloak", "reed_cape"]:
		_clear(w, pc, item)
	_give(w, pc.inventory, "hide_cloak", 1)
	var base := Needs.carried_property(defs, pc, "insulation")
	var armour := Needs.carried_armour(defs, pc)
	_give(w, pc.inventory, "hide_cloak", 1, 1)
	if absf(Needs.carried_property(defs, pc, "insulation") - base - 1.0) > 1e-9:
		return "a good cloak is +1 warmth, and only the best in the slot counts: %s -> %s" % [base, Needs.carried_property(defs, pc, "insulation")]
	_give(w, pc.inventory, "hide_cloak", 1, 2)
	var slot := String(defs.get_def("items", "hide_cloak").slot)
	if absf(Needs.carried_property(defs, pc, "insulation") - base - 2.0) > 1e-9 or int(Needs.worn_grades(defs, pc).get(slot, -1)) != 2:
		return "a fine cloak is +2 warmth and is the one worn"
	if Needs.carried_armour(defs, pc) != armour:
		return "armour is unchanged by a grade"
	# Worth.
	var orrin = _who(w, "Orrin")
	for q in [1, 2]:
		var k := Inventory.key("spear", q)
		if absf(Trade.value(w, defs, orrin, k) - Trade.value(w, defs, orrin, "spear") * (1.0 + 0.25 * q)) > 1e-9:
			return "a grade is a quarter more worth in trade: %s vs %s" % [Trade.value(w, defs, orrin, k), Trade.value(w, defs, orrin, "spear")]
	# A knife's plain gift is under the cap, so the grade shows in full.
	var plain_gift := Kindness.warmth_of(w, defs, pc, orrin, "sling", 0)
	if absf(Kindness.warmth_of(w, defs, pc, orrin, "sling", 2) - plain_gift * 1.5) > 1e-9 or plain_gift <= 0.0:
		return "a fine thing is half as much again as a gift: %s vs %s" % [Kindness.warmth_of(w, defs, pc, orrin, "sling", 2), plain_gift]
	return _problems(w)


func stacks_keep_grades_apart() -> String:
	var s := []
	Inventory.add(s, "spear", 1)
	Inventory.add(s, "spear", 1, 0.0, 2)
	Inventory.add(s, "spear", 2, 0.0, 1)
	Inventory.add(s, "spear", 1, 0.0, 2)
	if s.size() != 3 or Inventory.count(s, "spear") != 5 or Inventory.count_grade(s, "spear", 2) != 2 or Inventory.count_grade(s, "spear", 0) != 1:
		return "three stacks, five spears: %s" % [s]
	if s[0].has("q") or int(s[1].q) != 2:
		return "a plain stack has no q; a fine one has q 2: %s" % [s]
	if Inventory.best_grade(s, "spear") != 2 or Inventory.best_grade(s, "club") != -1:
		return "the best grade"
	var got := Inventory.take(s, "spear", 2)
	if int(got.qty) != 2 or str(got.parts.map(func(p): return [p[0], p[1]])) != str([[0, 1], [1, 1]]):
		return "take is the plainest first: %s" % [got]
	var t := []
	Inventory.give(t, "spear", got)
	if Inventory.count_grade(t, "spear", 0) != 1 or Inventory.count_grade(t, "spear", 1) != 1 or t.size() != 2:
		return "give puts each down with its grade: %s" % [t]
	got = Inventory.take(s, "spear", 1, Inventory.BEST)
	if int(got.parts[0][0]) != 2 or Inventory.count_grade(s, "spear", 2) != 1:
		return "BEST takes the finest: %s" % [got]
	if int(Inventory.take(s, "spear", 5, 0).qty) != 0 or Inventory.count(s, "spear") != 2:
		return "a named grade takes only that grade"
	if int(Inventory.move(s, t, "spear", 9, 1).qty) != 1 or Inventory.count_grade(t, "spear", 1) != 2 or Inventory.count(s, "spear") != 1:
		return "move carries a named grade: %s / %s" % [s, t]
	if Inventory.key("spear", 0) != "spear" or Inventory.key("spear", 2) != "spear+2" or Inventory.key_item("spear+2") != "spear" or Inventory.key_grade("spear+2") != 2 or Inventory.key_grade("spear") != 0:
		return "keys"
	return ""


func store_take_and_drop_a_named_grade() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var store = Places.store(w, defs, pc, Places.home_area(w, pc))
	pc.pos = Places.beside(w, defs, store, pc.pos)
	_clear(w, pc, "spear")
	_give(w, pc.inventory, "spear", 1)
	_give(w, pc.inventory, "spear", 1, 2)
	var before := str(Invariants.count_items(w))
	if _go(w, {"type": "store", "item": "spear", "qty": 1, "q": 2}) != "":
		return "storing the fine one"
	if Inventory.count_grade(store.storage, "spear", 2) != 1 or Inventory.count_grade(pc.inventory, "spear", 0) != 1 or Inventory.count(pc.inventory, "spear") != 1:
		return "the fine spear should be in the store and the plain one in the pack"
	if _go(w, {"type": "store", "item": "spear", "qty": 1, "q": 2}) == "":
		return "there is no second fine spear to store"
	if _go(w, {"type": "take", "item": "spear", "qty": 1, "q": 0}) == "":
		return "there is no plain spear in the store to take"
	if _go(w, {"type": "store", "item": "spear", "qty": 1, "q": 5}) == "":
		return "a grade of 5 is refused"
	if _go(w, {"type": "store", "item": "spear", "qty": 1}) != "" or Inventory.count_grade(store.storage, "spear", 0) != 1:
		return "without a grade the plainest goes"
	if _go(w, {"type": "take", "item": "spear", "qty": 2}) != "" or Inventory.count_grade(pc.inventory, "spear", 2) != 1 or Inventory.count_grade(pc.inventory, "spear", 0) != 1:
		return "taking both brings both back as they were: %s" % [pc.inventory]
	# Dropped where they stand, and picked up again.
	pc.pos = Vector2i(pc.pos.x + 6, pc.pos.y + 6)
	while not w.map.walkable(pc.pos) or Commands.store_near(w, defs, pc.pos) != null:
		pc.pos.x += 1
	if _go(w, {"type": "drop", "item": "spear", "qty": 1, "q": 2}) != "":
		return "dropping the fine one"
	var pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or Inventory.count_grade(pile.storage, "spear", 2) != 1 or Inventory.count(pc.inventory, "spear") != 1:
		return "the pile should hold the fine spear"
	if _go(w, {"type": "take", "item": "spear", "qty": 1, "q": 2}) != "" or Inventory.count_grade(pc.inventory, "spear", 2) != 1:
		return "and it is picked up fine"
	if str(Invariants.count_items(w)) != before:
		return "moving things changes no counts"
	return _problems(w)


func trade_gifts_and_dressing_carry_the_grade() -> String:
	var w := _world(7, true)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_clear(w, pc, "club")
	_give(w, pc.inventory, "spear", 1)
	_give(w, pc.inventory, "spear", 1, 2)
	_give(w, pc.inventory, "coin", 60)
	var before := str(Invariants.count_items(w))
	var store = Places.store(w, defs, orrin, Places.home_area(w, orrin))
	var theirs := func(q: int) -> int: return Inventory.count_grade(store.storage, "spear", q) + Inventory.count_grade(orrin.inventory, "spear", q)
	var had: int = theirs.call(2)
	# Worth: the fine one is worth half as much again on the table.
	var ap_plain := Trade.appraise(w, defs, pc, orrin, {"spear": 1}, {})
	var ap_fine := Trade.appraise(w, defs, pc, orrin, {"spear+2": 1}, {})
	if absf(float(ap_fine.give) - float(ap_plain.give) * 1.5) > 1e-9:
		return "a fine spear on the table is worth 1.5 plain ones: %s vs %s" % [ap_fine.give, ap_plain.give]
	if _go(w, {"type": "trade", "of": orrin.id, "give": {"spear+2": 1}, "take": {}}) != "":
		return "handing the fine spear over"
	if theirs.call(2) != had + 1 or Inventory.count_grade(pc.inventory, "spear", 2) != 0 or Inventory.count_grade(pc.inventory, "spear", 0) != 1:
		return "the fine spear went, the plain one stayed: %s" % [pc.inventory]
	if _go(w, {"type": "trade", "of": orrin.id, "give": {"spear+2": 1}, "take": {}}) == "":
		return "there is no second fine spear to give"
	if _go(w, {"type": "trade", "of": orrin.id, "give": {"spear+3": 1}, "take": {}}) == "" or _go(w, {"type": "trade", "of": orrin.id, "give": {"spear+0": 1}, "take": {}}) == "":
		return "a malformed grade is refused"
	# Buying it back for coin: the fine one comes back fine.
	if _go(w, {"type": "trade", "of": orrin.id, "give": {"coin": 40}, "take": {"spear+2": 1}}) != "":
		return "buying it back"
	if w.events[-1].kind != "reply" or w.events[-1].data.kind != "agreed" or Inventory.count_grade(pc.inventory, "spear", 2) != 1 or theirs.call(2) != had:
		return "forty coin should buy the fine spear back, fine: %s" % [w.events[-1]]
	if not String(w.events[-1].data.text).contains("fine spear"):
		return "and the words say so: %s" % w.events[-1].data.text
	# A plain key that runs past the plain ones takes the better ones next, at their worth.
	var exact := Trade._exact([pc.inventory], {"spear": 2})
	if int(exact.get("spear", 0)) != 1 or int(exact.get("spear+2", 0)) != 1:
		return "two spears from a plain and a fine: %s" % [exact]
	# A gift: the grade named is the one given, and it means more.
	var bree = _who(w, "Bree")
	_beside(w, pc, bree)
	var op := Social.opinion(w, bree.id, pc.id)
	var plain_warmth := Kindness.warmth_of(w, defs, pc, bree, "spear", 0)
	var lines := Kindness.gifts(w, defs, pc, bree).filter(func(g): return g[0] == "spear")
	if lines.size() != 2 or not lines.any(func(g): return int(g[3]) == 2 and float(g[2]) > plain_warmth):
		return "the gift list has the plain and the fine spear, the fine one warmer: %s" % [lines]
	if _go(w, {"type": "gift", "of": bree.id, "item": "spear", "q": 2}) != "":
		return "giving the fine spear"
	if Inventory.count_grade(bree.inventory, "spear", 2) != 1 or Inventory.count_grade(pc.inventory, "spear", 0) != 1 or Inventory.count(pc.inventory, "spear") != 1:
		return "Bree should hold the fine spear: %s" % [bree.inventory]
	if absf(Social.opinion(w, bree.id, pc.id) - op - plain_warmth * 1.5) > 1e-6 or int(_events(w, "gift")[-1].data.get("q", 0)) != 2:
		return "a fine gift warms half as much again: %s" % (Social.opinion(w, bree.id, pc.id) - op)
	if _go(w, {"type": "gift", "of": bree.id, "item": "spear", "q": 2}) == "":
		return "there is no second fine spear to give"
	if _go(w, {"type": "gift", "of": bree.id, "item": "spear"}) != "" or Inventory.count_grade(bree.inventory, "spear", 0) != 1:
		return "with no grade named the plainest is given"
	# Dressing from the store: the good cloak goes on, the plain one goes back.
	for item in ["hide_cloak"]:
		_clear(w, bree, item)
	_give(w, bree.inventory, "hide_cloak", 1)
	var bstore = Places.store(w, defs, bree, Places.home_area(w, bree))
	var stored: int = Inventory.count(bstore.storage, "hide_cloak")
	_give(w, bstore.storage, "hide_cloak", 1, 1)
	var better := Clothes.better_in(defs, bree, bstore)
	if not better.any(func(b): return b[0] == "hide_cloak" and int(b[2]) == 1):
		return "a good cloak in the store is better than the plain one worn: %s" % [better]
	Clothes.dress(w, defs, bree, bstore)
	if Inventory.count_grade(bree.inventory, "hide_cloak", 1) != 1 or Inventory.count(bree.inventory, "hide_cloak") != 1 \
			or Inventory.count_grade(bstore.storage, "hide_cloak", 0) != stored + 1 or Inventory.count_grade(bstore.storage, "hide_cloak", 1) != 0:
		return "Bree wears the good cloak and the plain one is back in the store: %s" % [bree.inventory]
	if not Clothes.better_in(defs, bree, bstore).filter(func(b): return b[0] == "hide_cloak").is_empty():
		return "and a plain one in the store is no longer better"
	before = before  # (the gifts above went pack to pack; the cloaks were added through the ledger)
	return _problems(w)


func other_moves_carry_the_grade() -> String:
	var w := _world(7, true)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	_beside(w, pc, orrin)
	# Stealing (a `take` that says so) from Brackenford's store.
	var store = Places.store(w, defs, orrin, Places.home_area(w, orrin))
	_give(w, store.storage, "knife", 1, 2)
	_give(w, store.storage, "knife", 1)
	pc.pos = Places.beside(w, defs, store, pc.pos)
	if _go(w, {"type": "take", "item": "knife", "qty": 1, "q": 2}) == "":
		return "another household's store is not taken from without saying so"
	if _go(w, {"type": "take", "item": "knife", "qty": 1, "q": 2, "steal": true}) != "" or Inventory.count_grade(pc.inventory, "knife", 2) != 1 or Inventory.count_grade(store.storage, "knife", 0) != 1:
		return "the stolen knife is the fine one: %s" % [pc.inventory]
	# What is left in their store is kept for you, and comes back as it was.
	if _go(w, {"type": "store", "item": "knife", "qty": 1, "q": 2}) != "" or _go(w, {"type": "take", "item": "knife", "qty": 1, "q": 2}) != "" or Inventory.count_grade(pc.inventory, "knife", 2) != 1:
		return "a fine knife left in their store is kept and taken back fine"
	# A wage paid in kind, a favour's hand-over, and a trader's dealing: each a move.
	for item in ["sling"]:
		_clear(w, orrin, item)
		_clear(w, bree, item)
	_give(w, orrin.inventory, "sling", 1, 1)
	Requests._pay(w, defs, orrin, bree, [{"item": "sling", "qty": 1}])
	if Inventory.count_grade(bree.inventory, "sling", 1) != 1 or Inventory.count(orrin.inventory, "sling") != 0:
		return "a wage in kind keeps its grade: %s" % [bree.inventory]
	var given := {}
	Kindness._hand(bree, orrin, "sling", 1, given)
	if Inventory.count_grade(orrin.inventory, "sling", 1) != 1 or int(given.get("sling", 0)) != 1:
		return "a hand-over keeps its grade"
	var cart := []
	Far._move(orrin.inventory, cart, "sling", 1)
	if Inventory.count_grade(cart, "sling", 1) != 1:
		return "a trader's dealing keeps its grade"
	Far._move(cart, orrin.inventory, "sling", 1)
	# A craft that uses up gear takes the plainest (forge_spear eats nothing graded today;
	# the rule is Inventory.take's, shown on a made-up round).
	var s := []
	Inventory.add(s, "knife", 1, 0.0, 2)
	Inventory.add(s, "knife", 1)
	Inventory.take(s, "knife", 1)
	if Inventory.count_grade(s, "knife", 2) != 1:
		return "using one up takes the plain one"
	return _problems(w)


func grades_survive_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_quality_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(23, true)
	var pc := w.pc_entity()
	_give(w, pc.inventory, "spear", 1, 2)
	_give(w, pc.inventory, "spear", 1)
	_give(w, pc.inventory, "hide_cloak", 1, 1)
	var store = Places.store(w, defs, pc, Places.home_area(w, pc))
	_give(w, store.storage, "axe", 1, 2)
	_give(w, store.storage, "axe", 1, 1)
	pc.pos = Vector2i(pc.pos.x + 5, pc.pos.y + 5)
	while not w.map.walkable(pc.pos) or Commands.store_near(w, defs, pc.pos) != null:
		pc.pos.x += 1
	if _go(w, {"type": "drop", "item": "spear", "qty": 1, "q": 2}) != "":
		return "dropping"
	_give(w, pc.inventory, "spear", 1, 2)
	Sim.run(w, defs, 2 * Clock.HOUR)
	s.save(w, defs, "t")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(DirAccess.get_files_at(dir)[0])))
	if int(doc.format_version) != Migrate.LATEST or Migrate.LATEST < 13:
		return "the world format is 13 or later (grades came with 13)"
	var w2: World = s.load_world(defs).world
	if w2 == null:
		return "the save didn't load"
	w2.checks = true
	var pc2 := w2.pc_entity()
	if Inventory.count_grade(pc2.inventory, "spear", 2) != 1 or Inventory.count_grade(pc2.inventory, "spear", 0) != 1 or Inventory.count_grade(pc2.inventory, "hide_cloak", 1) != 1:
		return "the pack's grades should come back: %s" % [pc2.inventory]
	for st in pc2.inventory:
		if st.has("q") and not st.q is int:
			return "a grade comes back a whole number: %s" % [st]
		if not st.has("q") and st.item == "spear" and Inventory.grade(st) != 0:
			return "plain is the absence of q"
	var store2 = Places.store(w2, defs, pc2, Places.home_area(w2, pc2))
	# 0.54.2: the household's tools are shared: a housemate may have taken an axe from the store
	# to fell with in the two hours, so the axes are counted wherever they are at home
	var axes: Array = store2.storage.duplicate()
	for o in w2.living_people():
		if Places.home_id(w2, o) == Places.home_id(w2, pc2) and o.id != pc2.id:
			axes.append_array(o.inventory)
	if Inventory.count_grade(axes, "axe", 2) != 1 or Inventory.count_grade(axes, "axe", 1) != 1:
		return "the store's grades should come back: %s" % [store2.storage]
	var pile2 = Commands.pile_at(w2, defs, pc2.pos)
	if pile2 == null or Inventory.count_grade(pile2.storage, "spear", 2) != 1:
		return "the pile's grade should come back"
	if _form(w) != _form(w2):
		var a := _form(w)
		var b := _form(w2)
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		print("DIFF@%d\nA: %s\nB: %s" % [i, a.substr(maxi(0, i - 300), 500), b.substr(maxi(0, i - 300), 500)])
		return "the save form should round-trip"
	for x in [w, w2]:
		Sim.run(x, defs, Clock.DAY)
	s.wipe()
	if _form(w) != _form(w2):
		return "a day went differently after a reload"
	var p := _problems(w2)
	if p != "":
		return p
	# The invariants know a grade that can't be.
	Inventory.add(pc2.inventory, "roots", 1, 0.0, 1)
	w2.ledger_change("roots", 1)
	if not str(Invariants.check(w2, defs)).contains("carries no grade"):
		return "a graded root should fail the invariants"
	return ""


func old_worlds_load_and_the_new_fixture_has_grades() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var names := Array(DirAccess.get_files_at(fixtures)).filter(func(n): return n.ends_with(".json"))
	names.sort()
	var saw_new := false
	for n in names:
		var r := Store.read_world_file(fixtures.path_join(n), defs)
		if r.world == null:
			return "%s should load: %s" % [n, r.error]
		var graded := 0
		for id in r.world.entity_ids():
			for st in r.world.entities[id].inventory:
				graded += 1 if Inventory.grade(st) > 0 else 0
		for st in r.world.structures:
			for s in st.get("storage", []):
				graded += 1 if Inventory.grade(s) > 0 else 0
		var problems := Invariants.check(r.world, defs)
		if not problems.is_empty():
			return "%s loads with problems: %s" % [n, problems]
		if n.begins_with("v13_"):
			saw_new = true
			var pc = r.world.pc_entity()
			if Inventory.count_grade(pc.inventory, "spear", 2) != 1 or Inventory.count_grade(pc.inventory, "hide_cloak", 1) != 1 or graded < 6:
				return "%s should carry its graded things: %s" % [n, pc.inventory]
			if Needs.weapon_grade(defs, pc, "melee") != 2:
				return "and the fine spear is the one in hand"
		elif graded != 0:
			return "%s is older than grades and should have none" % n
	return "" if saw_new else "no v13 fixture"


func skill_saves_materials() -> String:
	var d: Dictionary = defs.get_def("processes", "make_club")
	var per := int(d.inputs[0].qty)
	var item := String(d.inputs[0].item)
	# No skill, nothing saved.
	var w := _world(31)
	var pc := w.pc_entity()
	_clear(w, pc, item)
	_craft(w, pc, "make_club", 0.0, 200)
	if Inventory.count(pc.inventory, item) != 0 or _events(w, "made").any(func(ev): return ev.data.has("saved")):
		return "at skill 0 every round uses all its inputs (%d %s left)" % [Inventory.count(pc.inventory, item), item]
	var p := _problems(w)
	if p != "":
		return p
	# A master saves a unit in about two rounds of five.
	var x := _world(31)
	var xpc := x.pc_entity()
	_clear(x, xpc, item)
	_craft(x, xpc, "make_club", 20.0, 200)
	var saved := _events(x, "made").filter(func(ev): return String(ev.data.get("saved", "")) == item).size()
	if saved < 60 or saved > 100:
		return "at skill 20 about 80 of 200 rounds save a unit, got %d" % saved
	if Inventory.count(xpc.inventory, item) != saved:
		return "what was saved is still in the pack: %d %s for %d saved" % [Inventory.count(xpc.inventory, item), item, saved]
	if int(x.ledger.get(item, 0)) != Invariants.count_items(x).get(item, 0):
		return "the ledger counts what was saved"
	p = _problems(x)
	if p != "":
		return p
	# A craft of several materials saves one unit of one of them a round, each sometimes.
	var y := _world(31)
	var ypc := y.pc_entity()
	var td: Dictionary = defs.get_def("processes", "make_torches")
	for inp in td.inputs:
		_clear(y, ypc, inp.item)
	_craft(y, ypc, "make_torches", 20.0, 300)
	var by := {}
	for ev in _events(y, "made"):
		if ev.data.has("saved"):
			by[ev.data.saved] = int(by.get(ev.data.saved, 0)) + 1
	var left := 0
	for inp in td.inputs:
		if int(by.get(inp.item, 0)) < 20:
			return "each of a craft's materials is sometimes the one saved: %s" % [by]
		if Inventory.count(ypc.inventory, inp.item) != int(by[inp.item]):
			return "one unit a time: %d %s left for %d saved" % [Inventory.count(ypc.inventory, inp.item), inp.item, by[inp.item]]
		left += int(by[inp.item])
	if left < 90 or left > 150:
		return "about 120 of 300 rounds save something, got %d" % left
	# Through the command and the clock, as the player does it.
	var z := _world(31)
	var zpc := z.pc_entity()
	zpc.skills["crafting"] = 20.0
	_clear(z, zpc, item)
	_give(z, zpc.inventory, item, per * 3)
	if _go(z, {"type": "work", "process": "make_club", "repeat": true}) != "":
		return "crafting should start"
	Sim.run(z, defs, 12 * Clock.HOUR)
	var rounds := _events(z, "made").filter(func(ev): return ev.data.process == "make_club").size()
	var zsaved := _events(z, "made").filter(func(ev): return ev.data.has("saved")).size()
	if rounds * per - zsaved != per * 3 - Inventory.count(zpc.inventory, item) or rounds < 3:
		return "%d rounds with %d saved should have used %d %s" % [rounds, zsaved, rounds * per - zsaved, item]
	return _problems(z)


func only_materials_are_saved() -> String:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var can := Quality.saveable(defs, d)
		if (d.kind != "craft" or d.has("plants") or d.has("crop_work") or d.has("animal_work") or d.outputs.is_empty()) and not can.is_empty():
			return "%s is not a craft of materials: nothing to save" % pid
		for item in can:
			var it: Dictionary = defs.get_def("items", item)
			if "food" in it.get("tags", []) or float(it.get("properties", {}).get("nutrition", 0.0)) > 0.0 or float(it.get("properties", {}).get("hydration", 0.0)) > 0.0:
				return "%s: %s is food or drink, not a material" % [pid, item]
	for pid in ["make_club", "make_spear", "sew_hide_cloak", "weave_reed_cape", "make_torches", "forge_axe", "smelt_iron"]:
		if Quality.saveable(defs, defs.get_def("processes", pid)).is_empty():
			return "%s turns materials into something: it can save one" % pid
	for pid in ["dry_berries", "dry_meat", "cook_fish", "cook_eggs", "cook_porridge", "sow_barley", "feed_goat", "feed_hen", "harvest", "chop_firewood"]:
		if not Quality.saveable(defs, defs.get_def("processes", pid)).is_empty():
			return "%s should save nothing: %s" % [pid, Quality.saveable(defs, defs.get_def("processes", pid))]
	# Cooking at mastery: every round eats its food, and no draw is made for it.
	var w := _world(5)
	var pc := w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "dry_berries")
	for inp in d.inputs:
		_clear(w, pc, inp.item)
	_craft(w, pc, "dry_berries", 20.0, 100)
	for inp in d.inputs:
		if Inventory.count(pc.inventory, inp.item) != 0:
			return "drying never saves the berries"
	if _events(w, "made").any(func(ev): return ev.data.has("saved") or ev.data.has("q")):
		return "food has no grade and saves nothing"
	return _problems(w)


func the_day_step_grades_and_saves_too() -> String:
	# Winter clothes in the day step (Chronicle._clothes).
	var w := _world(9, true)
	var pc := w.pc_entity()
	var pid := ""
	var graded := 0
	var saved := 0
	for i in 60:
		for item in ["hide_cloak", "reed_cape"]:
			_clear(w, pc, item)
		pid = Chronicle.AI.clothing_process(defs, pc)
		if pid == "":
			return "someone with no clothes should want to make some"
		var d: Dictionary = defs.get_def("processes", pid)
		for inp in d.inputs:
			_clear(w, pc, inp.item)
			_give(w, pc.inventory, inp.item, int(inp.qty))
		pc.skills[String(d.skill)] = 50.0   # (1.3: a master is 50)
		var n := w.events.size()
		if Chronicle._clothes(w, defs, pc, 12.0, {}, {}) <= 0.0:
			return "the day step should make the clothes when the inputs are in the pack"
		var ev: Dictionary = w.events[-1]
		if w.events.size() != n + 1 or ev.kind != "made" or ev.data.process != pid:
			return "the day step's craft is a `made` event"
		var out: String = d.outputs[0].item
		if ev.data.has("q") != (Inventory.best_grade(pc.inventory, out) > 0):
			return "the event carries the grade when there is one"
		graded += 1 if ev.data.has("q") else 0
		if ev.data.has("saved"):
			saved += 1
			if Inventory.count(pc.inventory, String(ev.data.saved)) != 1:
				return "the unit saved is still in the pack"
	# (1.3: at 50 a round's save is certain but for the streak rule, which halts a run of saves of the
	# same piece: a third or more of the days save one, not all)
	if graded < 30 or saved < 15 or saved > 50:
		return "a master's 60 days of clothes: about 40 good or fine and a third or more with a unit saved, got %d and %d" % [graded, saved]
	var p := _problems(w)
	if p != "":
		return p
	# The forge in the day step (Smithing._forge_day).
	var x := _world(9, true)
	var orrin = _who(x, "Orrin")
	var home := Places.area(x, "brackenford")
	var store = Places.store(x, defs, orrin, home)
	var fd: Dictionary = defs.get_def("processes", "forge_axe")
	_give(x, store.storage, "firewood", 80)
	var fgraded := 0
	var fsaved := 0
	var made := 0
	for i in 40:
		for inp in fd.inputs:
			_clear(x, orrin, inp.item)
			_give(x, orrin.inventory, inp.item, int(inp.qty))
		orrin.skills["smithing"] = 50.0   # (1.3: a master is 50)
		var n := x.events.size()
		Smithing._forge_day(x, defs, orrin, home, store, "forge_axe", 16.0, {}, {})
		var evs := x.events.slice(n).filter(func(e): return e.kind == "made")
		if evs.is_empty():
			continue
		made += 1
		fgraded += 1 if evs[0].data.has("q") else 0
		fsaved += 1 if evs[0].data.has("saved") else 0
	if made < 30 or fgraded < made * 0.5 or fsaved < made * 0.45 or fsaved > made * 0.85:
		return "a master smith's days at the forge: %d axes, %d good or fine, %d with a unit saved" % [made, fgraded, fsaved]
	if Inventory.count_grade(orrin.inventory, "axe", 2) == 0:
		return "some of those axes should be fine"
	return _problems(x)


func the_same_seed_makes_the_same_things() -> String:
	var forms := []
	for round in 2:
		var w := _world(41, true)
		var pc := w.pc_entity()
		_craft(w, pc, "make_club", 14.0, 40)
		_craft(w, pc, "make_torches", 14.0, 40)
		Sim.run(w, defs, 6 * Clock.HOUR)
		forms.append(_form(w))
	if forms[0] != forms[1]:
		return "the same seed and the same work should make the same world"
	var other := _world(42, true)
	_craft(other, other.pc_entity(), "make_club", 14.0, 40)
	var a := _world(41, true)
	var ca := _craft(a, a.pc_entity(), "make_club", 14.0, 40)
	var cb: Array = [Inventory.count_grade(other.pc_entity().inventory, "club", 0), Inventory.count_grade(other.pc_entity().inventory, "club", 1), Inventory.count_grade(other.pc_entity().inventory, "club", 2)]
	if str(ca) == str(cb):
		return "(another seed gives another run of grades: %s)" % [ca]
	return ""


func the_words_for_the_screen() -> String:
	if Quality.words(defs, "spear", 2) != "fine spear" or Quality.words(defs, "spear", 1) != "good spear" or Quality.words(defs, "spear", 0) != "spear":
		return "words"
	var bits := Quality.made_bits(defs, {"process": "make_spear", "made": {"spear": 1}, "q": {"spear": 2}, "saved": "poles"})
	if bits.size() != 2 or bits[0] != "+1 fine spear" or not bits[1].ends_with("saved") or not bits[1].begins_with("1 "):
		return "a made event's words: %s" % [bits]
	if ", ".join(Quality.made_bits(defs, {"process": "dig_roots", "made": {"roots": 3}})) != "+3 roots":
		return "plain work reads as before"
	if not Quality.gives(defs, "spear", 0).contains("+1 damage") or not Quality.gives(defs, "hide_cloak", 2).contains("This one is fine") \
			or not Quality.gives(defs, "hide_cloak", 0).contains("+1 warmth") or Quality.gives(defs, "roots") != "":
		return "what a grade gives: %s" % Quality.gives(defs, "hide_cloak", 2)
	var low := Quality.skill_lines(defs, "crafting", 2.0)
	var high := Quality.skill_lines(defs, "crafting", 25.0)
	if low.size() != 2 or not low[0].contains("plain") or not low[1].contains("4%"):
		return "the skills card at level 2: %s" % [low]
	if not high[0].contains("26% good") or not high[0].contains("4% fine") or not high[1].contains("48%"):
		return "the skills card at level 25: %s" % [high]
	if not Quality.skill_lines(defs, "foraging", 10.0).is_empty():
		return "foraging makes no gear and uses no materials"
	return ""
