extends SceneTree
## Dark magic (Slice 6, docs/SLICE6_PLAN.md "K"): the dark art as data, no dark casting without
## it, its price in belonging, a dark cast draining the victim and not the caster, the victim's
## nameless symptom, witnesses knowing (and a friendship ending), the sleeping and the far seeing
## nothing, suspicion from patterns (in the bubble and in the day step), a dark caster in a
## mental break draining the nearest (a neighbour, and the player), the trusted-only lesson,
## the commands' refusals, and a world with dark magic identical after a reload.
## tests/test_dark.py runs it.
##   godot --headless --path game --script res://tools/check_dark.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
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
	for name in ["the_art_is_data", "no_dark_casting_without_the_art", "the_arts_price_is_belonging",
			"a_dark_cast_drains_the_victim_not_the_caster", "the_victim_feels_a_symptom_and_knows_no_name",
			"a_witness_knows_and_a_friendship_can_end", "the_sleeping_and_the_far_see_nothing",
			"two_drains_near_the_same_caster_raise_suspicion", "suspicion_runs_in_the_day_step",
			"a_dark_caster_in_a_break_drains_the_nearest", "out_of_a_break_a_dark_caster_pays_their_own_way",
			"the_player_in_a_break_drains_too", "the_art_is_taught_only_to_the_trusted",
			"the_commands_check_their_arguments", "a_world_with_dark_magic_round_trips", "an_old_world_still_loads"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _beside(w: World, a, b) -> void:
	a.pos = b.pos + Vector2i(1, 0) if w.map.walkable(b.pos + Vector2i(1, 0)) else b.pos + Vector2i(-1, 0)
	a.action = null
	b.action = null


## A walkable, unbuilt tile exactly `d` away (Chebyshev) from `from`, east first; (-1, -1) if none.
func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


func _ask(w: World, of, request: String) -> String:
	var err := Commands.apply(w, defs, {"type": "ask", "of": of.id, "request": request})
	if err != "":
		return err
	return w.events[-1].data.text if w.events[-1].kind == "reply" else ""


## Keeps the player character fed and watered, standing where they are.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _options(w: World, asker, target) -> Array:
	return Requests.options(w, defs, asker, target).map(func(o): return o[0])


func _why(w: World, asker, target, request: String) -> String:
	for o in Requests.options(w, defs, asker, target):
		if o[0] == request:
			return o[2]
	return "(not offered)"


## Wren knows the art and the spells; Hale stands beside her; Tamsin is `tamsin_tiles` off
## (asleep where she stands if `tamsin_asleep`), so who sees what is the scenario's choice.
func _dark_world(spells: Array, tamsin_tiles: int, tamsin_asleep := false) -> World:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	for sp in spells:
		Magic.learn(w, defs, pc, sp)
	_beside(w, hale, pc)
	if tamsin_tiles > 0:
		var t := _tile_at(w, pc.pos, tamsin_tiles)
		if t.x >= 0:
			tamsin.pos = t
	tamsin.action = null
	if tamsin_asleep:
		Sleep.start(w, tamsin, false)
	return w


func _cast(w: World, spell: String, from) -> String:
	return Commands.apply(w, defs, {"type": "cast", "spell": spell, "from": from.id})


# --- scenarios -------------------------------------------------------------------------

func the_art_is_data() -> String:
	if not defs.has("spells", Dark.ART):
		return "data/spells should define %s" % Dark.ART
	var d: Dictionary = defs.get_def("spells", Dark.ART)
	if d.kind != "art" or d.effect.type != "art" or d.has("cast_cost"):
		return "the dark art is an art with no effect and no cast cost of its own: %s" % [d]
	if d.learn_cost.need != "belonging" or absf(float(d.learn_cost.rate_mult) - 1.3) > 1e-9:
		return "the art's price is belonging x1.3: %s" % [d.learn_cost]
	if int(d.range) != 2:
		return "the art reaches 2 tiles (got %d)" % int(d.range)
	var pc := _world().pc_entity()
	Magic.learn(_world(), defs, pc, Dark.ART)
	# (0.58: Tend the land is known to anyone with magic and is on the Cast list; the art never is)
	if Magic.known_utility(defs, pc).any(func(sp): return defs.get_def("spells", sp).kind == "art"):
		return "an art isn't a utility spell for the Cast list: %s" % [Magic.known_utility(defs, pc)]
	if Dark.art_of(defs, pc) != Dark.ART or Dark.reach(defs, pc) != 2:
		return "knowing the art should be read from the spells known (%s, reach %d)" % [Dark.art_of(defs, pc), Dark.reach(defs, pc)]
	if Magic.cost_words(defs, Dark.ART) != "never cast" or not Magic.effect_words(defs, Dark.ART).contains("2 tiles"):
		return "the words: '%s' / '%s'" % [Magic.cost_words(defs, Dark.ART), Magic.effect_words(defs, Dark.ART)]
	if not Magic.learn_words(defs, Dark.ART).contains("company gives"):
		return "the learn words should say what belonging loses: '%s'" % Magic.learn_words(defs, Dark.ART)
	for need in ["warmth", "rest", "food", "water", "belonging"]:
		if Dark.symptom_words(defs, need) == "drained":
			return "every shipped need should have a symptom word (%s)" % need
	return ""


func no_dark_casting_without_the_art() -> String:
	var w := _dark_world(["hearthglow"], 0)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var food: float = hale.needs.food
	var err := _cast(w, "hearthglow", hale)
	if not err.contains("doesn't know the hollow art"):
		return "without the art, a cast with `from` should be refused: '%s'" % err
	if hale.needs.food != food or Magic.glowing(w, pc) or not _events(w, "drained").is_empty():
		return "a refused dark cast should change nothing"
	if not Dark.payers(w, defs, pc).is_empty():
		return "without the art there is nobody to draw on"
	return ""


func the_arts_price_is_belonging() -> String:
	# 0.54: the art's price on the same bonds; the fit terms (set at the day's turn, and a mage's
	# view differs) would move both goals mid-run: themes off for it, back after.
	var themes0 = defs.config.get("themes", {})
	defs.config.themes = {}
	var why := _the_arts_price_is_belonging()
	defs.config.themes = themes0
	return why


func _the_arts_price_is_belonging() -> String:
	var plain := _world(5)
	var mage := _world(5)
	Magic.learn(mage, defs, mage.pc_entity(), Dark.ART)
	var mods: Array = mage.pc_entity().modifiers.filter(func(m): return m.get("source", "") == "spell:" + Dark.ART)
	if mods.size() != 1 or mods[0].need != "belonging" or absf(float(mods[0].rate_mult) - 1.3) > 1e-9:
		return "learning the art should cost a lasting belonging modifier: %s" % [mage.pc_entity().modifiers]
	if absf(Needs.rate_mult(mage.pc_entity(), "belonging") - 1.3) > 1e-9:
		return "rate_mult should read it"
	var c: Dictionary = defs.get_def("needs", "belonging").change
	var goal_plain := Needs.belonging_goal(plain, defs, plain.pc_entity(), "belonging", c)
	var goal_mage := Needs.belonging_goal(mage, defs, mage.pc_entity(), "belonging", c)
	if goal_plain <= 0.0 or absf(goal_mage - goal_plain / 1.3) > 1e-9:
		return "the same bonds should give a dark mage 1/1.3 of the belonging: %.2f vs %.2f" % [goal_mage, goal_plain]
	for x in [plain, mage]:
		Sim.run(x, defs, 48 * Clock.HOUR)
	var b_plain: float = plain.pc_entity().needs.belonging
	var b_mage: float = mage.pc_entity().needs.belonging
	if absf(b_plain - goal_plain) > 1.0 or absf(b_mage - goal_mage) > 1.0:
		return "two days on, each should have settled at their goal: %.1f (goal %.1f) vs %.1f (goal %.1f)" % [b_plain, goal_plain, b_mage, goal_mage]
	if b_mage >= b_plain:
		return "a dark mage should be lonelier: %.1f vs %.1f" % [b_mage, b_plain]
	return ""


func a_dark_cast_drains_the_victim_not_the_caster() -> String:
	var w := _dark_world(["hearthglow", Dark.ART], 6)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var payers := Dark.payers(w, defs, pc)
	if payers.size() != 1 or payers[0] != hale:
		return "Hale beside Wren is who she can draw on: %s" % [payers.map(func(p): return p.name)]
	hale.needs["food"] = 85.0   # 0.35: hungry from 70, so the cast's 20 takes him into it
	var food_pc: float = pc.needs.food
	var food_hale: float = hale.needs.food
	var magic: float = pc.skills.get("magic", 0.0)
	var err := _cast(w, "hearthglow", hale)
	if err != "":
		return "a dark cast should work: %s" % err
	if not Magic.glowing(w, pc):
		return "the spell should take effect on the caster"
	if pc.needs.food != food_pc:
		return "the caster should pay nothing (food %s, was %s)" % [pc.needs.food, food_pc]
	if absf(hale.needs.food - (food_hale - 20.0)) > 1e-9:
		return "the victim should pay the whole price (food %s, was %s)" % [hale.needs.food, food_hale]
	if pc.skills.get("magic", 0.0) <= magic:
		return "a dark cast is still practice of magic"
	var casts := _events(w, "cast")
	if casts.size() != 1 or casts[0].who != [pc.id] or int(casts[0].data.get("from", -1)) != hale.id or casts[0].data.spell != "hearthglow":
		return "the cast event should carry `from` and name only the caster in who: %s" % [casts]
	if not _events(w, "need_stage").any(func(ev): return ev.who[0] == hale.id and ev.data.need == "food" and ev.data.stage == "hungry"):
		return "the victim's stage change should be recorded as Needs would record it"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_victim_feels_a_symptom_and_knows_no_name() -> String:
	var w := _dark_world(["hearthglow", Dark.ART], 6)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var opinion := Social.opinion(w, hale.id, pc.id)
	var err := _cast(w, "hearthglow", hale)
	if err != "":
		return err
	var drained := _events(w, "drained")
	if drained.size() != 1 or drained[0].who != [hale.id]:
		return "the victim alone should record being drained: %s" % [drained]
	var keys: Array = drained[0].data.keys()
	keys.sort()
	if keys != ["amount", "need"] or drained[0].data.need != "food" or absf(float(drained[0].data.amount) - 20.0) > 1e-9:
		return "the symptom names the need and the amount, and nobody: %s" % [drained[0].data]
	if Social.opinion(w, hale.id, pc.id) != opinion:
		return "a victim who saw nothing thinks no less of the caster"
	var memory: Array = hale.ai.get("drained", [])
	if memory.size() != 1 or int(memory[0].t) != w.time or memory[0].need != "food" or not (pc.id in memory[0].near):
		return "the victim remembers when, what, and who was near: %s" % [memory]
	if _events(w, "witnessed_dark").size() != 0:
		return "with Tamsin six tiles off, nobody witnessed it: %s" % [_events(w, "witnessed_dark")]
	return ""


func a_witness_knows_and_a_friendship_can_end() -> String:
	var w := _dark_world(["hearthglow", "keep", Dark.ART], 3)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var before := Social.opinion(w, tamsin.id, pc.id)
	var err := _cast(w, "hearthglow", hale)
	if err != "":
		return err
	var seen := _events(w, "witnessed_dark")
	if seen.size() != 1 or seen[0].who != [tamsin.id, pc.id] or int(seen[0].data.victim) != hale.id or seen[0].data.need != "food":
		return "Tamsin, awake three tiles off, should have seen it: %s" % [seen]
	if absf(Social.opinion(w, tamsin.id, pc.id) - (before - 30.0)) > 1e-9:
		return "a witness thinks 30 less of the caster (%s, was %s)" % [Social.opinion(w, tamsin.id, pc.id), before]
	if not w.events.any(func(ev): return ev.kind == "witnessed_dark"):
		return "the player being seen belongs in the history"
	# Now Hale sees Wren draw on Tamsin: his opinion of her falls below 0 and the friendship ends.
	w.opinions[Vector2i(hale.id, pc.id)] = 20.0
	_beside(w, tamsin, pc)
	hale.pos = _tile_at(w, pc.pos, 2)
	hale.action = null
	err = _cast(w, "keep", tamsin)
	if err != "":
		return "the second dark cast should work: %s" % err
	if absf(Social.opinion(w, hale.id, pc.id) - (-10.0)) > 1e-9:
		return "Hale should think 30 less of Wren: %s" % Social.opinion(w, hale.id, pc.id)
	if not Social.bonds_between(w, hale.id, pc.id, "friend").is_empty():
		return "below opinion 0 the friendship should have ended (bond conditions)"
	if not _events(w, "bond_ended").any(func(ev): return ev.data.type == "friend" and ev.data.why == "opinion"):
		return "the ending should be recorded"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_sleeping_and_the_far_see_nothing() -> String:
	var w := _dark_world(["hearthglow", Dark.ART], 3, true)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	if tamsin.action == null or tamsin.action.type != "sleep":
		return "the scenario wants Tamsin asleep: %s" % [tamsin.action]
	var before := Social.opinion(w, tamsin.id, pc.id)
	var err := _cast(w, "hearthglow", hale)
	if err != "":
		return err
	if not _events(w, "witnessed_dark").is_empty() or Social.opinion(w, tamsin.id, pc.id) != before:
		return "asleep three tiles off, Tamsin sees nothing"
	var memory: Array = hale.ai.get("drained", [])
	if memory.is_empty() or not (tamsin.id in memory[0].near):
		return "but the victim remembers she was around: %s" % [memory]
	var w2 := _dark_world(["hearthglow", Dark.ART], 5)
	var pc2 := w2.pc_entity()
	var tamsin2 = _who(w2, "Tamsin")
	if Dark._dist(tamsin2.pos, pc2.pos) != 5:
		return "the scenario wants Tamsin five tiles off (got %d)" % Dark._dist(tamsin2.pos, pc2.pos)
	err = _cast(w2, "hearthglow", _who(w2, "Hale"))
	if err != "":
		return err
	if not _events(w2, "witnessed_dark").is_empty():
		return "awake five tiles off from the caster, Tamsin sees nothing"
	# Witnessing is measured from the caster; what the victim remembers, from the victim: Hale stands
	# one tile east of Wren, so Tamsin is four from him and he remembers her being around.
	if not (tamsin2.id in _who(w2, "Hale").ai.drained[0].near):
		return "four tiles from the victim is near enough to be remembered: %s" % [_who(w2, "Hale").ai.drained[0]]
	var w3 := _dark_world(["hearthglow", Dark.ART], 6)
	err = _cast(w3, "hearthglow", _who(w3, "Hale"))
	if err != "":
		return err
	if _who(w3, "Tamsin").id in _who(w3, "Hale").ai.drained[0].near:
		return "five tiles from the victim is too far to be remembered as near"
	return ""


func two_drains_near_the_same_caster_raise_suspicion() -> String:
	var w := _dark_world(["hearthglow", "keep", Dark.ART], 6)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var before := Social.opinion(w, hale.id, pc.id)
	var err := _cast(w, "hearthglow", hale)
	if err != "":
		return err
	Dark.day(w, defs)
	if not _events(w, "suspects").is_empty() or Social.opinion(w, hale.id, pc.id) != before:
		return "one drain is no pattern"
	err = _cast(w, "keep", hale)
	if err != "":
		return "the second dark cast should work: %s" % err
	Dark.day(w, defs)
	var sus := _events(w, "suspects")
	if sus.size() != 1 or sus[0].who != [hale.id, pc.id] or int(sus[0].data.drains) != 2:
		return "drained twice with Wren near both times, Hale should suspect her: %s" % [sus]
	if absf(Social.opinion(w, hale.id, pc.id) - (before - 10.0)) > 1e-9:
		return "suspicion costs 10 opinion (%s, was %s)" % [Social.opinion(w, hale.id, pc.id), before]
	if not w.events.any(func(ev): return ev.kind == "suspects"):
		return "the player being suspected belongs in the history"
	if Dark.suspected_by(hale) != [pc.id]:
		return "Hale should remember whom he suspects: %s" % [hale.ai.get("suspects")]
	# A third drain alone is no new pattern; a fourth with it is. (Only drains after the last
	# suspicion count toward the next, so the ones that caused it aren't counted twice.)
	w.time += Clock.HOUR
	pc.glow = {}
	err = _cast(w, "hearthglow", hale)
	if err != "":
		return "the third dark cast should work: %s" % err
	Dark.day(w, defs)
	if _events(w, "suspects").size() != 1:
		return "one drain since the last suspicion is no new pattern"
	pc.keep_until = 0  # keep holds the caster's pack
	err = _cast(w, "keep", hale)
	if err != "":
		return "the fourth dark cast should work: %s" % err
	Dark.day(w, defs)
	if _events(w, "suspects").size() != 2 or absf(Social.opinion(w, hale.id, pc.id) - (before - 20.0)) > 1e-9:
		return "two more drains deepen the suspicion: %d events, opinion %s" % [_events(w, "suspects").size(), Social.opinion(w, hale.id, pc.id)]
	# Old symptoms are forgotten.
	w.time += (Dark.MEMORY_DAYS + 1) * Clock.DAY
	Dark.day(w, defs)
	if hale.ai.has("drained"):
		return "symptoms older than %d days should be forgotten: %s" % [Dark.MEMORY_DAYS, hale.ai.drained]
	if Dark.suspected_by(hale) != [pc.id]:
		return "but the suspicion stays"
	return ""


func suspicion_runs_in_the_day_step() -> String:
	var w := _dark_world(["hearthglow", "keep", Dark.ART], 6)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	for sp in ["hearthglow", "keep"]:
		var err := _cast(w, sp, hale)
		if err != "":
			return err
	var before := Social.opinion(w, hale.id, pc.id)
	var drift: float = defs.config.person.opinion_drift_per_day  # the day step drifts opinions first
	Skip.begin(w, defs)
	Chronicle.day(w, defs)
	# (1.1: the day step's household kindness, a 1-in-4 draw, may warm Hale to the player by its errand or
	# its thanks as well: Kindness.day_step; the suspicion's -10 is what is asked of it)
	var got := Social.opinion(w, hale.id, pc.id) - (before - drift - 10.0)
	var kind_ok := [0.0, float(Kindness.FAVOUR_ERRAND), float(Kindness.FAVOUR_BACK)].any(func(k): return absf(got - k) <= 1e-9)
	if _events(w, "suspects").size() != 1 or not kind_ok:
		return "the day step should run the suspicion check: %s, opinion %s" % [_events(w, "suspects"), Social.opinion(w, hale.id, pc.id)]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## Hale, cold and out of a fire's reach with Tamsin beside him and Wren three tiles off.
func _cold_hale(w: World, in_break: bool) -> String:
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	w.ledger_change("wool_cloak", -Inventory.take(hale.inventory, "wool_cloak", 1).qty)
	hale.pos = w.map.spawn + Vector2i(0, 4)  # out of the fires' reach
	hale.action = null
	hale.needs["warmth"] = 50.0
	if w.warmth_at(hale.pos) > 0.0 or Needs.felt_temperature(w, defs, hale) >= 16.0:
		return "the scenario wants Hale cold and away from a fire (felt %.1f)" % Needs.felt_temperature(w, defs, hale)
	tamsin.pos = hale.pos + Vector2i(1, 0)
	tamsin.action = null
	pc.pos = hale.pos + Vector2i(-3, 0)
	pc.action = null
	if not w.map.walkable(tamsin.pos) or not w.map.walkable(pc.pos):
		return "the scenario's tiles should be walkable"
	if in_break:
		Breaks.start(w, defs, hale, 0.0)
		if not hale.in_break:
			return "Hale should be in a break"
	return ""


func a_dark_caster_in_a_break_drains_the_nearest() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Magic.learn(w, defs, hale, "hearthglow")
	Magic.learn(w, defs, hale, Dark.ART)
	var why := _cold_hale(w, true)
	if why != "":
		return why
	var food_hale: float = hale.needs.food
	var food_tamsin: float = tamsin.needs.food
	var opinion := Social.opinion(w, pc.id, hale.id)
	Sim.run(w, defs, 60)
	if not Magic.glowing(w, hale):
		return "cold, with no fire near, Hale should still cast hearthglow (goal %s)" % hale.ai.get("goal")
	var casts := _events(w, "cast").filter(func(ev): return ev.who[0] == hale.id)
	if casts.size() != 1 or int(casts[0].data.get("from", -1)) != tamsin.id:
		return "in a break, knowing the art, he draws on the nearest: %s" % [casts]
	if absf(hale.needs.food - food_hale) > 0.05:  # a minute's own hunger besides
		return "Hale should have paid nothing (food %s, was %s)" % [hale.needs.food, food_hale]
	# Tamsin paid his price (and, hungry that same minute, may already have eaten a berry).
	if not _events(w, "drained").any(func(ev): return ev.who == [tamsin.id] and ev.data.need == "food" and absf(float(ev.data.amount) - 20.0) < 1e-9):
		return "Tamsin should have paid his price and felt it: %s (food %s, was %s)" % [_events(w, "drained"), tamsin.needs.food, food_tamsin]
	if tamsin.needs.food >= food_tamsin:
		return "Tamsin's food should be down (%s, was %s)" % [tamsin.needs.food, food_tamsin]
	var seen := _events(w, "witnessed_dark").filter(func(ev): return ev.who == [pc.id, hale.id])
	if seen.size() != 1 or absf(Social.opinion(w, pc.id, hale.id) - (opinion - 30.0)) > 1e-9:
		return "Wren, awake three tiles off, saw it and thinks 30 less of him: %s, %s" % [seen, Social.opinion(w, pc.id, hale.id)]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func out_of_a_break_a_dark_caster_pays_their_own_way() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Magic.learn(w, defs, hale, "hearthglow")
	Magic.learn(w, defs, hale, Dark.ART)
	var why := _cold_hale(w, false)
	if why != "":
		return why
	var food_hale: float = hale.needs.food
	var food_tamsin: float = tamsin.needs.food
	Sim.run(w, defs, 60)
	if not Magic.glowing(w, hale):
		return "cold, Hale should cast hearthglow (goal %s)" % hale.ai.get("goal")
	var casts := _events(w, "cast").filter(func(ev): return ev.who[0] == hale.id)
	if casts.size() != 1 or casts[0].data.has("from"):
		return "himself again, he pays his own way: %s" % [casts]
	if absf(hale.needs.food - (food_hale - 20.0)) > 0.05 or absf(tamsin.needs.food - food_tamsin) > 0.05:
		return "his food, not Tamsin's (%s, %s)" % [hale.needs.food, tamsin.needs.food]
	return "" if _events(w, "drained").is_empty() else "nobody was drained"


func the_player_in_a_break_drains_too() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Magic.learn(w, defs, pc, "hearthglow")
	Magic.learn(w, defs, pc, Dark.ART)
	pc.pos = w.map.spawn + Vector2i(0, 4)
	pc.action = null
	pc.needs["warmth"] = 50.0
	if w.warmth_at(pc.pos) > 0.0 or Needs.felt_temperature(w, defs, pc) >= 16.0:
		return "the scenario wants Wren cold and away from a fire (felt %.1f)" % Needs.felt_temperature(w, defs, pc)
	_beside(w, hale, pc)
	tamsin.pos = _tile_at(w, pc.pos, 8)
	tamsin.action = null
	Breaks.start(w, defs, pc, 0.0)
	var food_pc: float = pc.needs.food
	var food_hale: float = hale.needs.food
	Sim.run(w, defs, 60)
	if not Magic.glowing(w, pc):
		return "broken down and cold, Wren should cast hearthglow (goal %s)" % pc.ai.get("goal")
	var casts := _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id)
	if casts.size() != 1 or int(casts[0].data.get("from", -1)) != hale.id:
		return "and draw on Hale, her friend, beside her: %s" % [casts]
	if absf(pc.needs.food - food_pc) > 0.05 or absf(hale.needs.food - (food_hale - 20.0)) > 0.05:
		return "Hale pays (food %s, was %s); Wren doesn't (%s, was %s)" % [hale.needs.food, food_hale, pc.needs.food, food_pc]
	return "" if _events(w, "drained").any(func(ev): return ev.who == [hale.id]) else "Hale should have felt it"


func the_art_is_taught_only_to_the_trusted() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var maud = _who(w, "Maud")
	Magic.learn(w, defs, maud, Dark.ART)  # the map's cast is the lead's: here she knows it
	_beside(w, maud, pc)
	pc.skills["magic"] = 1.0
	Social.form(w, "friend", maud.id, pc.id)
	w.opinions[Vector2i(maud.id, pc.id)] = 59.0
	var req := "teach_spell:" + Dark.ART
	if not req in _options(w, pc, maud):
		return "a friend who knows the art should list it: %s" % [_options(w, pc, maud)]
	if not _why(w, pc, maud, req).contains("trust"):
		return "at opinion 59 she doesn't trust you with it: '%s'" % _why(w, pc, maud, req)
	var reply := _ask(w, maud, req)
	if maud.ai.has("commit") or not reply.contains("Not that"):
		return "asking too soon is declined: '%s'" % reply
	if _why(w, pc, maud, "teach_spell:hearthglow") != "":
		return "the ordinary spells aren't gated by trust: '%s'" % _why(w, pc, maud, "teach_spell:hearthglow")
	w.opinions[Vector2i(maud.id, pc.id)] = 60.0
	if _why(w, pc, maud, req) != "":
		return "at opinion 60 the lesson should be open: '%s'" % _why(w, pc, maud, req)
	for i in 8:  # honoured by opinion: near-certain at 60, not certain
		_ask(w, maud, req)
		if maud.ai.get("commit", {}).get("spell", "") == Dark.ART:
			break
	if maud.ai.get("commit", {}).get("spell", "") != Dark.ART:
		return "a trusting Maud should promise the lesson"
	_run(w, 9 * Clock.HOUR)
	if not pc.spells.has(Dark.ART):
		return "nine hours beside Maud should teach the art (learning %s)" % [pc.learning]
	if absf(Needs.rate_mult(pc, "belonging") - 1.3) > 1e-9:
		return "and belonging is harder to come by for good: %s" % [pc.modifiers]
	if not w.events.any(func(ev): return ev.kind == "learned_spell" and ev.data.spell == Dark.ART and ev.who == [pc.id, maud.id]):
		return "learning the art belongs in the history"
	return ""


func the_commands_check_their_arguments() -> String:
	var w := _dark_world(["hearthglow", "mend", "firebolt", Dark.ART], 6)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var maud = _who(w, "Maud")
	var tamsin = _who(w, "Tamsin")
	if not Commands.apply(w, defs, {"type": "cast", "spell": Dark.ART}).contains("is not cast"):
		return "the art itself is never cast"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": w.homestead}).contains("Draw on whom"):
		return "a place can't pay"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": pc.id}).contains("yourself"):
		return "drawing on yourself is just casting"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": maud.id}).begins_with("Go up to"):
		return "the payer must be within the art's reach"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "firebolt", "target": hale.id, "from": hale.id}).contains("thrower's own"):
		return "a bolt's price can't be drawn from someone"
	tamsin.alive = false
	_beside(w, tamsin, pc)
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": tamsin.id}).contains("is dead"):
		return "the dead can't pay"
	hale.needs["food"] = 0.0
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": hale.id}).contains("nothing left"):
		return "someone with the need empty has nothing to draw on"
	hale.needs["food"] = 100.0
	if not Commands.apply(w, defs, {"type": "cast", "spell": "mend", "from": hale.id}).contains("nothing to mend"):
		return "the spell's own refusals still apply"
	if Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "from": hale.id}) != "":
		return "and a proper dark cast goes through"
	return ""


func a_world_with_dark_magic_round_trips() -> String:
	var dir := ProjectSettings.globalize_path("user://check_dark_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _dark_world(["hearthglow", "keep", Dark.ART], 3)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	for sp in ["hearthglow", "keep"]:
		var err := _cast(w, sp, hale)
		if err != "":
			return err
	Sim.run(w, defs, Clock.HOUR)
	s.save(w, defs, "t")
	var r := s.load_world(defs)
	if r.world == null:
		return r.fatal
	var w2: World = r.world
	var hale2 = _who(w2, "Hale")
	if hale2.ai.get("drained", []) != hale.ai.get("drained", []) or w2.pc_entity().spells != pc.spells:
		return "the victim's memory and the art should survive a save: %s vs %s" % [hale2.ai.get("drained"), hale.ai.get("drained")]
	if _form(w) != _form(w2):
		return "the loaded world should be the saved one"
	# Through the next day change (the suspicion check) in both.
	var to_day: int = Clock.DAY - w.time % Clock.DAY + 10 * 60
	for x in [w, w2]:
		_run(x, to_day)
	s.wipe()
	if _form(w) != _form(w2):
		return "a world with dark magic should continue identically after a reload"
	if not _events(w2, "suspects").any(func(ev): return ev.who == [hale2.id, w2.pc]):
		return "the day change should have brought the suspicion in the reloaded world too"
	var p := Invariants.check(w2, defs)
	return "" if p.is_empty() else "%s" % p


func an_old_world_still_loads() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v11_conditions_owner.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.spells.has(Dark.ART):
			return "%s shouldn't come through knowing the dark art" % e.name
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "an old world should pass its invariants: %s" % p
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	return ""
