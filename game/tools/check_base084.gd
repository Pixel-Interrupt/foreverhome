extends SceneTree
## 0.84 (base): building for another village earns regard by your own share of the work (the
## designer: "regard should improve proportional to how much I spend on building something for
## another village. if I spend 20 mins finishing a field vs a day on a granary I should get more
## regard for the latter"): a plan keeps each hand's labour and the worth of what they brought
## (Building.hand: `hands`), and at completion the household thanks each contributor not of it by
## their share (Kindness.built_for, built_regard). And the merged children (babies084) against
## 0.83.3's graves: an emptied village's children never lie dead or get a grave, and are taken in.
## tests/test_base084.py runs it.
##   godot --headless --path game --script res://tools/check_base084.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Building := preload("res://sim/systems/building.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Children := preload("res://sim/systems/children.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-11T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var names := ["a_share_earns_by_its_hours", "twenty_minutes_against_a_day", "each_hand_by_their_share",
			"what_they_brought_counts", "a_village_builds_for_another", "an_upgrade_thanks_too",
			"graves_bridges_and_old_plans", "hands_saved_and_loaded", "orphans_never_lie_dead"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7, run := 60) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	if run > 0:
		Sim.run(w, defs, run)
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _year() -> int:
	return Clock.year_seconds(defs.config.calendar)


## A village other than the player's with two or more people: its id, else "".
func _other_village(w: World, but := "") -> String:
	for p in w.map.places:
		var pid := String(p.id)
		if pid != Places.home_id(w, w.pc_entity()) and pid != but and Places.members(w, pid).size() >= 2:
			return pid
	return ""


## A plan for `type` at `place`, laid by `by`, its materials put on by hand (nobody's share).
func _plan(w: World, type: String, place: String, by) -> Dictionary:
	var at := Priorities.site_for(w, defs, Places.area(w, place), type)
	if at.x < 0:
		at = Places.area(w, place).get_center()
	var plan: Dictionary
	if Building.place(w, defs, type, at, by.id) == "":
		plan = w.plans[-1]
	else:   # (refused there, e.g. a plan they don't know: laid by hand, as the regard is what's checked)
		plan = {"id": w.new_id(), "type": type, "pos": [at.x, at.y], "delivered": {}, "labour": 0.0}
		w.plans.append(plan)
	if not Building.of_home(w, plan, Places.area(w, place)):
		return {}
	for inp in defs.get_def("structures", type).build.inputs:
		plan.delivered[String(inp.item)] = int(inp.qty)
		w.ledger_change(String(inp.item), int(inp.qty))
	return plan


## `e` works `hours` on the plan (finishing it if that is enough). Their capacity full, so an hour
## is an hour's labour.
func _work(w: World, e, plan: Dictionary, hours: float) -> bool:
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	return Building.add_labour(w, defs, e, plan, roundi(hours * Clock.HOUR))


func _hand_of(plan: Dictionary, e) -> Array:
	return plan.get("hands", {}).get(str(e.id), [0, 0])


## Each member of `place` but `e`: what they think of `e`.
func _regards(w: World, place: String, e) -> Dictionary:
	var out := {}
	for m in Places.members(w, place):
		if m.id != e.id:
			out[m.id] = Social.opinion(w, m.id, e.id)
	return out


## How much better each thinks of `e` than in `before` ("" if all by `want`, else why not).
func _all_by(w: World, before: Dictionary, e, want: float) -> String:
	for id in before:
		var d: float = Social.opinion(w, id, e.id) - float(before[id])
		if absf(d - want) > 0.01:
			return "%s thinks %+.2f of %s, not %+.2f" % [w.entities[id].name, d, e.name, want]
	return ""


func _built_event(w: World, type: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "built" and String(w.events[i].data.get("type", "")) == type:
			return w.events[i]
	return {}


# --- 1. the numbers ------------------------------------------------------------------------------

## Twenty minutes is a third; a day's work (10 h) is 10; a whole granary alone (60 h) reaches the most
## (12); five minutes is nothing; materials worth an hour count as an hour.
func a_share_earns_by_its_hours() -> String:
	var cases := [[20.0 / 60.0, 0.0, 1.0 / 3.0], [10.0, 0.0, 10.0], [60.0, 0.0, Kindness.BUILT_MOST], [5.0 / 60.0, 0.0, 0.0],
			[0.0, Kindness.BUILT_WORTH_HOUR * 2.0, 2.0], [1.0, Kindness.BUILT_WORTH_HOUR, 2.0]]
	for c in cases:
		var got := Kindness.built_regard(float(c[0]) * Clock.HOUR, float(c[1]))
		if absf(got - float(c[2])) > 0.01:
			return "%.2f h and %.0f worth brought: %.2f, not %.2f" % [c[0], c[1], got, c[2]]
	if Kindness.BUILT_MOST < 8.0 or Kindness.built_regard(10.0 * Clock.HOUR, 0.0) < 8.0 or Kindness.built_regard(10.0 * Clock.HOUR, 0.0) > 12.0:
		return "a day's work on a granary is 8 to 12"
	var poles := Trade.base_worth(defs, "poles")
	print("  a day 10.0, twenty minutes 0.33, a granary alone %.0f; a pole is worth %.2f (%.1f minutes' work)" % [Kindness.BUILT_MOST, poles, poles / Kindness.BUILT_WORTH_HOUR * 60.0])
	return ""


# --- 2. the designer's case ----------------------------------------------------------------------

## The player finishes a field at another village with the last 20 minutes of it (its people did
## the rest), and spends a day on its granary that one of them finishes: the granary earns ~30x the
## field. The finisher, of the household, is not thanked by their own.
func twenty_minutes_against_a_day() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var them: Array = Places.members(w, vil)
	var local = them[0]
	var field := _plan(w, "field", vil, local)
	if field.is_empty():
		return "set-up: a field planned at %s" % vil
	_work(w, local, field, float(defs.get_def("structures", "field").build.labour_hours) - 20.0 / 60.0)
	var b0 := _regards(w, vil, pc)
	var l0 := _regards(w, vil, local)
	if not _work(w, pc, field, 20.0 / 60.0 + 0.01):
		return "the player's 20 minutes finish the field"
	var after_field := Social.opinion(w, them[1].id, pc.id) - float(b0[them[1].id])
	var why := _all_by(w, b0, pc, Kindness.built_regard(float(_hand_of(field, pc)[0]), 0.0))
	if why != "":
		return "the field: " + why
	why = _all_by(w, l0, local, 0.0)
	if why != "":
		return "the field's own builder is not thanked by the household: " + why
	var granary := _plan(w, "granary", vil, local)
	if granary.is_empty():
		return "set-up: a granary planned"
	var b1 := _regards(w, vil, pc)
	_work(w, pc, granary, 10.0)
	if not _work(w, local, granary, float(defs.get_def("structures", "granary").build.labour_hours)):
		return "the granary is finished by one of theirs"
	var after_granary := Social.opinion(w, them[1].id, pc.id) - float(b1[them[1].id])
	if after_granary < 8.0 or after_granary > 12.0:
		return "a day on the granary: %+.2f (8 to 12)" % after_granary
	if after_granary < 20.0 * after_field:
		return "a day on a granary is worth far more than 20 minutes on a field: %+.2f against %+.2f" % [after_granary, after_field]
	var ev := _built_event(w, "granary")
	if ev.is_empty() or int(ev.data.get("thanked", 0)) != 1 or String(ev.data.get("place", "")) != vil or int(ev.data.get("pc", 0)) != roundi(after_granary) or int(ev.who[0]) != local.id:
		return "the granary's event: finished by them, the player thanked (%s)" % [ev]
	print("  at %s: the last 20 minutes of a field %+.2f, a day on a granary %+.2f" % [vil, after_field, after_granary])
	return _problems(w)


## Three hands on a granary at another village: the player (2 h), a housemate of theirs (an NPC,
## 10 h) and one of the village's own (the rest, finishing it). Each outsider is thanked by every
## member by their own share; the event counts two thanked.
func each_hand_by_their_share() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	var mates: Array = Places.members(w, Places.home_id(w, pc)).filter(func(m): return m.id != pc.id)
	if vil == "" or mates.is_empty():
		return "set-up: another village and a housemate"
	var mate = mates[0]
	var local = Places.members(w, vil)[0]
	var plan := _plan(w, "granary", vil, local)
	if plan.is_empty():
		return "set-up: a granary planned"
	_work(w, pc, plan, 2.0)
	_work(w, mate, plan, 10.0)
	var bp := _regards(w, vil, pc)
	var bm := _regards(w, vil, mate)
	var bl := _regards(w, vil, local)
	var mine := Kindness.built_regard(float(_hand_of(plan, pc)[0]), 0.0)
	var theirs := Kindness.built_regard(float(_hand_of(plan, mate)[0]), 0.0)
	if not _work(w, local, plan, 60.0):
		return "finished"
	for got in [_all_by(w, bp, pc, mine), _all_by(w, bm, mate, theirs), _all_by(w, bl, local, 0.0)]:
		if got != "":
			return got
	if mine <= 0.0 or theirs < 4.0 * mine or theirs > 10.01:
		return "two hours %.2f, ten %.2f" % [mine, theirs]
	var ev := _built_event(w, "granary")
	if int(ev.data.get("thanked", 0)) != 2 or int(ev.data.get("pc", 0)) != maxi(1, roundi(mine)):
		return "the event: two thanked, the player +2 (%s)" % [ev.data]
	print("  the player 2 h %+.1f, %s 10 h %+.1f, %s (of %s, finished it) nothing" % [mine, mate.name, theirs, local.name, vil])
	return _problems(w)


## What a hand brings counts at its plentiful worth: from the pack, a pile they dropped, or a store of
## their own home; not another household's store beside the plan. Then thanked for it.
func what_they_brought_counts() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var local = Places.members(w, vil)[0]
	var plan := _plan(w, "granary", vil, local)
	if plan.is_empty():
		return "set-up: a granary planned"
	plan.delivered["poles"] = 0
	w.ledger_change("poles", -20)
	Inventory.add(pc.inventory, "poles", 12)
	w.ledger_change("poles", 12)
	Building.deliver(w, defs, pc, plan)
	var worth := roundi(12.0 * Trade.base_worth(defs, "poles"))
	if int(plan.delivered.get("poles", 0)) != 12 or int(_hand_of(plan, pc)[1]) != worth or int(_hand_of(plan, pc)[0]) != 0:
		return "12 poles from the pack: worth %d on the player's hand (%s, delivered %s)" % [worth, _hand_of(plan, pc), plan.delivered]
	# Whose sources are whose
	var theirs = null
	for s in Places.stores(w, defs, Places.area(w, vil)):
		theirs = s
		break
	var home_store = null
	for s in Places.stores(w, defs, Places.area(w, Places.home_id(w, pc))):
		home_store = s
		break
	var kind := Commands.loose_kind(defs)
	if theirs == null or home_store == null or kind == "":
		return "set-up: a store at each, and piles"
	var pile: Dictionary = w.add_structure(defs, kind, Vector2i(plan.pos[0], plan.pos[1]) + Vector2i(-1, 0))
	var own := Building._own_sources(w, defs, pc, plan, [pc.inventory, theirs.storage, pile.storage, home_store.storage], [])
	if own != [true, false, true, true]:
		return "pack, their store, a pile, my home's store: %s" % [own]
	var own_l := Building._own_sources(w, defs, local, plan, [local.inventory, theirs.storage], [])
	if own_l != [true, true]:
		return "to one of the village, its own store is theirs to give: %s" % [own_l]
	w.structures.erase(pile)
	w.index_structures(defs)
	var b0 := _regards(w, vil, pc)
	_work(w, local, plan, 60.0)
	var want := Kindness.built_regard(0.0, float(worth))
	if want <= 0.0:
		return "12 poles are worth something (%.2f)" % want
	var why := _all_by(w, b0, pc, want)
	if why != "":
		return "thanked for the poles alone: " + why
	print("  12 poles: worth %d, %+.2f regard" % [worth, want])
	return _problems(w)


## NPC parity: one of another village builds a field for the player's home (the player there
## thanks them too, as a member), and a village's own people building at home thank nobody.
func a_village_builds_for_another() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var helper = Places.members(w, vil)[0]
	var plan := _plan(w, "field", home, helper)
	if plan.is_empty():
		return "set-up: a field planned at home"
	var b0 := _regards(w, home, helper)
	var v0 := _regards(w, vil, helper)
	if not _work(w, helper, plan, 9.0):
		return "the field is dug"
	var want := Kindness.built_regard(float(_hand_of(plan, helper)[0]), 0.0)
	if want < 6.0 or want > 8.01:
		return "the field's eight hours' work earns about 8, no more for the hour it didn't need (%.2f)" % want
	if absf(Social.opinion(w, pc.id, helper.id) - float(b0[pc.id]) - want) > 0.01:
		return "the player, of that household, thinks the better of them too"
	for got in [_all_by(w, b0, helper, want), _all_by(w, v0, helper, 0.0)]:
		if got != "":
			return got
	# A home's own building: nobody thanked
	var own := _plan(w, "drying_rack", vil, helper)
	if own.is_empty():
		return "set-up: a rack at their own village"
	var o0 := _regards(w, vil, helper)
	_work(w, helper, own, 5.0)
	var why := _all_by(w, o0, helper, 0.0)
	if why != "":
		return "their own village's rack: " + why
	var ev := _built_event(w, "drying_rack")
	if ev.is_empty() or ev.data.has("thanked") or ev.data.has("pc"):
		return "the rack's event: none thanked (%s)" % [ev]
	return _problems(w)


## Raised in place (a hut made a better kind) for another household: thanked by share like a build.
func an_upgrade_thanks_too() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var hut = null
	for s in w.structures:
		if Upgrades.target(defs, String(s.type)) != "" and Places.area(w, vil).has_point(Vector2i(s.pos[0], s.pos[1])) and not bool(defs.get_def("structures", String(s.type)).get("grave", false)) and not defs.get_def("structures", String(s.type)).has("bridge"):
			hut = s
			break
	if hut == null:
		print("  (no raisable building at %s: skipped)" % vil)
		return ""
	var from := String(hut.type)
	var to := Upgrades.target(defs, from)
	var plan := {"id": w.new_id(), "type": to, "pos": [int(hut.pos[0]), int(hut.pos[1])], "delivered": {}, "labour": 0.0, "on": int(hut.id), "from": String(hut.type)}
	for item in Upgrades.inputs(defs, String(hut.type), to):
		plan.delivered[item] = int(Upgrades.inputs(defs, String(hut.type), to)[item])
		w.ledger_change(String(item), int(plan.delivered[item]))
	w.plans.append(plan)
	var b0 := _regards(w, vil, pc)
	if not _work(w, pc, plan, Building.labour_of(defs, plan) + 0.1):
		return "the %s is raised" % to
	var want := Kindness.built_regard(float(_hand_of(plan, pc)[0]), 0.0)
	var why := _all_by(w, b0, pc, want)
	if why != "" or want <= 0.0:
		return "raised for them: %s (%.2f)" % [why, want]
	var ev := _built_event(w, to)
	if ev.is_empty() or int(ev.data.get("pc", 0)) <= 0 or String(ev.data.get("from", "")) != from:
		return "the event says so: %s" % [ev]
	print("  a %s raised to a %s at %s: %+.1f" % [from, to, vil, want])
	return _problems(w)


# --- 3. as before ---------------------------------------------------------------------------------

## A grave and a bridge are thanked as before (not at all: the burial is its own thanks); a plan from
## before hands were kept thanks nobody; nor does a hand under BUILT_LEAST.
func graves_bridges_and_old_plans() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var at := Places.area(w, vil).get_center()
	var b0 := _regards(w, vil, pc)
	for type in ["headstone", "grave_marker", "timber_bridge", "stone_bridge"]:
		if not defs.has("structures", type):
			continue
		var plan := {"id": -1, "type": type, "pos": [at.x, at.y], "delivered": {}, "labour": 0.0, "hands": {str(pc.id): [36000, 60]}}
		var data := {}
		if Kindness.built_for(w, defs, pc, plan, data) != "" or not data.is_empty():
			return "a %s thanks nobody (%s)" % [type, data]
	var why := _all_by(w, b0, pc, 0.0)
	if why != "":
		return why
	var local = Places.members(w, vil)[0]
	var old := _plan(w, "granary", vil, local)
	if old.is_empty():
		return "set-up: a granary planned"
	old.labour = 59.0 * Clock.HOUR   # (from before hands were kept)
	if not _work(w, pc, old, 1.5):
		return "finished"
	var mine := _hand_of(old, pc)
	why = _all_by(w, b0, pc, Kindness.built_regard(float(mine[0]), 0.0))
	if why != "" or Kindness.built_regard(float(mine[0]), 0.0) > 1.6:
		return "finishing an old plan earns only the finisher's own hours: %s" % why
	var small := _plan(w, "granary", vil, local)
	_work(w, pc, small, 5.0 / 60.0)
	var b1 := _regards(w, vil, pc)
	_work(w, local, small, 60.0)
	why = _all_by(w, b1, pc, 0.0)
	if why != "":
		return "five minutes: " + why
	return _problems(w)


## The hands ride through a save: whole numbers, the same after a load.
func hands_saved_and_loaded() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var vil := _other_village(w)
	var plan := _plan(w, "granary", vil, Places.members(w, vil)[0])
	if plan.is_empty():
		return "set-up: a granary planned"
	_work(w, pc, plan, 1.25)
	Inventory.add(pc.inventory, "stone", 3)
	w.ledger_change("stone", 3)
	plan.delivered["stone"] = 3
	w.ledger_change("stone", -3)
	Building.deliver(w, defs, pc, plan)
	var want: Array = _hand_of(plan, pc)
	if int(want[0]) != roundi(1.25 * Clock.HOUR) or int(want[1]) <= 0:
		return "the hand: %s" % [want]
	var d = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t")))
	var got = Codec.from_dict(d, defs)
	if got.world == null:
		return "loads"
	var back: Dictionary = {}
	for pl in got.world.plans:
		if int(pl.id) == int(plan.id):
			back = pl
	var h = back.get("hands", {}).get(str(pc.id), null)
	if not (h is Array) or typeof(h[0]) != TYPE_INT or typeof(h[1]) != TYPE_INT or h != want:
		return "after a load: %s against %s" % [h, want]
	return ""


# --- 4. the children (merged from babies084) against 0.83.3's graves --------------------------------

## A village's couple dies leaving two children; the world runs on three days: the children (who
## cannot die) are never bodies, never under a grave plan, never buried, and are taken in or away
## (0.83.3 buries the dead where they lie and gives up graves nobody can raise; neither touches them).
func orphans_never_lie_dead() -> String:
	var w := _world(7, 0)
	var pc = w.pc_entity()
	var vil := _other_village(w)
	if vil == "":
		return "set-up: no other village"
	var ms: Array = Places.members(w, vil)
	var pair := [ms[0], ms[1]]
	for e in pair:
		e.born = w.time - 25 * _year()
		e.ai.erase("last_child")
	if Fellowship.partner_of(w, pair[0]) == null:
		Social.form(w, "partner", pair[0].id, pair[1].id, {}, true)
	var kids := []
	for y in [6.0, 1.0]:
		var c = Children.bear(w, defs, pair[0], pair[1], vil)
		if c == null:
			return "set-up: a child born at %s (a bed free)" % vil
		c.born = w.time - int(y * float(_year()))
		for p in pair:
			p.ai.erase("last_child")
		kids.append(c)
	pc.ai.erase("newborn")
	for m in Places.members(w, vil).duplicate():
		Needs.die(w, defs, m, "food")
	for c in kids:
		Needs.die(w, defs, c, "food")
		if not c.alive:
			return "a child cannot die"
	Sim.run(w, defs, 3 * Clock.DAY + Clock.HOUR)
	for c in kids:
		if not c.alive or c.kind != "child" or c.ai.has("grave"):
			return "%s still a living child, no grave (%s, %s)" % [c.name, c.alive, c.kind]
		if Graves.plan_for(w, c.id) != null:
			return "no grave plan for %s" % c.name
		for pl in w.plans:
			if int(pl.get("of", -1)) == c.id:
				return "no grave raised over %s" % c.name
	for ev in w.events:
		if ev.kind in ["died", "buried", "laid_out"] and not ev.who.is_empty() and kids.any(func(c): return c.id == int(ev.who[0])):
			return "%s for a child" % ev.kind
	var where: Array = kids.map(func(c): return Places.home_id(w, c) if not c.ai.has("left") else "away")
	if where.has(vil):
		return "taken in or away from the emptied home after %d days (%s)" % [Children.ALONE_DAYS, where]
	print("  %s's children: %s" % [vil, where])
	return _problems(w)
