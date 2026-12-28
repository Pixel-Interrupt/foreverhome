extends SceneTree
## Magic (Slice 4, docs/SLICE4_PLAN.md "M"): the hermit, the taught-gated skill, spells as
## lessons from a friend, learn costs for good, cast costs at once, the four effects (a bolt
## at range, a glow, mending, keeping), overcasting, neighbours casting and fighting with a
## bolt, the commands, the v9 -> v10 migration, and a world with spells identical after a
## reload. tests/test_magic.py runs it.
##   godot --headless --path game --script res://tools/check_magic.gd -- --fixtures /abs/fixtures/saves
## `--only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = args.get("fixtures", "")
	var only := String(args.get("only", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_hermit_is_placed", "only_the_hermit_knows_magic_at_the_start", "no_learning_by_doing_before_unlock",
			"befriending_opens_her_teaching", "teaching_magic_then_a_spell", "a_learned_spell_raises_the_need",
			"hearthglow_warms_and_costs_food", "mend_heals_and_treats", "keep_pauses_spoilage", "overcasting_collapses",
			"a_bolt_hits_at_range_and_costs_warmth", "magic_falls_back_to_melee", "a_neighbour_casts_hearthglow_when_cold",
			"a_neighbour_mends_when_hurt", "a_neighbour_fights_with_a_bolt", "the_commands_check_their_arguments",
			"a_world_with_spells_round_trips", "a_v9_world_migrates_and_gains_the_hermit",
			# magic2: working a spell out alone, knitting what has set, the ward
			"experiments_say_why_not_and_the_odds", "an_experiment_that_works_costs_the_price",
			"a_failed_experiment_costs_the_price_alone", "walking_away_from_an_experiment_costs_nothing",
			"experiments_are_deterministic", "an_open_experiment_leans_on_what_you_lack", "knit_cures_what_has_set_and_the_healer_bears_it",
			"a_neighbour_knits_only_for_someone_dear", "a_ward_turns_blows",
			"protect_with_magic_wards_the_friend_under_attack", "magic2_round_trips",
			"older_worlds_teach_maud_the_new_spells"]:
		if only != "" and name != only:
			continue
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


## A walkable tile `d` away from `from` (Chebyshev), east first.
func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	for e in d.get("entities", []):   # (0.94's ring stamp comes with a full load, Store.load_world: a world read from a file alone hasn't had it)
		if e is Dictionary and e.get("ai", {}) is Dictionary:
			e.get("ai", {}).erase("ring094")
			e.get("ai", {}).erase("age_skills130")   # (1.3: the skills' retrofit is a full load's too, and stamps the world)
	return Codec.to_json(d)


func _options(w: World, asker, target) -> Array:
	return Requests.options(w, defs, asker, target).map(func(o): return o[0])


func _why(w: World, asker, target, request: String) -> String:
	for o in Requests.options(w, defs, asker, target):
		if o[0] == request:
			return o[2]
	return "(not offered)"


# --- scenarios -------------------------------------------------------------------------

func the_hermit_is_placed() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	if maud == null:
		return "Maud should live on the map"
	if Places.home_id(w, maud) != "hermitage" or not w.place_ids.has("hermitage"):
		return "Maud's home should be the hermitage (got %s)" % Places.home_id(w, maud)
	if maud.spells != ["bulwark", "calm", "dark_art", "dispel", "dread", "firebolt", "glimmer", "hearthglow", "keep", "knit", "mend", "quicken", "steadfast", "unweave", "ward", "warding", "warmth_weave", "witchfyre"]:  # (0.90: witchfyre; 0.64: and two enchantments) the map's list, sorted (0.12: the art and glimmer too; magic2: knit, ward; 0.42: quicken, calm; 0.64: unweave, dispel and the three auras)
		return "Maud should know the four spells, sorted: %s" % [maud.spells]
	if maud.skills.get("magic", 0.0) < 6.0:
		return "Maud should know magic at 6"
	var hut = w.structure_at(Vector2i(77, 71))
	if hut == null or hut.type != "hut" or Inventory.count(hut.storage, "dried_berries") != 30:
		return "the hermitage should have a stocked hut"
	if (Vector2(maud.pos) - Vector2(w.map.spawn)).length() <= float(defs.config.tiers.bubble_radius + defs.config.tiers.hysteresis):
		return "the hermitage should be out of the bubble from the homestead"
	Sim.run(w, defs, 60)
	if maud.tier != 2:
		return "Maud should be in the settlement tier while nobody visits (tier %d)" % maud.tier
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func only_the_hermit_knows_magic_at_the_start() -> String:
	var w := _world()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or e.name == "Maud":
			continue
		if not e.spells.is_empty() or e.skills.has("magic"):
			return "%s shouldn't know any magic" % e.name
	return ""


func no_learning_by_doing_before_unlock() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Work.grow_skill(defs, pc, "magic", 10.0)
	if pc.skills.has("magic"):
		return "magic should be taught-gated: ten hours of practice gave %s" % pc.skills.magic
	var why := Magic.can_learn(defs, pc, "hearthglow")
	return "" if why.begins_with("Be taught") else "a spell lesson needs the skill first: '%s'" % why


func befriending_opens_her_teaching() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var maud = _who(w, "Maud")
	_beside(w, maud, pc)
	if "teach:magic" in _options(w, pc, maud) and _why(w, pc, maud, "teach:magic") == "":   # 0.40: the row shows, greyed, saying she teaches friends
		return "a stranger shouldn't be offered lessons"
	if _why(w, pc, maud, "befriend") == "":
		return "at opinion 0 Maud shouldn't be ready to be friends"
	var reply := _ask(w, maud, "befriend")
	if not Social.bonds_between(w, maud.id, pc.id, "friend").is_empty() or not reply.contains("well enough"):
		return "asking too soon should be declined: '%s'" % reply
	w.opinions[Vector2i(maud.id, pc.id)] = 60.0
	if _why(w, pc, maud, "befriend") != "":
		return "at opinion 60 the request should be open: %s" % _why(w, pc, maud, "befriend")
	for i in 8:  # honoured by opinion: near-certain at 60, not certain
		_ask(w, maud, "befriend")
		if not Social.bonds_between(w, maud.id, pc.id, "friend").is_empty():
			break
	if Social.bonds_between(w, maud.id, pc.id, "friend").is_empty():
		return "a warm Maud should agree to be friends"
	if not w.events.any(func(ev): return ev.kind == "bond_formed" and ev.data.type == "friend"):
		return "a friendship formed belongs in the history"
	var opts := _options(w, pc, maud)
	if not "teach:magic" in opts or not "teach_spell:hearthglow" in opts:
		return "a friend who knows magic should offer the skill and her spells: %s" % [opts]
	return "" if _why(w, pc, maud, "teach_spell:hearthglow").begins_with("Be taught") else "spells wait for the skill: %s" % _why(w, pc, maud, "teach_spell:hearthglow")


func teaching_magic_then_a_spell() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var maud = _who(w, "Maud")
	_beside(w, maud, pc)
	w.opinions[Vector2i(maud.id, pc.id)] = 100.0
	Social.form(w, "friend", maud.id, pc.id)
	_ask(w, maud, "teach:magic")
	if maud.ai.get("commit", {}).get("skill", "") != "magic":
		return "Maud should promise to teach magic"
	_run(w, 2 * Clock.HOUR)
	var hours: float = pc.learning.get("magic", 0.0)
	if hours < 1.5:
		return "two hours of teaching gave %.1f h" % hours
	pc.learning["magic"] = defs.get_def("skills", "magic").teaching_hours_to_unlock - 0.05
	maud.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "magic", "since": w.time, "until": w.time + Clock.HOUR}
	_run(w, Clock.HOUR)
	if not pc.skills.has("magic"):
		return "magic wasn't unlocked (learning %s)" % pc.learning
	if _why(w, pc, maud, "teach_spell:hearthglow") != "":
		return "with the skill, the spell lesson should be open: %s" % _why(w, pc, maud, "teach_spell:hearthglow")
	var reply := _ask(w, maud, "teach_spell:hearthglow")
	if maud.ai.get("commit", {}).get("spell", "") != "hearthglow":
		return "Maud should promise the hearthglow lesson: %s" % reply
	_run(w, 3 * Clock.HOUR)
	var progress := Magic.lesson_progress(pc, "hearthglow")
	if progress < 0.65 or progress > 0.85:   # (1.0: lessons teach at twice the pace, in half the time)
		return "three hours in, the lesson should be about three-quarters done: %.2f" % progress
	if pc.spells.has("hearthglow"):
		return "the spell shouldn't be known before the lesson's hours are in"
	_run(w, 6 * Clock.HOUR)
	if not pc.spells.has("hearthglow"):
		return "nine hours beside Maud should teach hearthglow (learning %s, commit %s, Maud %s)" % [pc.learning, maud.ai.get("commit"), maud.action]
	var mods: Array = pc.modifiers.filter(func(m): return m.get("source", "") == "spell:hearthglow")
	if mods.size() != 1 or mods[0].need != "food" or absf(float(mods[0].rate_mult) - 1.15) > 1e-9:
		return "learning should cost a lasting food modifier: %s" % [pc.modifiers]
	if not w.events.any(func(ev): return ev.kind == "learned_spell" and ev.data.spell == "hearthglow" and ev.who == [pc.id, maud.id]):
		return "learning a spell belongs in the history"
	if maud.ai.has("commit") or not _events(w, "kept_word").any(func(ev): return ev.who[0] == maud.id):
		return "the lesson taught, Maud's word is kept and her promise over (%s)" % [maud.ai.get("commit")]
	if pc.learning.has("spell:hearthglow"):
		return "the lesson's hours should be cleared once learned"
	if "teach_spell:hearthglow" in _options(w, pc, maud):
		return "a spell known isn't offered again"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_learned_spell_raises_the_need() -> String:
	var w1 := _world(5)
	var w2 := _world(5)
	Magic.learn(w2, defs, w2.pc_entity(), "hearthglow")
	if absf(Needs.rate_mult(w2.pc_entity(), "food") - 1.15) > 1e-9 or Needs.rate_mult(w1.pc_entity(), "food") != 1.0:
		return "hearthglow should make food run down x1.15: %s" % Needs.rate_mult(w2.pc_entity(), "food")
	for x in [w1, w2]:
		Sim.run(x, defs, 6 * Clock.HOUR)
	var plain: float = 100.0 - w1.pc_entity().needs.food
	var mage: float = 100.0 - w2.pc_entity().needs.food
	if absf(mage - plain * 1.15) > 0.01:
		return "six hours should cost a mage 15%% more food: %.3f vs %.3f" % [mage, plain]
	Magic.learn(w2, defs, w2.pc_entity(), "firebolt")
	return "" if absf(Needs.rate_mult(w2.pc_entity(), "warmth") - 1.3) < 1e-9 else "firebolt should make the cold bite x1.3"


func hearthglow_warms_and_costs_food() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "hearthglow")
	var felt_before := Needs.felt_temperature(w, defs, pc) - Weather.air_temp(w, defs, w.time)
	var food: float = pc.needs.food
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow"})
	if err != "":
		return "casting should work: %s" % err
	if absf(Needs.felt_temperature(w, defs, pc) - Weather.air_temp(w, defs, w.time) - felt_before - 12.0) > 1e-6:
		return "hearthglow should add 12 degrees to what Wren feels"
	if absf(pc.needs.food - (food - 20.0)) > 1e-9:
		return "hearthglow should cost 20 food (food %s)" % pc.needs.food
	var cast := _events(w, "cast")
	if cast.size() != 1 or cast[0].data.spell != "hearthglow" or cast[0].who != [pc.id]:
		return "a cast event should be recorded: %s" % [cast]
	if Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow"}) == "":
		return "a glow still on shouldn't be cast again"
	if pc.skills.get("magic", 0.0) <= 1.0:
		return "a cast is practice of magic"
	_run(w, 4 * Clock.HOUR + 2 * 60)
	if Magic.glowing(w, pc) or not pc.glow.is_empty():
		return "the glow should be gone after four hours: %s" % [pc.glow]
	if absf(Needs.felt_temperature(w, defs, pc) - Weather.air_temp(w, defs, w.time) - felt_before) > 1e-6:
		return "with the glow gone, Wren should feel as before"
	return ""


func mend_heals_and_treats() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "mend")
	pc.hp = 1
	Injuries.inflict(w, defs, pc, "deep_cut")
	Injuries.inflict(w, defs, pc, "limp")
	var rest: float = pc.needs.rest
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "mend"})
	if err != "":
		return "mend should cast: %s" % err
	if pc.hp != 5:
		return "mend should give 4 HP back (hp %d)" % pc.hp
	if pc.injuries.size() != 1:
		return "mend should treat one fresh injury (left %s)" % [pc.injuries]
	if absf(pc.needs.rest - (rest - 30.0)) > 1e-9:
		return "mend should cost 30 rest"
	var treated := _events(w, "treated")
	if treated.size() != 1 or treated[0].data.get("spell", "") != "mend":
		return "the healing should be recorded as a treatment by the spell: %s" % [treated]
	if Commands.apply(w, defs, {"type": "cast", "spell": "mend"}) != "":
		return "with an injury left, mend still has work"
	if not pc.injuries.is_empty() or pc.hp != 6:
		return "the second mend should heal the rest (hp %d, %s)" % [pc.hp, pc.injuries]
	var refused := Commands.apply(w, defs, {"type": "cast", "spell": "mend"})
	if not refused.contains("nothing to mend"):
		return "whole, there's nothing to mend: '%s'" % refused
	# On someone else, beside you.
	var hale = _who(w, "Hale")
	hale.hp = 2
	if not Commands.apply(w, defs, {"type": "cast", "spell": "mend", "target": hale.id}).begins_with("Go up to"):
		return "mend needs the patient beside you"
	_beside(w, hale, pc)
	if Commands.apply(w, defs, {"type": "cast", "spell": "mend", "target": hale.id}) != "" or hale.hp != 6:
		return "mend should heal Hale beside Wren (hp %d)" % hale.hp
	return ""


func keep_pauses_spoilage() -> String:
	var kept := _world(3)
	var plain := _world(3)
	Magic.learn(kept, defs, kept.pc_entity(), "keep")
	var water: float = kept.pc_entity().needs.water
	var err := Commands.apply(kept, defs, {"type": "cast", "spell": "keep"})
	if err != "":
		return "keep should cast: %s" % err
	if absf(kept.pc_entity().needs.water - (water - 25.0)) > 1e-9:
		return "keep should cost 25 water"
	if not Magic.keeping(kept, kept.pc_entity()):
		return "the pack should be kept"
	for x in [kept, plain]:
		Sim.run(x, defs, 12 * Clock.HOUR)
	var spoil_kept: float = kept.pc_entity().inventory.filter(func(s): return s.item == "berries")[0].spoil
	var spoil_plain: float = plain.pc_entity().inventory.filter(func(s): return s.item == "berries")[0].spoil
	if spoil_plain <= 0.0:
		return "the control's berries should have spoiled a little in twelve hours"
	if spoil_kept != 0.0:
		return "kept berries shouldn't spoil (spoil %s)" % spoil_kept
	# Stores aren't the caster's pack: the homestead's food spoils as before.
	var hut: Dictionary = kept.structures.filter(func(s): return s.type == "hut")[0]
	var in_store: float = hut.storage.filter(func(s): return s.item == "roots")[0].spoil
	if in_store <= 0.0:
		return "keep holds the caster's pack, not the hut's store"
	return ""


func overcasting_collapses() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "mend")
	pc.hp = 1
	pc.needs["rest"] = 35.0
	if Commands.apply(w, defs, {"type": "cast", "spell": "mend"}) != "":
		return "the first mend should cast"
	if absf(pc.needs.rest - 5.0) > 1e-9:
		return "rest should be 5 after the first mend"
	if Commands.apply(w, defs, {"type": "cast", "spell": "mend"}) != "":
		return "nothing stops the player overcasting (design 4.2.2)"
	if pc.needs.rest != 0.0:
		return "rest should be spent: %s" % pc.needs.rest
	if not _events(w, "need_stage").any(func(ev): return ev.who[0] == pc.id and ev.data.need == "rest" and ev.data.stage == "collapse"):
		return "the drain's stage change should be recorded as Needs would record it"
	Sim.run(w, defs, 60)
	if pc.action == null or pc.action.type != "sleep" or not pc.action.get("forced", false):
		return "spent, Wren should collapse: %s" % [pc.action]
	return "" if _events(w, "collapsed").size() == 1 else "the collapse should be recorded"


func a_bolt_hits_at_range_and_costs_warmth() -> String:
	var w := _world(9)
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "firebolt")
	pc.skills["magic"] = 8.0  # +2 on the roll
	var at := _tile_at(w, pc.pos, 4)
	var wolf = Animals.spawn_at(w, defs, "wolf", at)
	wolf.needs["food"] = 100.0
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "firebolt", "target": wolf.id})
	if err != "":
		return "casting a bolt at a wolf should start the fight: %s" % err
	if pc.stance.method != "magic" or int(pc.combat.get("target", -1)) != wolf.id:
		return "the bolt should set the method and the target: %s %s" % [pc.stance, pc.combat]
	if Combat.effective_method(w, defs, pc) != "magic" or Combat.reach(defs, pc, "magic") != 5:
		return "with a bolt known the method is magic, reach 5 (got %s, %d)" % [Combat.effective_method(w, defs, pc), Combat.reach(defs, pc, "magic")]
	var warmth: float = pc.needs.warmth
	var price: float = float(Magic.costs(defs, "firebolt", pc)[0].drain)   # (0.68: the data's price, 15 then; it was 25)
	var from: Vector2i = pc.pos
	Sim.step(w, defs)  # the first round: Wren acts before the wolf (id order), four tiles off
	var bolts := _events(w, "attacked").filter(func(ev): return ev.who[0] == pc.id)
	if bolts.size() != 1 or bolts[0].data.method != "magic" or bolts[0].data.spell != "firebolt":
		return "the first round should be a bolt: %s" % [bolts]
	if pc.pos != from or Combat.dist(at, from) != 4:
		return "the bolt should have been thrown from where Wren stood, four tiles off"
	if absf(pc.needs.warmth - (warmth - price)) > 1e-9:
		return "each bolt costs %s warmth (warmth %s)" % [price, pc.needs.warmth]
	if int(bolts[0].data.damage) < 1 + 2 - defs.get_def("animals", "wolf").armour:
		return "the roll should carry magic / 4: %s" % [bolts[0].data]
	var casts := _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id)
	if casts.size() != 1 or casts[0].data.spell != "firebolt" or int(casts[0].data.target) != wolf.id:
		return "every bolt is a cast: %s" % [casts]
	Sim.run(w, defs, 10 * 60)
	bolts = _events(w, "attacked").filter(func(ev): return ev.who[0] == pc.id and ev.data.method == "magic")
	casts = _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id)
	if bolts.size() != casts.size() or bolts.size() < 1:   # (0.82: firebolt gathers 8 rounds between throws: the wolf may be off by then)
		return "bolts and casts should match: %d bolts, %d casts" % [bolts.size(), casts.size()]
	var expected := warmth - price * casts.size()  # less the cold morning's own drain over ten minutes
	if pc.needs.warmth > expected + 1e-6 or pc.needs.warmth < expected - 3.0:
		return "the warmth should be down %s a bolt: %s after %d" % [price, pc.needs.warmth, casts.size()]
	if pc.skills.magic <= 8.0:
		return "bolts are practice of magic"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func magic_falls_back_to_melee() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Combat.set_stance(w, defs, pc, "defensive", "magic")
	if Combat.effective_method(w, defs, pc) != "melee":
		return "with no bolt known, magic falls back to melee"
	var hale = _who(w, "Hale")
	Combat.set_stance(w, defs, hale, "defensive", "magic")
	if Combat.armed(defs, _who(w, "Tamsin")):
		return "Tamsin, unarmed and spell-less, isn't armed"
	Magic.learn(w, defs, hale, "firebolt")
	if Combat.effective_method(w, defs, hale) != "magic":
		return "Hale, knowing a bolt and warm, fights with magic"
	# (0.68: from the data: five short of what leaves the weak stage's line after a bolt; it was 60 at 25)
	var cold: float = Magic.weak_floor(defs.get_def("needs", "warmth")) + float(Magic.costs(defs, "firebolt", hale)[0].drain) - 5.0
	hale.needs["warmth"] = cold
	if Combat.effective_method(w, defs, hale) != "melee":
		return "a neighbour too cold to pay for a bolt fights hand to hand"
	Magic.learn(w, defs, pc, "firebolt")
	pc.needs["warmth"] = cold
	if Combat.effective_method(w, defs, pc) != "magic":
		return "the player's character may overcast: their call"
	var tamsin = _who(w, "Tamsin")
	Magic.learn(w, defs, tamsin, "firebolt")
	return "" if Combat.armed(defs, tamsin) else "a bolt she can pay for arms Tamsin"


func a_neighbour_casts_hearthglow_when_cold() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Magic.learn(w, defs, hale, "hearthglow")
	w.ledger_change("wool_cloak", -Inventory.take(hale.inventory, "wool_cloak", 1).qty)
	hale.pos = w.map.spawn + Vector2i(0, 4)  # out of the fires' reach
	hale.action = null
	hale.needs["warmth"] = 50.0
	if w.warmth_at(hale.pos) > 0.0 or Needs.felt_temperature(w, defs, hale) >= 16.0:
		return "the scenario wants Hale cold and away from a fire (felt %.1f)" % Needs.felt_temperature(w, defs, hale)
	var food: float = hale.needs.food
	Sim.run(w, defs, 60)
	if not Magic.glowing(w, hale):
		return "cold, with no fire near, Hale should cast hearthglow (goal %s)" % hale.ai.get("goal")
	if absf(hale.needs.food - (food - 20.0)) > 0.05:  # a minute's own hunger besides
		return "his cast should cost him 20 food (food %s)" % hale.needs.food
	if not _events(w, "cast").any(func(ev): return ev.who[0] == hale.id and ev.data.spell == "hearthglow"):
		return "his cast should be recorded"
	# Not when it would leave him weak from hunger.
	var w2 := _world()
	var hale2 = _who(w2, "Hale")
	Magic.learn(w2, defs, hale2, "hearthglow")
	w2.ledger_change("wool_cloak", -Inventory.take(hale2.inventory, "wool_cloak", 1).qty)
	hale2.pos = w2.map.spawn + Vector2i(0, 4)
	hale2.action = null
	hale2.needs["warmth"] = 50.0
	hale2.needs["food"] = 65.0  # 65 - 20 = 45: below the weak stage (50)
	Sim.run(w2, defs, 60)
	return "" if not Magic.glowing(w2, hale2) else "a neighbour never casts past the weak stage"


func a_neighbour_mends_when_hurt() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Magic.learn(w, defs, hale, "mend")
	hale.hp = 1
	hale.action = null
	var rest: float = hale.needs.rest
	Sim.run(w, defs, 60)
	if hale.hp != 5:
		return "hurt, Hale should mend himself (hp %d)" % hale.hp
	if absf(hale.needs.rest - (rest - 30.0)) > 0.1:  # a minute awake besides
		return "his mend should cost him 30 rest (rest %s)" % hale.needs.rest
	Sim.run(w, defs, 60)
	return "" if hale.hp == 5 else "a point short isn't worth a mend (hp %d)" % hale.hp


func a_neighbour_fights_with_a_bolt() -> String:
	var w := _world(13)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.pos = Vector2i(50, 133)
	hale.pos = Vector2i(44, 130)
	hale.action = null
	Magic.learn(w, defs, hale, "firebolt")
	Sim.run(w, defs, 60)
	if hale.stance.method != "magic":
		return "knowing a bolt that beats his club, Hale should fight with magic: %s" % [hale.stance]
	var wolf = Animals.spawn_at(w, defs, "wolf", Vector2i(48, 130))  # four tiles off: within a bolt's reach
	wolf.needs["food"] = 100.0
	Sim.run(w, defs, 60)
	var bolts := _events(w, "attacked").filter(func(ev): return ev.who[0] == hale.id and ev.data.method == "magic")
	if bolts.is_empty():
		return "Hale, holding ground, should bolt a wolf within reach (combat %s, warmth %s)" % [hale.combat, hale.needs.warmth]
	if hale.needs.warmth >= 100.0:
		return "his bolts should have cost him warmth"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_commands_check_their_arguments() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var maud = _who(w, "Maud")
	var hale = _who(w, "Hale")
	if not Commands.apply(w, defs, {"type": "cast", "spell": "fly"}).begins_with("unknown spell"):
		return "an unknown spell should be refused"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow"}).contains("doesn't know"):
		return "a spell not known should be refused"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "firebolt"}).contains("doesn't know"):
		return "a bolt not known should be refused"
	Magic.learn(w, defs, pc, "firebolt")
	Magic.learn(w, defs, pc, "hearthglow")
	Magic.learn(w, defs, pc, "mend")
	if not Commands.apply(w, defs, {"type": "cast", "spell": "firebolt"}).contains("at what"):
		return "a bolt wants a target"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "firebolt", "target": maud.id}).contains("too far"):
		return "a bolt at someone across the map should be refused"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow", "target": hale.id}).contains("only on the caster"):
		return "hearthglow is the caster's alone"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "mend", "target": hale.id}).begins_with("Go up to"):
		return "mend reaches one tile"
	if not Commands.apply(w, defs, {"type": "cast", "spell": "mend", "target": w.homestead}).contains("on whom"):
		return "a place can't be mended"
	if not Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "teach_spell:keep"}).begins_with("Go up to"):
		return "asking needs to be near"
	_beside(w, hale, pc)
	if not Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "teach_spell:keep"}).contains("can't teach"):
		return "Hale doesn't know keep"
	return ""


func a_world_with_spells_round_trips() -> String:
	var dir := ProjectSettings.globalize_path("user://check_magic_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(11)
	var pc := w.pc_entity()
	for sp in ["hearthglow", "keep", "firebolt"]:
		Magic.learn(w, defs, pc, sp)
	Commands.apply(w, defs, {"type": "cast", "spell": "hearthglow"})
	Commands.apply(w, defs, {"type": "cast", "spell": "keep"})
	Combat.set_stance(w, defs, pc, "aggressive", "magic")
	Sim.run(w, defs, Clock.HOUR)
	s.save(w, defs, "t")
	var r := s.load_world(defs)
	if r.world == null:
		return r.fatal
	var w2: World = r.world
	var pc2 := w2.pc_entity()
	if pc2.spells != pc.spells or pc2.keep_until != pc.keep_until or pc2.glow != pc.glow or pc2.modifiers != pc.modifiers:
		return "spells, the kept pack, the glow and the learn costs should survive a save"
	if _form(w) != _form(w2):
		return "the loaded world should be the saved one"
	for x in [w, w2]:
		Sim.run(x, defs, 4 * Clock.HOUR)
	s.wipe()
	if _form(w) != _form(w2):
		return "a world with spells should continue identically after a reload"
	var p := Invariants.check(w2, defs)
	return "" if p.is_empty() else "%s" % p


func a_v9_world_migrates_and_gains_the_hermit() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v9_combat.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var maud = _who(w, "Maud")
	if maud == null or maud.spells.size() != 18 or Places.home_id(w, maud) != "hermitage":  # magic2: knit and ward joined the map's list; 0.42: quicken and calm; 0.64: five more, and Warmth-weave and Warding; 0.90: witchfyre
		return "an older world should gain the hermit on load"
	for id in w.entity_ids():
		var e = w.entities[id]
		if not Places.home_id(w, e) in ["homestead", "brackenford", "hermitage", "eastmere"]:
			continue   # (0.56: the villages of the land grown round the old map, gained on load: their wise folk know spells)
		if e.kind == "person" and e != maud and (not e.spells.is_empty() or e.keep_until != 0 or not e.glow.is_empty()):
			return "%s should come through knowing no spells" % e.name
	var hut = w.structure_at(Vector2i(77, 71))
	if hut == null or hut.type != "hut" or Inventory.count(hut.storage, "firewood") != 24:
		return "the hermitage's hut and store should arrive with her"
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "a migrated world should pass its invariants: %s" % p
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	# And saved and loaded again, nothing is placed twice.
	var dir := ProjectSettings.globalize_path("user://check_magic_tmp2")
	var s := Store.new(dir)
	s.wipe()
	s.save(w, defs, "t")
	var r2 := s.load_world(defs)
	s.wipe()
	if r2.world == null:
		return r2.fatal
	var people := 0
	for id in r2.world.entity_ids():
		if r2.world.entities[id].kind == "person" and r2.world.entities[id].name == "Maud":
			people += 1
	if people != 1 or r2.world.structures.size() != w.structures.size():
		return "a second load shouldn't place the hermitage again (%d Mauds, %d structures)" % [people, r2.world.structures.size()]
	return "" if _form(w) == _form(r2.world) else "the migrated world should round-trip"


# --- magic2: experiment, knit, ward ------------------------------------------------------

## Puts `e` on open ground within a lit fire's warmth, nearest the spawn.
func _by_fire(w: World, e) -> bool:
	for r in range(0, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = w.map.spawn + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and w.map.walkable(p) and w.structure_at(p) == null and w.warmth_at(p) > 0.0:
					e.pos = p
					e.action = null
					return true
	return false


func _has_modifier(e, source: String) -> int:
	return e.modifiers.filter(func(m): return String(m.get("source", "")) == source).size()


func experiments_say_why_not_and_the_odds() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if not Magic.experiment_refusal(w, defs, pc, "ward").contains("Be taught"):
		return "without magic, nothing can be worked out: '%s'" % Magic.experiment_refusal(w, defs, pc, "ward")
	pc.skills["magic"] = 1.0
	# 0.46.1: with no spell known, a first can be worked out (the tree keeps it to a spell that
	# builds on nothing); what stands in the way now is only the fire.
	var first := Magic.experiment_refusal(w, defs, pc, "ward")
	if first.contains("at least one spell") or not first.contains("fire"):
		return "knowing no spell, a first may be worked out (by a fire): '%s'" % first
	if Magic.experiment_open(defs, pc).any(func(sp): return not Magic.unmet(defs, pc, sp).is_empty()):
		return "a beginner's open spells build on nothing: %s" % [Magic.experiment_open(defs, pc)]
	Magic.learn(w, defs, pc, "hearthglow")
	for sp in ["knit", "dark_art"]:
		if not Magic.experiment_refusal(w, defs, pc, sp).contains("has to be taught"):
			return "%s isn't marked to be worked out alone: '%s'" % [sp, Magic.experiment_refusal(w, defs, pc, sp)]
	if not Magic.experiment_refusal(w, defs, pc, "hearthglow").contains("already knows"):
		return "a spell known isn't worked out again"
	if Magic.experimentable(defs, pc) != ["firebolt", "glimmer", "keep", "mend", "stone_fist", "ward", "witchfyre"]:   # 0.42: stone fist builds on hearthglow; 0.90: so does witchfyre
		return "the spells to try should be the marked ones not known: %s" % [Magic.experimentable(defs, pc)]
	pc.pos = w.map.spawn + Vector2i(0, 4)
	if w.warmth_at(pc.pos) > 0.0:
		return "the scenario wants a tile out of the fires' reach"
	if not Magic.experiment_refusal(w, defs, pc, "ward").contains("by a lit fire"):
		return "away from a fire, it can't be done: '%s'" % Magic.experiment_refusal(w, defs, pc, "ward")
	if not _by_fire(w, pc) or Magic.experiment_refusal(w, defs, pc, "ward") != "":
		return "by a fire, magic 1 and a spell known, it can be tried: '%s'" % Magic.experiment_refusal(w, defs, pc, "ward")
	if Magic.experiment_percent(defs, pc) != 17:  # 10% + 3% x magic 1 + 4% x one spell
		return "the odds at magic 1 with one spell should be 17%% (got %d)" % Magic.experiment_percent(defs, pc)
	pc.skills["magic"] = 20.0
	if Magic.experiment_percent(defs, pc) != 60:
		return "the odds are capped at 60%% (got %d)" % Magic.experiment_percent(defs, pc)
	var words := Magic.experiment_words(defs, pc, "ward")
	# 1.3 (magic_price_shown): the price in plain words, both outcomes; the odds are on the row's chip
	if not words.contains("If it works, you tire faster, for good") or not words.contains("If it fails, you tire faster, for a season"):
		return "the Do sheet's words should state the price plainly, both ways: '%s'" % words
	pc.combat = {"next": w.time}
	if not Magic.experiment_refusal(w, defs, pc, "ward").contains("fight"):
		return "not in a fight"
	pc.combat = {}
	if not Commands.apply(w, defs, {"type": "experiment", "spell": "fly"}).begins_with("unknown spell"):
		return "an unknown spell is refused"
	return ""


func an_experiment_that_works_costs_the_price() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "hearthglow")
	pc.skills["magic"] = 5.0
	_by_fire(w, pc)
	var err := Commands.apply(w, defs, {"type": "experiment", "spell": "ward"})
	if err != "":
		return "the attempt should start: %s" % err
	if pc.action == null or pc.action.type != "experiment" or int(pc.ai.experiment.pct) != 29:  # 10 + 15 + 4
		return "an attempt is an action with its odds fixed at the start: %s %s" % [pc.action, pc.ai.get("experiment")]
	pc.ai.experiment.pct = 100  # the roll is then certain
	var skill: float = pc.skills.magic
	_run(w, 2 * Clock.HOUR)
	if Magic.knows(pc, "ward") or pc.action == null:
		return "the attempt takes four hours"
	_run(w, 2 * Clock.HOUR + 60)
	if not Magic.knows(pc, "ward"):
		return "a certain attempt should have worked (action %s)" % [pc.action]
	if _has_modifier(pc, "spell:ward") != 1:
		return "the learn cost is paid on a success: %s" % [pc.modifiers]
	var learned := _events(w, "learned_spell").filter(func(ev): return ev.data.spell == "ward")
	if learned.size() != 1 or not learned[0].data.get("experiment", false) or learned[0].who != [pc.id]:
		return "worked out alone, with no teacher: %s" % [learned]
	if pc.action != null or pc.ai.has("experiment") or not pc.ai.has("experimented"):
		return "the attempt is over and remembered: %s %s" % [pc.action, pc.ai]
	if pc.skills.magic <= skill:
		return "an attempt is practice of magic"
	if not Commands.apply(w, defs, {"type": "experiment", "spell": "keep"}).contains("too fresh"):
		return "a rest between attempts"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_failed_experiment_costs_the_price_alone() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "hearthglow")
	_by_fire(w, pc)
	var water_before := Needs.rate_mult(pc, "water")
	if Commands.apply(w, defs, {"type": "experiment", "spell": "keep"}) != "":
		return "the attempt should start"
	pc.ai.experiment.pct = 0  # the roll then fails
	_run(w, Clock.HOUR * 4 + 60)
	if Magic.knows(pc, "keep"):
		return "a failed attempt gains nothing"
	if _has_modifier(pc, "experiment:keep") != 2 or _has_modifier(pc, "spell:keep") != 0:   # (0.57: water and food)
		return "the learn cost is paid all the same: %s" % [pc.modifiers]
	if absf(Needs.rate_mult(pc, "water") - water_before * 1.15) > 1e-6:
		return "and thirst comes 15%% faster for good (%s -> %s)" % [water_before, Needs.rate_mult(pc, "water")]
	var failed := _events(w, "experiment_failed")
	if failed.size() != 1 or failed[0].data.spell != "keep" or int(failed[0].data.pct) != 0:
		return "the failure is recorded: %s" % [failed]
	if not w.events.any(func(ev): return ev.kind == "experiment_failed"):
		return "and goes into the history"
	if not Magic.experiment_refusal(w, defs, pc, "keep").contains("too fresh"):
		return "a rest between attempts after a failure too"
	pc.ai["experimented"] = w.time - Magic.EXPERIMENT_REST
	_by_fire(w, pc)
	if Commands.apply(w, defs, {"type": "experiment", "spell": "keep"}) != "":
		return "after the rest it can be tried again: %s" % Magic.experiment_refusal(w, defs, pc, "keep")
	pc.ai.experiment.pct = 0
	_run(w, Clock.HOUR * 4 + 60)
	if _has_modifier(pc, "experiment:keep") != 4:   # (0.57: two failures, water and food each)
		return "every failure is paid for: %s" % [pc.modifiers]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func walking_away_from_an_experiment_costs_nothing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "hearthglow")
	_by_fire(w, pc)
	var mods: int = pc.modifiers.size()
	if Commands.apply(w, defs, {"type": "experiment", "spell": "ward"}) != "":
		return "the attempt should start"
	_run(w, Clock.HOUR)
	pc.action = null  # walked off (any new action replaces it)
	_run(w, 4 * Clock.HOUR)
	if Magic.knows(pc, "ward") or pc.modifiers.size() != mods or pc.ai.has("experiment") or pc.ai.has("experimented"):
		return "an attempt given up is neither won nor paid for: %s %s" % [pc.modifiers, pc.ai]
	return ""


func experiments_are_deterministic() -> String:
	var forms := []
	for i in 2:
		var w := _world(31)
		var pc := w.pc_entity()
		Magic.learn(w, defs, pc, "hearthglow")
		pc.skills["magic"] = 12.0
		_by_fire(w, pc)
		if Commands.apply(w, defs, {"type": "experiment", "spell": "glimmer"}) != "":
			return "the attempt should start"
		Sim.run(w, defs, 5 * Clock.HOUR)
		if pc.ai.has("experiment") or not pc.ai.has("experimented"):
			return "the attempt should be over after five hours"
		forms.append(_form(w))
	return "" if forms[0] == forms[1] else "the same world and the same attempt should end the same way"


## 0.34: one button. Worn out, the attempt reaches mostly for a spell that draws on rest;
## the dark spells are never reached for by chance; the spell is fixed at the start.
func an_open_experiment_leans_on_what_you_lack() -> String:
	var w := _world(41)
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "hearthglow")
	Magic.learn(w, defs, pc, "dark_art")
	pc.skills["magic"] = 6.0
	for n in pc.needs:
		pc.needs[n] = 100.0
	pc.needs["rest"] = 5.0
	if Magic.experiment_open(defs, pc).has("raise_thrall"):
		return "a dark spell shouldn't be reached for by chance"
	var lean := Magic.experiment_lean(defs, pc)
	if String(lean.get("need", "")) != "rest" or float(lean.share) < 0.8:
		return "worn out, the leaning should be rest, strongly: %s" % [lean]
	if not Magic.experiment_open_words(defs, pc).contains("draws on rest:"):   # (1.3: no share in brackets)
		return "the button should say where the thoughts lean: %s" % Magic.experiment_open_words(defs, pc)
	var rest_spells := 0
	for i in 200:
		var sp := Magic.experiment_pick(w, defs, pc)
		if String(defs.get_def("spells", sp).cast_cost.need) == "rest":
			rest_spells += 1
	if rest_spells < 150:
		return "worn out, most attempts should reach for a rest spell (%d of 200)" % rest_spells
	pc.needs["rest"] = 100.0
	pc.needs["warmth"] = 5.0
	if String(Magic.experiment_lean(defs, pc).get("need", "")) != "warmth":
		return "cold, the leaning should be warmth: %s" % [Magic.experiment_lean(defs, pc)]
	_by_fire(w, pc)
	if Commands.apply(w, defs, {"type": "experiment"}) != "":
		return "an open attempt should start: %s" % Magic.experiment_open_refusal(w, defs, pc)
	var x: Dictionary = pc.ai.get("experiment", {})
	if not x.has("open") or not String(x.get("spell", "")) in Magic.experiment_open(defs, pc) or pc.action.spell != x.spell:
		return "the spell reached for is drawn at the start and kept: %s %s" % [x, pc.action]
	while not Magic.experiment_open(defs, pc).is_empty():   # 0.42: each spell learned may open the next
		for sp in Magic.experiment_open(defs, pc):
			Magic.learn(w, defs, pc, sp)
	pc.action = null
	pc.ai.erase("experiment")
	if not Magic.experiment_open_refusal(w, defs, pc).contains("nothing left"):
		return "with every open spell known, there's nothing to reach for: '%s'" % Magic.experiment_open_refusal(w, defs, pc)
	return ""


func knit_cures_what_has_set_and_the_healer_bears_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	Magic.learn(w, defs, pc, "knit")
	Injuries.inflict(w, defs, hale, "limp")
	hale.injuries[0].since = w.time - 25 * Clock.HOUR  # past its day: it has set
	_beside(w, hale, pc)
	Injuries.inflict(w, defs, pc, "scar")
	pc.injuries[0].since = w.time - 100 * Clock.HOUR
	if not Commands.apply(w, defs, {"type": "cast", "spell": "knit"}).contains("someone else"):
		return "knit never works on the knitter"
	var hp: int = pc.hp
	var regard := Social.opinion(w, hale.id, pc.id)
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "knit", "target": hale.id})
	if err != "":
		return "knitting Hale's set limp should cast: %s" % err
	if Injuries.has(hale, "limp") or Injuries.walk_mult(defs, hale) != 1.0:
		return "Hale's limp should be gone"
	var sym := Injuries.sympathy(pc)
	if sym.get("injury", "") != "limp" or int(sym.until) != w.time + 4 * Clock.DAY or int(sym.get("for", -1)) != hale.id:
		return "Wren should bear the limp for four days: %s" % [sym]
	if absf(Injuries.walk_mult(defs, pc) - 0.7) > 1e-9:
		return "and limp like Hale did (walk %s)" % Injuries.walk_mult(defs, pc)
	if Injuries.has(pc, "limp"):
		return "a borne hurt isn't a real injury"
	if pc.hp != maxi(1, hp - Magic.hp_cost(defs, "knit")):   # 0.57 (playtest: "knit should cost strength - like a loss of HP")
		return "knitting costs %d HP at once (HP %d -> %d)" % [Magic.hp_cost(defs, "knit"), hp, pc.hp]
	if absf(Social.opinion(w, hale.id, pc.id) - (regard + Magic.KNIT_THANKS)) > 1e-6:
		return "Hale thinks better of Wren for it (%s -> %s)" % [regard, Social.opinion(w, hale.id, pc.id)]
	var k := _events(w, "knitted")
	if k.size() != 1 or k[0].who != [hale.id, pc.id] or k[0].data.injury != "limp":
		return "the knitting is recorded for the stories: %s" % [k]
	# Refusals: a fresh hurt (mend's), only a scar, one borne hurt at a time.
	_beside(w, tamsin, pc)
	Injuries.inflict(w, defs, tamsin, "deep_cut")
	if not Magic.can_cast(w, defs, pc, "knit", tamsin).contains("still fresh"):
		return "a fresh injury is for mend or medicine: '%s'" % Magic.can_cast(w, defs, pc, "knit", tamsin)
	tamsin.injuries.clear()
	Injuries.inflict(w, defs, tamsin, "scar")
	tamsin.injuries[0].since = w.time - 100 * Clock.HOUR
	if not Magic.can_cast(w, defs, pc, "knit", tamsin).contains("nothing that has set"):
		return "a scar is nothing to knit: '%s'" % Magic.can_cast(w, defs, pc, "knit", tamsin)
	Injuries.inflict(w, defs, tamsin, "lost_eye")
	if not Magic.can_cast(w, defs, pc, "knit", tamsin).contains("still bearing"):
		return "one borne hurt at a time: '%s'" % Magic.can_cast(w, defs, pc, "knit", tamsin)
	# The limp eases at its time.
	pc.ai.sympathy.until = w.time + 60
	_run(w, 120)
	if not Injuries.sympathy(pc).is_empty() or Injuries.walk_mult(defs, pc) != 1.0:
		return "the borne limp should ease at its time: %s" % [pc.ai.get("sympathy")]
	if _events(w, "sympathy_eased").size() != 1:
		return "its easing is recorded"
	# Even a lost eye (nothing else can treat it) can be knitted.
	_beside(w, tamsin, pc)
	pc.hp = pc.hp_max   # (0.57: each knit costs the healer HP: healed between the two)
	err = Commands.apply(w, defs, {"type": "cast", "spell": "knit", "target": tamsin.id})
	if err != "" or Injuries.has(tamsin, "lost_eye") or absf(Injuries.ranged_mult(defs, pc) - 0.5) > 1e-9:
		return "a lost eye knitted, its blindness borne: %s (ranged %s)" % [err, Injuries.ranged_mult(defs, pc)]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func _knit_world(regard: float) -> World:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	Magic.learn(w, defs, hale, "knit")
	Injuries.inflict(w, defs, pc, "limp")
	pc.injuries[0].since = w.time - 25 * Clock.HOUR
	w.opinions[Vector2i(hale.id, pc.id)] = regard
	_beside(w, pc, hale)
	return w


func a_neighbour_knits_only_for_someone_dear() -> String:
	# Asked: at KNIT_ASKED (40).
	var w := _knit_world(30.0)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	if not _options(w, pc, hale).has("knit"):
		return "a knitter beside you should be asked to knit a set limp: %s" % [_options(w, pc, hale)]
	if not _why(w, pc, hale, "knit").contains("think more of you"):
		return "the row says what's missing: '%s'" % _why(w, pc, hale, "knit")
	var said := _ask(w, hale, "knit")
	if not said.contains("think more of you") or not Injuries.has(pc, "limp"):
		return "at regard 30, Hale won't take the limp on: '%s'" % said
	w.opinions[Vector2i(hale.id, pc.id)] = 45.0
	var hale_hp: int = hale.hp
	said = _ask(w, hale, "knit")
	if Injuries.has(pc, "limp") or Injuries.sympathy(hale).get("injury", "") != "limp":
		return "at regard 45, asked, Hale knits the limp and bears it: '%s'" % said
	if hale.hp != maxi(1, hale_hp - Magic.hp_cost(defs, "knit")):
		return "and pays its HP: %d -> %d" % [hale_hp, hale.hp]
	# Unasked: only at KNIT_UNASKED (60), and never past the weak stage.
	var w2 := _knit_world(50.0)
	Sim.run(w2, defs, 60)
	if not Injuries.has(w2.pc_entity(), "limp"):
		return "at regard 50, Hale doesn't knit unasked"
	var w3 := _knit_world(70.0)
	Sim.run(w3, defs, 60)
	if Injuries.has(w3.pc_entity(), "limp") or Injuries.sympathy(_who(w3, "Hale")).is_empty():
		return "at regard 70, Hale knits Wren's limp of his own accord"
	var w4 := _knit_world(70.0)
	_who(w4, "Hale").hp = Magic.hp_cost(defs, "knit") + 1   # 0.57: too hurt to give more HP (affordable keeps one more than the price)
	Sim.run(w4, defs, 60)
	if not Injuries.has(w4.pc_entity(), "limp"):
		return "too tired, a neighbour doesn't knit"
	var p := Invariants.check(w3, defs)
	return "" if p.is_empty() else "%s" % p


func a_ward_turns_blows() -> String:
	var hits := []
	for warded in [true, false]:
		var w := _world(21)
		var pc := w.pc_entity()
		Magic.learn(w, defs, pc, "ward")
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 1))
		if warded:
			var rest: float = pc.needs.rest
			var err := Commands.apply(w, defs, {"type": "cast", "spell": "ward"})
			if err != "":
				return "a ward on yourself should cast: %s" % err
			if int(pc.ai.ward.until) != w.time + 6 * int(defs.config.combat.round_seconds) or Magic.ward_armour(w, defs, pc) != 2:
				return "the ward turns 2 for six rounds: %s" % [pc.ai.ward]
			if absf(pc.needs.rest - (rest - 15.0)) > 1e-9:
				return "a ward costs 15 rest"
			if not Commands.apply(w, defs, {"type": "cast", "spell": "ward"}).contains("already warded"):
				return "a ward on someone warded is refused"
			var hale = _who(w, "Hale")
			hale.pos = _tile_at(w, pc.pos, 6)
			if not Commands.apply(w, defs, {"type": "cast", "spell": "ward", "target": hale.id}).begins_with("Go up to"):
				return "a ward reaches three tiles"
		var r: Dictionary = Combat.attack(w, defs, wolf, pc)
		var ev: Dictionary = _events(w, "attacked")[-1]
		hits.append([int(r.damage), int(ev.data.get("warded", 0))])
	if hits[0][1] != 2 or hits[1][1] != 0:
		return "the blow on the warded says so: %s" % [hits]
	if hits[0][0] != maxi(0, hits[1][0] - 2):
		return "the same bite does 2 less on the warded: %s" % [hits]
	var w3 := _world()
	var pc3 := w3.pc_entity()
	Magic.learn(w3, defs, pc3, "ward")
	Commands.apply(w3, defs, {"type": "cast", "spell": "ward"})
	_run(w3, 120)
	if pc3.ai.has("ward") or Magic.ward_armour(w3, defs, pc3) != 0:
		return "the ward is gone after its rounds"
	return ""


## Wren two tiles from Hale, a wolf going for Hale; Wren in the fight with the given spells and stance.
func _protect_world(spells: Array, intent := "protect") -> Array:
	var w := _world(13)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.pos = Vector2i(50, 133)
	pc.action = null
	hale.pos = _tile_at(w, pc.pos, 2)
	hale.action = null
	for sp in spells:
		Magic.learn(w, defs, pc, sp)
	Combat.set_stance(w, defs, pc, intent, "magic")
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, hale.pos, 1))
	wolf.needs["food"] = 100.0
	Combat.engage(w, defs, wolf, hale)
	Combat.engage(w, defs, pc, wolf)
	return [w, pc, hale, wolf]


func protect_with_magic_wards_the_friend_under_attack() -> String:
	var s := _protect_world(["ward", "firebolt"])
	var w: World = s[0]
	var pc = s[1]
	var hale = s[2]
	var wolf = s[3]
	if Combat.dist(pc.pos, hale.pos) > 3 or Combat.dist(wolf.pos, hale.pos) != 1:
		return "the scenario wants Hale within a ward's reach and the wolf on him"
	var rest: float = pc.needs.rest
	Sim.step(w, defs)  # the first round: Wren acts before the wolf (id order)
	var wards := _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id and ev.data.spell == "ward")
	if wards.size() != 1 or int(wards[0].data.target) != hale.id or not Magic.warded(w, hale):
		return "Protect + Magic should ward Hale first: %s" % [_events(w, "cast")]
	if _events(w, "attacked").any(func(ev): return ev.who[0] == pc.id):
		return "the ward is the round: no bolt with it"
	if absf(pc.needs.rest - (rest - 15.0)) > 0.1:
		return "the ward costs Wren 15 rest (rest %s)" % pc.needs.rest
	var bites := _events(w, "attacked").filter(func(ev): return ev.who[0] == wolf.id and int(ev.data.target) == hale.id)
	if not bites.is_empty() and int(bites[0].data.get("warded", 0)) != 2:
		return "the wolf's bite on the warded Hale is turned: %s" % [bites]
	Sim.run(w, defs, 30)
	var bolts := _events(w, "attacked").filter(func(ev): return ev.who[0] == pc.id and ev.data.method == "magic")
	if bolts.is_empty():
		return "with Hale warded, Wren throws bolts at what attacks him (combat %s)" % [pc.combat]
	if _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id and ev.data.spell == "ward").size() != 1:
		return "no second ward while the first holds"
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % p
	# No ward known: the bolt, as before.
	var s2 := _protect_world(["firebolt"])
	Sim.step(s2[0], defs)
	if not _events(s2[0], "attacked").any(func(ev): return ev.who[0] == s2[1].id and ev.data.method == "magic"):
		return "knowing no ward, Protect + Magic throws the bolt"
	# Another intent doesn't ward.
	var s3 := _protect_world(["ward", "firebolt"], "aggressive")
	Sim.step(s3[0], defs)
	if _events(s3[0], "cast").any(func(ev): return ev.data.spell == "ward"):
		return "only Protect wards"
	return ""


func magic2_round_trips() -> String:
	var dir := ProjectSettings.globalize_path("user://check_magic2_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(11)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	for sp in ["hearthglow", "knit", "ward"]:
		Magic.learn(w, defs, pc, sp)
	pc.skills["magic"] = 4.0
	_by_fire(w, pc)
	Injuries.inflict(w, defs, hale, "broken_arm")
	hale.injuries[0].since = w.time - 13 * Clock.HOUR
	_beside(w, hale, pc)
	if Commands.apply(w, defs, {"type": "cast", "spell": "knit", "target": hale.id}) != "":
		return "the knit should cast"
	if Commands.apply(w, defs, {"type": "experiment", "spell": "keep"}) != "":
		return "the attempt should start: %s" % Magic.experiment_refusal(w, defs, pc, "keep")
	Sim.run(w, defs, 30 * 60)
	s.save(w, defs, "t")
	var r := s.load_world(defs)
	if r.world == null:
		return r.fatal
	var w2: World = r.world
	var pc2 := w2.pc_entity()
	if pc2.ai.get("experiment") != pc.ai.get("experiment") or pc2.ai.get("sympathy") != pc.ai.get("sympathy") or pc2.action != pc.action:
		return "the attempt and the borne hurt should survive a save: %s / %s" % [pc2.ai, pc.ai]
	if Combat.attr(defs, pc2, "dexterity") != Combat.attr(defs, pc, "dexterity") or Combat.attr(defs, pc, "dexterity") != 8:
		return "the borne broken arm's clumsiness should hold after a load (%d, %d)" % [Combat.attr(defs, pc, "dexterity"), Combat.attr(defs, pc2, "dexterity")]
	if _form(w) != _form(w2):
		return "the loaded world should be the saved one"
	for x in [w, w2]:
		Sim.run(x, defs, 5 * Clock.HOUR)
	s.wipe()
	if pc.ai.has("experiment") or not pc.ai.has("experimented"):
		return "the attempt should have ended"
	if _form(w) != _form(w2):
		return "the attempt should end the same way after a reload"
	var p := Invariants.check(w2, defs)
	return "" if p.is_empty() else "%s" % p


func older_worlds_teach_maud_the_new_spells() -> String:
	if fixtures == "":
		return "--fixtures not given"
	for f in ["v10_magic.json", "v12_far.json"]:
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var w: World = r.world
		var maud = _who(w, "Maud")
		if maud == null or not Magic.knows(maud, "knit") or not Magic.knows(maud, "ward"):
			return "%s: Maud should know knit and ward on load: %s" % [f, maud.spells if maud != null else "no Maud"]
		if f == "v10_magic.json" and Magic.knows(maud, "dark_art"):
			return "an art is never handed out on load (the dark art is taught on trust)"
		if _has_modifier(maud, "spell:knit") + _has_modifier(maud, "spell:ward") != 0:
			return "%s: the map's people know their spells without a price, as they came" % f
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "%s: %s" % [f, p]
		var dir := ProjectSettings.globalize_path("user://check_magic2_tmp2")
		var s := Store.new(dir)
		s.wipe()
		s.save(w, defs, "t")
		var r2 := s.load_world(defs)
		s.wipe()
		if r2.world == null:
			return r2.fatal
		if _form(w) != _form(r2.world):
			return "%s: the world with Maud's new spells should round-trip" % f
	return ""
