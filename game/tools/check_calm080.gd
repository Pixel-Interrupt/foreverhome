extends SceneTree
## 0.80 (designer: "Orrin is really sad for some reason and I can't figure out how to find out why
## in the UI ... or how to 'calm him down' which I'm told is an option but there's no button for
## it"): a calming (Magic.calm_person) eases someone in a bad spell within its reach: they feel
## CALM_PERSON_MOOD for the spell's hours, and the break ends at their next minute once food,
## water and warmth no longer sap them; still wanting those, the break goes on, eased. The caster
## isn't their own target, a hostile isn't eased, and the calming's sentence names who was eased.
##   godot --headless --path game --script res://tools/check_calm080.gd -- [--only name]
## tests/test_calm080.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Far := preload("res://sim/systems/far.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["a_calming_ends_a_break_when_needs_are_met", "wanting_food_the_break_goes_on_eased",
			"not_the_caster_nor_a_hostile_nor_out_of_reach", "the_words"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 5 * 60)
	return w


func _fill(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	e.health = 100.0


## The player knowing the calming, full of needs; another of the bubble set down beside them, in a
## break of the worst kind. [world, pc, them]
func _scene() -> Array:
	var w := _world()
	var pc = w.pc_entity()
	_fill(pc)
	if not pc.spells.has("calm"):
		pc.spells.append("calm")
	var them = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != pc.id and o.tier == 1:
			them = o
			break
	if them == null:
		return [w, pc, null]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(2, 0)]:
		if w.map.walkable(pc.pos + d) and w.structure_at(pc.pos + d) == null:
			them.pos = pc.pos + d
			break
	them.action = null
	_fill(them)
	Breaks.start(w, defs, them, 0.0)
	return [w, pc, them]


func _calmed(e) -> bool:
	return e.moodlets.any(func(m): return String(m.why) == "calmed")


func a_calming_ends_a_break_when_needs_are_met() -> String:
	var sc := _scene()
	var w: World = sc[0]
	var pc = sc[1]
	var them = sc[2]
	if them == null:
		return "nobody in the bubble to calm"
	if not them.in_break:
		return "the break didn't start"
	var mood_before := Needs.mood(defs, them)
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "calm"})
	if err != "":
		return "the cast was refused: " + err
	if not _calmed(them):
		return "no calmed moodlet"
	if Needs.mood(defs, them) < mood_before + Magic.CALM_PERSON_MOOD - 0.01:
		return "mood %.1f -> %.1f, not +%d" % [mood_before, Needs.mood(defs, them), Magic.CALM_PERSON_MOOD]
	var ev: Array = w.events.filter(func(x): return x.kind == "calmed")
	if ev.is_empty() or not Array(ev[-1].data.get("eased", [])).has(them.id):
		return "the calming's event doesn't name them: %s" % [ev[-1].data if not ev.is_empty() else "none"]
	Sim.run(w, defs, 3 * 60)
	if them.in_break:
		return "still in a break three minutes on, needs met (%s)" % [them.break_state]
	return ""


func wanting_food_the_break_goes_on_eased() -> String:
	var sc := _scene()
	var w: World = sc[0]
	var them = sc[2]
	if them == null:
		return "nobody in the bubble to calm"
	# hungry enough to sap them: the first food stage with a capacity effect
	var low := -1.0
	for st in defs.get_def("needs", "food").stages:
		if st.get("effects", {}).has("capacity"):
			low = float(st.get("below", st.get("at", 30.0))) - 1.0
			break
	if low < 0.0:
		return "no food stage saps capacity"
	them.needs["food"] = low
	if Breaks.survival_met(defs, them):
		return "food %.0f still counts as met" % low
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "calm"})
	if err != "":
		return "the cast was refused: " + err
	if not _calmed(them):
		return "no calmed moodlet"
	if int(them.break_state.get("until", 0)) > w.time:
		return "the break's least length wasn't waived"
	Breaks.tick(w, defs, them, 60)
	if not them.in_break:
		return "the break ended with food unmet"
	return ""


func not_the_caster_nor_a_hostile_nor_out_of_reach() -> String:
	var sc := _scene()
	var w: World = sc[0]
	var pc = sc[1]
	var them = sc[2]
	if them == null:
		return "nobody in the bubble to calm"
	var radius := int(defs.get_def("spells", "calm").effect.radius)
	Breaks.start(w, defs, pc, 0.0)
	if Magic.calm_targets(w, defs, pc, radius).has(pc):
		return "the caster is their own target"
	pc.in_break = false
	pc.break_state = {}
	them.hostile = true
	if Magic.calm_targets(w, defs, pc, radius).has(them):
		return "a hostile in a break is a target"
	them.hostile = false
	them.pos = pc.pos + Vector2i(radius + 3, 0)
	if Magic.calm_targets(w, defs, pc, radius).has(them):
		return "someone out of reach is a target"
	return ""


func the_words() -> String:
	var sc := _scene()
	var w: World = sc[0]
	var them = sc[2]
	if them == null:
		return "nobody in the bubble to calm"
	Commands.apply(w, defs, {"type": "cast", "spell": "calm"})
	var ev: Array = w.events.filter(func(x): return x.kind == "calmed")
	if ev.is_empty():
		return "no calmed event"
	var said := EventText.told(ev[-1], w, defs)
	if not said.contains(them.name + " eased"):
		return "the sentence doesn't say who was eased: " + said
	return ""
