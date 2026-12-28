extends SceneTree
## 0.42 (docs/RELEASE_042_PLAN.md, piece M): magic with a shape. The tree (`requires_spells`:
## taught, worked out and read only on top of what it builds on), bolts paid in different
## needs (the hardest that can be paid is thrown; the player can name one), frost shard's
## chill, stone fist's reach, thunderbolt's double price, Quicken (a field), Calm (beasts,
## taming), Far sight (the household's map), villagers' use of them (reflex, the day, a fight),
## natures choosing spells, sites holding their own writing, round trips and older worlds.
## Scripted fights print a table (a mage against a wolf and against three) and assert only
## the shape: no deaths from paying, a bolt mage is a fair match for a wolf.
## tests/test_spells.py runs it.
##   godot --headless --path game --script res://tools/check_spells.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const SEEDS := 16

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
	for name in ["the_tree_is_in_the_data", "the_tree_gates_teaching_and_working_out", "lessons_and_natures_follow_the_tree",
			"bolts_spread_the_price_over_needs", "the_player_names_the_bolt", "frost_shard_chills_once",
			"stone_fist_is_close_work", "thunderbolt_costs_both", "quicken_hurries_a_field_once",
			"villagers_quicken_their_fields", "calm_turns_wolves_and_soothes_beasts", "calm_in_a_fight",
			"far_sight_fills_in_the_map", "sites_hold_their_own_writing", "fights_against_a_wolf",
			"fights_against_a_band", "the_new_state_round_trips", "older_worlds_learn_maud_the_new_arts"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _learn(w: World, e, spells: Array) -> void:
	for sp in spells:
		Magic.learn(w, defs, e, String(sp))


## 0.50: every place's land at rest again (systems/strain.gd), for checks that cast many times
## over to measure a spell's own odds.
func _land_at_rest(w) -> void:
	for pl in w.map.places:
		var pe = w.entities.get(int(w.place_ids.get(pl.id, -1)))
		if pe != null:
			pe.ai.erase("strain")


func _full(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


## A walkable tile outside every place's area (a wolf gives up on anyone inside a settlement).
func _wild_tile(w: World, from: Vector2i, margin := 6) -> Vector2i:
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.warmth_at(p) > 0.0:
					continue
				var clear := true
				for pl in w.map.places:
					var a: Rect2i = Places.area(w, pl.id)
					var ddx := maxi(a.position.x - p.x, maxi(0, p.x - (a.end.x - 1)))
					var ddy := maxi(a.position.y - p.y, maxi(0, p.y - (a.end.y - 1)))
					if maxi(ddx, ddy) < margin:
						clear = false
				if clear and _tile_at(w, p, 4).x >= 0:
					return p
	return Vector2i(-1, -1)


## A walkable, empty tile touching a structure.
func _beside_structure(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for dy in range(-1, int(fp[1]) + 1):
		for dx in range(-1, int(fp[0]) + 1):
			var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
			if (dx >= 0 and dx < int(fp[0]) and dy >= 0 and dy < int(fp[1])) or not w.map.walkable(p) or w.structure_at(p) != null:
				continue
			return p
	return Vector2i(-1, -1)


func _structure(w: World, type: String) -> Variant:
	for s in w.structures:
		if s.type == type:
			return s
	return null


func _until_over(w: World, minutes: int) -> void:
	for i in minutes:
		Sim.run(w, defs, 60)
		var fighting := false
		for id in w.entity_ids():
			if not w.entities[id].combat.is_empty():
				fighting = true
		if not fighting:
			return


# --- the tree --------------------------------------------------------------------------

func the_tree_is_in_the_data() -> String:
	var roots := {"frost_shard": ["glimmer"], "stone_fist": ["hearthglow"], "thunderbolt": ["firebolt", "frost_shard"],
			"quicken": ["mend"], "calm": ["ward"], "far_sight": ["glimmer"]}
	for sp in roots:
		if not defs.has("spells", sp):
			return "%s should be in the data" % sp
		if defs.get_def("spells", sp).get("requires_spells", []) != roots[sp]:
			return "%s builds on %s (got %s)" % [sp, roots[sp], defs.get_def("spells", sp).get("requires_spells", [])]
	# Combat spells are paid in different needs: a mage's balance is a real choice.
	var needs := {}
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		if d.kind == "combat":
			needs[String(d.cast_cost.need)] = true
	if needs.size() < 3:
		return "bolts should draw on at least three needs: %s" % [needs.keys()]
	# Nothing is free, and the strong bite.
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		# 0.57: a price may be HP (Knit's cast) or an attribute lost for good (Knit's learning)
		var cc: Dictionary = d.get("cast_cost", {})
		var cast_free: bool = float(cc.get("drain", 0.0)) <= 0.0 and int(cc.get("hp", 0)) <= 0
		var learn_free: bool = float(d.learn_cost.get("rate_mult", 1.0)) <= 1.0 and not d.learn_cost.has("attribute") and d.learn_cost.get("also", []).is_empty()
		if d.kind != "art" and (cast_free or (learn_free and not d.get("innate", false))):   # (0.58: Tend the land costs nothing to know: it is anyone's who knows magic)
			return "%s is free somewhere: %s %s" % [id, d.cast_cost, d.learn_cost]
	var thunder := 0.0
	for part in Magic.costs(defs, "thunderbolt"):
		thunder += float(part.drain)
	if thunder <= 25.0:
		return "the heaviest bolt should cost the most (%s)" % thunder
	if Magic.opens(defs, "glimmer") != ["far_sight", "frost_shard"]:
		return "glimmer opens far sight and frost shard: %s" % [Magic.opens(defs, "glimmer")]
	if defs.get_def("spells", "thunderbolt").get("experiment", false):
		return "thunderbolt is never worked out alone: it is found or taught"
	return ""


func the_tree_gates_teaching_and_working_out() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["magic"] = 4.0
	_learn(w, pc, ["hearthglow"])
	var why := Magic.can_learn(defs, pc, "frost_shard")
	if not why.contains("builds on glimmer"):
		return "frost shard without glimmer should say what it builds on: '%s'" % why
	if not Magic.can_learn(defs, pc, "thunderbolt").contains("firebolt and frost shard"):
		return "thunderbolt names both its roots: '%s'" % Magic.can_learn(defs, pc, "thunderbolt")
	if Magic.can_learn(defs, pc, "stone_fist") != "":
		return "hearthglow known, stone fist can be learned: '%s'" % Magic.can_learn(defs, pc, "stone_fist")
	if Magic.experimentable(defs, pc).has("frost_shard") or not Magic.experimentable(defs, pc).has("stone_fist"):
		return "working out follows the tree: %s" % [Magic.experimentable(defs, pc)]
	if not Magic.experiment_refusal(w, defs, pc, "far_sight").contains("builds on glimmer"):
		return "a named attempt past the tree is refused: '%s'" % Magic.experiment_refusal(w, defs, pc, "far_sight")
	if Magic.way_on(defs, pc) != ["stone_fist", "warmth_weave", "witchfyre"]:   # (0.64: and Warmth-weave, an enchantment on it; 0.90: and witchfyre)
		return "the way on from hearthglow is stone fist, warmth-weave and witchfyre: %s" % [Magic.way_on(defs, pc)]
	_learn(w, pc, ["glimmer"])
	if Magic.way_on(defs, pc) != ["far_sight", "frost_shard", "stone_fist", "warmth_weave", "witchfyre"]:   # (0.90: witchfyre still open from hearthglow)
		return "glimmer opens far sight and frost shard: %s" % [Magic.way_on(defs, pc)]
	if not Magic.sources_words(defs, "thunderbolt").contains("cave") or Magic.sources_words(defs, "thunderbolt").contains("worked out"):
		return "thunderbolt is had from the cave and teaching: '%s'" % Magic.sources_words(defs, "thunderbolt")
	# Asking Maud for calm before ward: the Talk sheet's row says why not.
	var maud = _who(w, "Maud")
	maud.pos = pc.pos + Vector2i(1, 0)
	maud.action = null
	load("res://sim/systems/social.gd").form(w, "friend", pc.id, maud.id)
	w.opinions[Vector2i(pc.id, maud.id)] = 70.0
	w.opinions[Vector2i(maud.id, pc.id)] = 70.0
	var row := "(not offered)"
	for o in load("res://sim/systems/requests.gd").options(w, defs, pc, maud):
		if String(o[0]) == "teach_spell:calm":
			row = String(o[2])
	if not row.contains("ward"):
		return "Maud's calm lesson should wait for ward: '%s'" % row
	return ""


func lessons_and_natures_follow_the_tree() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	var bree = _who(w, "Bree")   # curious and caring
	var hale = _who(w, "Hale")   # caring and steady
	for s in [bree, hale]:
		s.skills["magic"] = 2.0
		for sk in maud.skills:   # nothing else to be taught first
			s.skills[sk] = maxf(float(s.skills.get(sk, 0.0)), float(maud.skills[sk]))
		Knowledge.know_all(defs, s)   # (0.68: nor a recipe of hers: a lesson passes recipes before spells)
		maud.ai["plans"] = []
		w.opinions[Vector2i(s.id, maud.id)] = 70.0
		w.opinions[Vector2i(maud.id, s.id)] = 70.0
	var b := Fellowship.lesson_for(w, defs, maud, bree)
	if String(b.get("spell", "")) != "glimmer":
		return "curious Bree reaches for the light first: %s" % [b]
	var h := Fellowship.lesson_for(w, defs, maud, hale)
	if not String(h.get("spell", "")) in ["ward", "mend", "knit"]:
		return "caring Hale reaches for a ward or a mending first (calm waits for ward): %s" % [h]
	hale.ai["traits"] = ["steady", "curious"]
	var order := Fellowship._by_nature(defs, hale, ["firebolt", "glimmer", "quicken", "far_sight"])
	if order != ["quicken", "glimmer", "far_sight", "firebolt"]:
		return "steady first the household's arts, then curious's light and far sight: %s" % [order]
	var orrin = _who(w, "Orrin")   # bold and ambitious
	if Fellowship._by_nature(defs, orrin, ["calm", "quicken", "stone_fist", "firebolt"])[0] != "stone_fist":
		return "the bold reach for a bolt: %s" % [Fellowship._by_nature(defs, orrin, ["calm", "quicken", "stone_fist", "firebolt"])]
	# Lessons never hand on a spell whose roots the student lacks.
	_learn(w, hale, ["mend"])
	for i in 20:
		var l := Fellowship.lesson_for(w, defs, maud, hale)
		if String(l.get("spell", "")) == "calm":
			return "calm before ward"
	return ""


# --- bolts -----------------------------------------------------------------------------

func bolts_spread_the_price_over_needs() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_learn(w, hale, ["glimmer", "firebolt", "frost_shard"])
	_full(hale)
	if String(Magic.ready_bolt(defs, hale, true).get("id", "")) != "firebolt":
		return "full, the hardest bolt is thrown: %s" % Magic.ready_bolt(defs, hale, true).get("id", "")
	# (0.68: chilled is from the data: five short of what a firebolt leaves above the weak stage;
	# it was 60 at 25 a bolt)
	hale.needs["warmth"] = Magic.weak_floor(defs.get_def("needs", "warmth")) + float(Magic.costs(defs, "firebolt", hale)[0].drain) - 5.0
	if String(Magic.ready_bolt(defs, hale, true).get("id", "")) != "frost_shard":
		return "chilled, a neighbour throws the bolt paid in water: %s" % Magic.ready_bolt(defs, hale, true).get("id", "")
	hale.needs["water"] = 50.0   # (0.57: frost shard is paid in water)
	if Magic.bolt_ready(defs, hale, true):
		return "chilled and thirsty, a neighbour throws nothing"
	if Combat.effective_method(w, defs, hale) == "magic":
		return "too spent, the stance falls back"
	if Stances.method_scores(defs, hale).magic < 0.0:
		return "the stance still counts the best bolt known"
	return ""


func the_player_names_the_bolt() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_learn(w, pc, ["glimmer", "firebolt", "frost_shard"])
	_full(pc)
	if String(Magic.bolt_weapon(defs, pc).spell) != "firebolt":
		return "with nothing named, the hardest"
	if Commands.apply(w, defs, {"type": "choose_bolt", "spell": "frost_shard"}) != "":
		return "naming a bolt known should work"
	if String(Magic.bolt_weapon(defs, pc).spell) != "frost_shard" or Combat.reach(defs, pc, "magic") != 6:
		return "the named bolt is thrown, at its reach: %s %d" % [Magic.bolt_weapon(defs, pc), Combat.reach(defs, pc, "magic")]
	pc.needs["water"] = 10.0   # (0.57: frost shard is paid in water)
	if String(Magic.bolt_weapon(defs, pc).spell) != "firebolt":
		return "a named bolt that would drop you (a collapse counts) gives way to one that won't: %s" % Magic.bolt_weapon(defs, pc)
	pc.needs["warmth"] = 20.0
	if Magic.bolt_ready(defs, pc, false):
		return "nothing payable short of the deadly stage: no bolt"
	if Commands.apply(w, defs, {"type": "choose_bolt", "spell": "thunderbolt"}).is_empty():
		return "a bolt not known can't be named"
	if Commands.apply(w, defs, {"type": "choose_bolt", "spell": "glimmer"}).is_empty():
		return "a spell that isn't a bolt can't be named"
	return ""


func frost_shard_chills_once() -> String:
	var w := _world(9, false)
	var pc := w.pc_entity()
	pc.pos = _wild_tile(w, pc.pos)
	pc.skills["magic"] = 1.0
	_learn(w, pc, ["glimmer", "frost_shard"])
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 5))
	wolf.needs["food"] = 20.0
	Combat.set_stance(w, defs, pc, "defensive", "magic")
	Combat.engage(w, defs, pc, wolf)
	Sim.step(w, defs)
	if _events(w, "attacked").filter(func(ev): return ev.who[0] == pc.id and ev.data.spell == "frost_shard").is_empty():
		return "the first round should be a frost shard"
	if not wolf.alive:
		return ""
	if not wolf.combat.get("chilled", false) or int(wolf.combat.get("move", 0)) >= 0:
		return "the wolf should be chilled, its closing set back: %s" % [wolf.combat]
	var after_one := int(wolf.combat.move)
	Magic.struck(w, defs, pc, wolf, "frost_shard")
	if int(wolf.combat.move) != after_one:
		return "a second shard doesn't freeze it in place"
	return ""


func stone_fist_is_close_work() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_learn(w, pc, ["hearthglow", "stone_fist"])
	_full(pc)
	if Combat.reach(defs, pc, "magic") != 1:
		return "stone fist is thrown at arm's length: reach %d" % Combat.reach(defs, pc, "magic")
	if not Magic.effect_words(defs, "stone_fist").contains("arm's length"):
		return "its words say so: %s" % Magic.effect_words(defs, "stone_fist")
	var food: float = pc.needs.food
	Magic.pay(w, defs, pc, "stone_fist", -1)
	if absf(pc.needs.food - (food - 20.0)) > 1e-6:
		return "each blow costs 20 food"
	return ""


func thunderbolt_costs_both() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_learn(w, hale, ["glimmer", "firebolt", "frost_shard", "thunderbolt"])
	_full(hale)
	if String(Magic.ready_bolt(defs, hale, true).get("id", "")) != "thunderbolt":
		return "rested and warm, thunder first"
	Magic.pay(w, defs, hale, "thunderbolt", -1)
	if absf(float(hale.needs.warmth) - 80.0) > 1e-6 or absf(float(hale.needs.water) - 80.0) > 1e-6:
		return "warmth and water both pay (0.57: fire and frost): %s %s" % [hale.needs.warmth, hale.needs.water]
	Magic.pay(w, defs, hale, "thunderbolt", -1)
	if Magic.affordable(defs, hale, "thunderbolt"):
		return "two thunderbolts are as many as a neighbour will throw from full"
	# (0.68: a firebolt is 15 warmth now, so at 60 a neighbour may still throw one: what two
	# thunderbolts spend is the thunder; any bolt still thrown is one they can pay for)
	var rb := String(Magic.ready_bolt(defs, hale, true).get("id", ""))
	if rb == "thunderbolt" or (rb != "" and not Magic.affordable(defs, hale, rb)):
		return "two thunderbolts spend a neighbour's thunder (warmth and water 60): %s" % rb
	if rb == "" and (Magic.affordable(defs, hale, "firebolt") or Magic.affordable(defs, hale, "frost_shard")):
		return "a bolt they can still pay for is thrown after the thunder"
	if not Magic.learn_words(defs, "thunderbolt").contains("the cold bites") or not Magic.learn_words(defs, "thunderbolt").contains("thirst"):   # (1.3: in plain words)
		return "its lasting price is warmth and water: %s" % Magic.learn_words(defs, "thunderbolt")
	return ""


# --- quicken -----------------------------------------------------------------------------

func _sown_field(w: World) -> Variant:
	var f = _structure(w, "field")
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 4.0, "tended": w.time, "neglect": 0, "failed": ""}
	return f


func quicken_hurries_a_field_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_learn(w, pc, ["mend", "quicken"])
	_full(pc)
	if not Magic.can_cast(w, defs, pc, "quicken", pc).contains("field"):
		return "away from a field there's nothing to hurry: '%s'" % Magic.can_cast(w, defs, pc, "quicken", pc)
	var f = _sown_field(w)
	pc.pos = _beside_structure(w, f)
	pc.action = null
	var food: float = pc.needs.food
	var err := Commands.apply(w, defs, {"type": "cast", "spell": "quicken"})
	if err != "":
		return "quicken beside a growing field: %s" % err
	if absf(float(f.crop.progress) - 7.0) > 1e-6 or int(f.crop.get("quickened", 0)) != 1:
		return "three days on, marked: %s" % [f.crop]
	if absf(pc.needs.food - (food - 25.0)) > 1e-6:
		return "it costs 25 food"
	if not Magic.can_cast(w, defs, pc, "quicken", pc).contains("once already"):
		return "a crop takes it once: '%s'" % Magic.can_cast(w, defs, pc, "quicken", pc)
	f.crop["progress"] = float(defs.get_def("crops", "barley").grow_days) - 1.0
	f.crop.erase("quickened")
	Commands.apply(w, defs, {"type": "cast", "spell": "quicken"})
	if not Farming.is_ripe(defs, f.crop) or float(f.crop.progress) > float(defs.get_def("crops", "barley").grow_days):
		return "a crop a day short is ripe, not past it: %s" % [f.crop]
	if _events(w, "crop_ripe").is_empty() or _events(w, "quickened").size() != 2:
		return "ripe and quickened are recorded"
	return ""


func villagers_quicken_their_fields() -> String:
	var w := _world()
	var f = _sown_field(w)
	var at := Vector2i(int(f.pos[0]), int(f.pos[1]))
	var farmer = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and Places.home_area(w, e).has_point(at):
			farmer = e
			break
	if farmer == null:
		return "the field should be someone's home field"
	farmer.skills["magic"] = 2.0
	_learn(w, farmer, ["mend", "quicken"])
	_full(farmer)
	# In the bubble: beside it, the reflex.
	var pc := w.pc_entity()
	pc.pos = _tile_at(w, at, 6)
	farmer.pos = _beside_structure(w, f)
	farmer.tier = 1
	var want := Magic.reflex(w, defs, farmer)
	if String(want.get("spell", "")) != "quicken":
		return "beside a growing home field, a villager who knows quicken casts it: %s" % [want]
	farmer.needs["food"] = 70.0
	if not Magic.reflex(w, defs, farmer).is_empty():
		return "never past the weak stage (food 70 - 25)"
	# Away: the day.
	_full(farmer)
	farmer.tier = 2
	Magic.day(w, defs)
	if int(f.crop.get("quickened", 0)) != 1 or farmer.needs.food >= 100.0:
		return "away, the day's pass quickens a home field and pays: %s %s" % [f.crop, farmer.needs.food]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


# --- calm --------------------------------------------------------------------------------

func calm_turns_wolves_and_soothes_beasts() -> String:
	var w := _world(5, false)
	var pc := w.pc_entity()
	pc.pos = _wild_tile(w, pc.pos)
	pc.skills["magic"] = 1.0
	_learn(w, pc, ["ward", "calm"])
	if not Magic.can_cast(w, defs, pc, "calm", pc).contains("Nothing within"):
		return "nothing to calm: '%s'" % Magic.can_cast(w, defs, pc, "calm", pc)
	var turned := 0
	var n := 200
	for i in n:
		_full(pc)
		_land_at_rest(w)   # 0.50: two hundred casts on one spot would strain its land (systems/strain.gd); the odds are calm's own
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 3))
		if Commands.apply(w, defs, {"type": "cast", "spell": "calm"}) != "":
			return "calm with a wolf near: %s" % Magic.can_cast(w, defs, pc, "calm", pc)
		if wolf.ai.has("leaving"):
			turned += 1
		wolf.alive = false
		wolf.pos = null
	var bite := Magic.CALM_BITE + int(floor(load("res://sim/systems/work.gd").effective_level(defs, 1.0) / 4.0))
	var expect := 1.0 - float(clampi(10 - bite, 0, 20)) / 20.0
	print("  calm vs a wolf (Willpower 10), magic 1: turned %d of %d (expected %d%%)" % [turned, n, roundi(expect * 100.0)])
	if absf(float(turned) / n - expect) > 0.1:
		return "a calming turns about %d%% of wolves: %d of %d" % [roundi(expect * 100.0), turned, n]
	# A beast to tame: soothed, and taming goes easier.
	var goat = Animals.spawn_at(w, defs, "goat", _tile_at(w, pc.pos, 2))
	var before := Livestock.tame_chance(w, defs, pc, goat, false)
	_full(pc)
	for k in [Magic.XP, Magic.MODS]:
		pc.ai.erase(k)   # (0.82: two hundred calms grow it; the plain spell's hours are the measure here)
	Commands.apply(w, defs, {"type": "cast", "spell": "calm"})
	if not Magic.calmed(w, goat):
		return "a tameable animal near is soothed"
	if absf(Livestock.tame_chance(w, defs, pc, goat, false) - minf(before + Magic.CALM_TAME, Livestock.TAME_MAX)) > 1e-6:
		return "a soothed animal tames %d%% more easily: %s -> %s" % [roundi(Magic.CALM_TAME * 100.0), before, Livestock.tame_chance(w, defs, pc, goat, false)]
	w.time += 7 * Clock.HOUR
	if Magic.calmed(w, goat):
		return "it wears off"
	return ""


func calm_in_a_fight() -> String:
	# A villager who knows it calms what hunts them; the player with Subdue + Magic too.
	var w := _world(21)
	var hale = _who(w, "Hale")
	var pc := w.pc_entity()
	var spot := _wild_tile(w, pc.pos, 8)
	pc.pos = _tile_at(w, spot, 12) if _tile_at(w, spot, 12).x >= 0 else spot + Vector2i(0, 12)
	hale.pos = spot
	hale.action = null
	hale.skills["magic"] = 2.0
	_learn(w, hale, ["ward", "calm"])
	_full(hale)
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, spot, 2))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, hale)
	Sim.run(w, defs, 30)
	var calms := _events(w, "calmed").filter(func(ev): return ev.who[0] == hale.id)
	if calms.size() != 1:
		return "Hale, set on by a wolf, calms it (once a fight): %d calmings; stance %s combat %s" % [calms.size(), hale.stance, hale.combat]
	if hale.needs.belonging >= 100.0:
		return "the calming costs belonging"
	# The player: only under the Subdue + Magic cell.
	var w2 := _world(22, false)
	var me := w2.pc_entity()
	me.pos = _wild_tile(w2, me.pos)
	_learn(w2, me, ["ward", "calm"])
	_full(me)
	Combat.set_stance(w2, defs, me, "defensive", "melee")
	var w1 = Animals.spawn_at(w2, defs, "wolf", _tile_at(w2, me.pos, 2))
	w1.needs["food"] = 20.0
	Combat.engage(w2, defs, w1, me)
	Sim.run(w2, defs, 20)
	if not _events(w2, "calmed").is_empty():
		return "the player's own stance decides: Defensive + Melee doesn't calm"
	Combat.set_stance(w2, defs, me, "subdue", "magic")
	Sim.run(w2, defs, 20)
	if _events(w2, "calmed").size() != 1:
		return "Subdue + Magic calms first: %d" % _events(w2, "calmed").size()
	var p := Invariants.check(w, defs) + Invariants.check(w2, defs)
	return "" if p.is_empty() else "%s" % p


# --- far sight ---------------------------------------------------------------------------

func far_sight_fills_in_the_map() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_learn(w, pc, ["glimmer", "far_sight"])
	_full(pc)
	var before := Explore.share(w, defs)
	var spot := _wild_tile(w, pc.pos, 30)
	pc.pos = spot
	if Commands.apply(w, defs, {"type": "cast", "spell": "far_sight"}) != "":
		return "far sight out in the wilds: %s" % Magic.can_cast(w, defs, pc, "far_sight", pc)
	var after := Explore.share(w, defs)
	if after <= before:
		return "the map should fill in: %s -> %s" % [before, after]
	if not Explore.seen(w, defs, spot + Vector2i(30, 0)) and not Explore.seen(w, defs, spot - Vector2i(30, 0)):
		return "thirty tiles off is seen"
	_full(pc)
	if not Magic.can_cast(w, defs, pc, "far_sight", pc).contains("known already"):
		return "a second casting from the same spot shows nothing new: '%s'" % Magic.can_cast(w, defs, pc, "far_sight", pc)
	var orrin = _who(w, "Orrin")
	_learn(w, orrin, ["glimmer", "far_sight"])
	if not Magic.can_cast(w, defs, orrin, "far_sight", orrin).contains("no one to tell"):
		return "far sight is the household's: '%s'" % Magic.can_cast(w, defs, orrin, "far_sight", orrin)
	return ""


# --- sites -------------------------------------------------------------------------------

func _search_until(w: World, e, site: Dictionary, wanted: Array, tries := 200) -> Dictionary:
	for i in tries:
		site["searched"] = 0
		Ruins.search(w, defs, e)
		var ev: Dictionary = w.events[-1] if not w.events.is_empty() else {}
		if ev.get("kind", "") == "searched_ruin" and String(ev.data.get("what", "")) in wanted:
			return ev
	return {}


func sites_hold_their_own_writing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["magic"] = 2.0
	_learn(w, pc, ["hearthglow"])
	var cave = _structure(w, "cave")
	if cave == null:
		return "the cave should stand"
	pc.pos = _beside_structure(w, cave)
	# 0.69.1: a site's writing is a spell scroll (systems/calligraphy.gd): what the finder could read
	# first; read, it is theirs; then the rest, which says what it builds on when read
	var ev := _search_until(w, pc, cave, ["scroll"])
	if ev.is_empty() or String(ev.data.get("spell", "")) != "stone_fist" or pc.spells.has("stone_fist"):
		return "the cave's writing a hearthglow caster can read is stone fist, as a scroll: %s" % [ev]
	if Commands.apply(w, defs, {"type": "read", "item": "spell_scroll", "plan": "spell:stone_fist"}) != "" or not pc.spells.has("stone_fist"):
		return "the scroll read"
	ev = _search_until(w, pc, cave, ["scroll"])
	var rest := String(ev.data.get("spell", "")) if not ev.is_empty() else ""
	if rest == "" or rest == "stone_fist" or Magic.can_learn(defs, pc, rest) == "":
		return "the rest is beyond them: %s" % [ev]
	var why := Commands.apply(w, defs, {"type": "read", "item": "spell_scroll", "plan": "spell:" + rest})
	if why == "" or not (why.contains("builds on") or why.contains("magic")):
		return "...and says what it builds on: '%s'" % why
	var hut = _structure(w, "healers_hut")
	pc.pos = _beside_structure(w, hut)
	ev = _search_until(w, pc, hut, ["scroll"])
	if ev.is_empty() or not String(ev.data.get("spell", "")) in ["mend", "knit"]:
		return "the healer's hut holds its own arts, root first: %s" % [ev]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


# --- fights ------------------------------------------------------------------------------

## Wren, magic 4, Defensive + `method`, against `wolves` wolves that set on her from four
## tiles off, in the wilds. What happened, and what it cost.
func _fight(p_seed: int, spells: Array, method: String, wolves: int, kit: Array = [], intent := "defensive") -> Dictionary:
	var w := _world(p_seed, false)
	var pc := w.pc_entity()
	pc.pos = _wild_tile(w, pc.pos)
	pc.skills["magic"] = 4.0
	_learn(w, pc, spells)
	for item in kit:
		Inventory.add(pc.inventory, item, 1)
		w.ledger_change(item, 1)
	_full(pc)
	var start := pc.needs.duplicate()
	Combat.set_stance(w, defs, pc, intent, method)
	var pack := []
	for i in wolves:
		var at := _tile_at(w, pc.pos, 4 + i)
		var wolf = Animals.spawn_at(w, defs, "wolf", at)
		wolf.needs["food"] = 20.0
		Combat.engage(w, defs, wolf, pc)
		pack.append(wolf)
	_until_over(w, 60)
	var bolts := _events(w, "cast").filter(func(ev): return ev.who[0] == pc.id).size()
	var low := 100.0
	for n in ["warmth", "rest", "food", "water"]:
		low = minf(low, float(pc.needs[n]))
	return {"alive": pc.alive, "str": int(pc.attributes.strength), "beaten": pack.filter(func(x): return not x.alive or x.ai.has("leaving")).size(),
			"bolts": bolts, "warmth": float(start.warmth) - float(pc.needs.warmth), "rest": float(start.rest) - float(pc.needs.rest), "water": float(start.water) - float(pc.needs.water),
			"food": float(start.food) - float(pc.needs.food), "low": low, "collapsed": pc.action != null and pc.action.type == "sleep",
			"problems": Invariants.check(w, defs)}


func _table(label: String, spells: Array, method: String, wolves: int, kit: Array = [], intent := "defensive", n := SEEDS) -> Dictionary:
	var t := {"n": n, "died": 0, "hurt": 0, "won": 0, "bolts": 0.0, "warmth": 0.0, "rest": 0.0, "water": 0.0, "food": 0.0, "collapsed": 0, "problems": PackedStringArray()}
	for s in n:
		var r := _fight(300 + s, spells, method, wolves, kit, intent)
		if not r.alive:
			t.died += 1
		elif r.str < 10:
			t.hurt += 1
		if r.beaten == wolves:
			t.won += 1
		t.bolts += float(r.bolts) / n
		t.warmth += r.warmth / n
		t.rest += r.rest / n
		t.water += r.water / n
		t.food += r.food / n
		if r.collapsed:
			t.collapsed += 1
		t.problems.append_array(r.problems)
	print("  %-34s died %2d  hurt %2d  won %2d/%d  casts %4.1f  warmth -%3d  rest -%3d  food -%3d" % [label, t.died, t.hurt, t.won, n, t.bolts, roundi(t.warmth), roundi(t.rest), roundi(t.food)])
	return t


func fights_against_a_wolf() -> String:
	print("  -- Wren (magic 4) against one wolf, %d seeds --" % SEEDS)
	var club := _table("club, melee", [], "melee", 1, ["club"])
	# 0.70: firebolt and thunderbolt over four times the seeds: the two are close (64 seeds: won 55
	# vs 59 on 0.70, 57 vs 57 on 0.69), and over 16 one seed either way decided "hits hardest"
	# (the new herds at founding moved the draws: won 14 vs 13)
	var fire := _table("firebolt", ["firebolt"], "magic", 1, [], "defensive", SEEDS * 4)
	var frost := _table("frost shard", ["glimmer", "frost_shard"], "magic", 1)
	var fist := _table("stone fist", ["hearthglow", "stone_fist"], "magic", 1)
	var club_bold := _table("club, melee, aggressive", [], "melee", 1, ["club"], "aggressive")
	var fist_bold := _table("stone fist, aggressive", ["hearthglow", "stone_fist"], "magic", 1, [], "aggressive")
	var thunder := _table("thunderbolt", ["glimmer", "firebolt", "frost_shard", "thunderbolt"], "magic", 1, [], "defensive", SEEDS * 4)
	var calm := _table("calm (subdue + magic), club", ["ward", "calm"], "magic", 1, ["club"], "subdue")
	for t in [club, fire, frost, fist, club_bold, fist_bold, thunder, calm]:
		if not t.problems.is_empty():
			return "%s" % t.problems
		if t.collapsed > 0:
			return "no stance casts its caster into a collapse"
	# Stone fist is close work: a defensive caster bitten below three in ten runs, as with a
	# club; going in hard (the bold's way) it beats the club.
	if fist_bold.won < club_bold.won or fist_bold.died > club_bold.died:
		return "going in hard, stone fist should beat a club (won %d vs %d)" % [fist_bold.won, club_bold.won]
	if fire.won * 2 < int(fire.n) or frost.won * 2 < int(frost.n):
		return "a bolt mage is a fair match for a wolf (firebolt won %d, frost %d)" % [fire.won, frost.won]
	if thunder.won < fire.won or thunder.died > fire.died:
		return "thunderbolt hits hardest (won %d vs firebolt %d)" % [thunder.won, fire.won]
	if fire.warmth < 20.0 or frost.water < 10.0 or fist.food < 15.0:
		return "each pays in its own need"
	return ""


func fights_against_a_band() -> String:
	print("  -- Wren (magic 4) against three wolves, %d seeds --" % SEEDS)
	var club := _table("club, melee", [], "melee", 3, ["club"])
	var fire := _table("firebolt", ["firebolt"], "magic", 3)
	var both := _table("firebolt + frost shard", ["glimmer", "firebolt", "frost_shard"], "magic", 3)
	var thunder := _table("thunderbolt (+ fire, frost)", ["glimmer", "firebolt", "frost_shard", "thunderbolt"], "magic", 3)
	for t in [club, fire, both, thunder]:
		if not t.problems.is_empty():
			return "%s" % t.problems
		if t.collapsed > 0:
			return "no stance casts its caster into a collapse"
	if both.bolts <= fire.bolts:
		return "two bolts of different prices throw more than one (%.1f vs %.1f)" % [both.bolts, fire.bolts]
	# (0.54: one seed in 16 either way is the draws: cloth054's feral flocks moved them, 12 vs 14 to 14 vs 13.
	# 0.66: two: the slower blows leave a lone caster dead in 13-15 of 16 against three wolves
	# whatever she knows (club 14, firebolt 13, both 15, thunder 12), so the draws are most of it)
	if both.died > fire.died + 2:
		return "spreading the price shouldn't kill more (%d vs %d)" % [both.died, fire.died]
	return ""


# --- saves -------------------------------------------------------------------------------

func the_new_state_round_trips() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_learn(w, pc, ["mend", "quicken", "glimmer", "frost_shard", "firebolt", "ward", "calm"])
	_full(pc)
	var f = _sown_field(w)
	pc.pos = _beside_structure(w, f)
	pc.action = null
	Commands.apply(w, defs, {"type": "cast", "spell": "quicken"})
	Commands.apply(w, defs, {"type": "choose_bolt", "spell": "frost_shard"})
	var goat = Animals.spawn_at(w, defs, "goat", _tile_at(w, pc.pos, 2))
	_full(pc)
	Commands.apply(w, defs, {"type": "cast", "spell": "calm"})
	if int(f.crop.get("quickened", 0)) != 1 or String(pc.ai.get("bolt", "")) != "frost_shard" or not Magic.calmed(w, goat):
		return "the scenario should have set the state: %s %s" % [f.crop, pc.ai.get("bolt", "")]
	var dir := ProjectSettings.globalize_path("user://check_spells_tmp")
	var s := Store.new(dir)
	s.wipe()
	s.save(w, defs, "t")
	var r := s.load_world(defs)
	s.wipe()
	if r.world == null:
		return r.fatal
	if _form(w) != _form(r.world):
		return "a world with a quickened field, a named bolt and a calmed goat should round-trip"
	var w2: World = r.world
	Sim.run(w, defs, 2 * Clock.HOUR)
	Sim.run(w2, defs, 2 * Clock.HOUR)
	return "" if _form(w) == _form(w2) else "and run on identically"


func older_worlds_learn_maud_the_new_arts() -> String:
	if fixtures == "":
		return "--fixtures not given"
	for f in ["v10_magic.json", "v12_far.json"]:
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var maud = _who(r.world, "Maud")
		if maud == null or not Magic.knows(maud, "quicken") or not Magic.knows(maud, "calm"):
			return "%s: Maud knows quicken and calm on load: %s" % [f, maud.spells if maud != null else "no Maud"]
		var p := Invariants.check(r.world, defs)
		if not p.is_empty():
			return "%s: %s" % [f, p]
	return ""
