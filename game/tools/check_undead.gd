extends SceneTree
## The undead (0.31+, systems/undead.gd). tests/test_undead.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Undead := preload("res://sim/systems/undead.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Combat := preload("res://sim/systems/combat.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Sim := preload("res://sim/sim.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["only_the_dark_art_can_seek_it_and_it_costs_dear", "the_dead_rise_as_a_thrall", "a_thrall_draws_on_its_master_and_turns_when_they_die", "the_risen_survive_a_save"]:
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


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func only_the_dark_art_can_seek_it_and_it_costs_dear() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["magic"] = 5.0
	pc.spells = ["mend"]
	if "raise_thrall" in Magic.experimentable(defs, pc):
		return "without the dark art it isn't offered"
	if not "hollow art" in Magic.experiment_refusal(w, defs, pc, "raise_thrall"):
		return "and refused, saying why: %s" % Magic.experiment_refusal(w, defs, pc, "raise_thrall")
	var deaths := 0
	var learned := 0
	var weakened := 0
	var Body = load("res://sim/systems/body.gd")
	for s in 40:
		var w2 := _world(100 + s)
		var p2 := w2.pc_entity()
		p2.skills["magic"] = 10.0
		p2.spells = ["dark_art", "mend"]
		p2.ai["experiment"] = {"spell": "raise_thrall", "since": w2.time, "until": w2.time, "pct": 60}
		p2.action = {"type": "experiment", "spell": "raise_thrall"}
		var str0: int = int(p2.attributes.get("strength", 10))
		Magic.experiment_tick(w2, defs, p2)
		if not p2.alive:
			deaths += 1
		elif Magic.knows(p2, "raise_thrall"):
			learned += 1
		if int(p2.attributes.get("strength", 10)) == str0 - 2:
			weakened += 1
			if int(p2.ai.get("spent", {}).get("strength", 0)) != 2:
				return "the Strength lost is kept as lost for good: %s" % [p2.ai.get("spent")]
		# belonging and warmth both run low faster for good, won or lost
		var srcs := p2.modifiers.filter(func(m): return String(m.source).ends_with(":raise_thrall")).map(func(m): return String(m.need))
		if not ("belonging" in srcs and "warmth" in srcs):
			return "won or lost, belonging and warmth are the lasting price: %s" % [srcs]
	print("  40 who sought it: %d died, %d learned it, %d lost 2 Strength for good" % [deaths, learned, weakened])
	# 0.57 (playtest: "'80% chance it kills you' is never a chance I'm gonna take... maybe 50% chance
	# it permanently decreases strength"): the seeking no longer kills; an even chance of 2 Strength
	if deaths != 0:
		return "the seeking no longer kills: %d of 40 died" % deaths
	if weakened < 12 or weakened > 28:
		return "about half lose 2 Strength for good: %d of 40" % weakened
	# For good: a body worked hard every day doesn't win it back past its new ceiling.
	var w3 := _world(7)
	var p3 := w3.pc_entity()
	p3.attributes["strength"] = 8
	p3.ai["spent"] = {"strength": 2}
	for d in 40:
		p3.ai["body"] = {"use": {"strength": 600}, "days": p3.ai.get("body", {}).get("days", {}), "last": p3.ai.get("body", {}).get("last", {})}
		w3.time += 86400
		Body.day(w3, defs)
	if int(p3.attributes.strength) > 14:
		return "Strength spent trains back no further than the ceiling less it: %d" % int(p3.attributes.strength)
	return ""


func _raise_setup() -> Array:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["magic"] = 5.0
	pc.spells = ["dark_art", "raise_thrall"]
	var tamsin = _who(w, "Tamsin")
	tamsin.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
	tamsin.tier = 1
	Needs.die(w, defs, tamsin, "wounds")
	return [w, pc, tamsin]


func the_dead_rise_as_a_thrall() -> String:
	var r := _raise_setup()
	var w: World = r[0]
	var pc = r[1]
	var t = r[2]
	var hale = _who(w, "Hale")
	hale.tier = 1
	hale.action = null
	hale.pos = pc.pos + Vector2i(-1, 0) if w.map.walkable(pc.pos + Vector2i(-1, 0)) else pc.pos + Vector2i(0, -1)
	var before := Social.opinion(w, hale.id, pc.id)
	var rest: float = pc.needs.rest
	var why := Magic.cast(w, defs, pc, "raise_thrall", t)
	if why != "":
		return why
	if not t.alive or not Undead.is_undead(t) or Undead.master_of(w, t) != pc:
		return "Tamsin should rise, bound to Wren"
	if pc.needs.rest >= rest:
		return "the price is paid"
	if Social.opinion(w, hale.id, pc.id) > before - 30.0:
		return "Hale, beside them, saw it done: %s -> %s" % [before, Social.opinion(w, hale.id, pc.id)]
	t.needs["food"] = 50.0
	Needs.tick(w, defs, t, 3600 * 10)
	if float(t.needs.food) != 50.0:
		return "the risen need nothing"
	var far: Vector2i = pc.pos + Vector2i(6, 0)
	while not w.map.walkable(far):
		far += Vector2i(0, 1)
	t.pos = far
	for i in 6:
		AI.tick(w, defs, t)
	if Combat.dist(t.pos, pc.pos) > 2:
		return "a thrall keeps at its master's heel"
	if Magic.cast(w, defs, pc, "raise_thrall", t) == "":
		return "the risen can't be raised again"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func a_thrall_draws_on_its_master_and_turns_when_they_die() -> String:
	var r := _raise_setup()
	var w: World = r[0]
	var pc = r[1]
	var t = r[2]
	Magic.cast(w, defs, pc, "raise_thrall", t)
	pc.needs["rest"] = 80.0
	w.time += Clock.DAY
	Undead.day(w, defs)
	if absf(float(pc.needs.rest) - 65.0) > 0.01:
		return "a day's draw is 15 rest: %s" % pc.needs.rest
	Needs.die(w, defs, pc, "wounds")
	w.time += Clock.DAY
	Undead.day(w, defs)
	if not t.hostile:
		return "masterless, the thrall turns"
	var hale = _who(w, "Hale")
	hale.tier = 1
	hale.pos = t.pos + Vector2i(1, 0) if w.map.walkable(t.pos + Vector2i(1, 0)) else t.pos + Vector2i(0, 1)
	AI.tick(w, defs, t)
	return "" if int(t.combat.get("target", -1)) == hale.id else "the turned go for the living beside them: %s" % [t.combat]


func the_risen_survive_a_save() -> String:
	var r := _raise_setup()
	var w: World = r[0]
	var pc = r[1]
	var t = r[2]
	Magic.cast(w, defs, pc, "raise_thrall", t)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	var t2 = again.entities.get(t.id)
	if t2 == null or not Undead.is_undead(t2) or Undead.master_of(again, t2) == null:
		return "the thrall and its bond are saved"
	Sim.run(again, defs, 2 * Clock.HOUR)
	var p := Invariants.check(again, defs)
	return "" if p.is_empty() else "%s" % [p]
