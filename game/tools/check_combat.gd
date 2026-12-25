extends SceneTree
## Combat (Slice 3): Cairn blows, stances, morale, allies, injuries and their treatment,
## animals (spawning, hunting, fleeing, drops, purging), the commands, determinism across a
## reload, and the v8 -> v9 migration. tests/test_combat.py runs it.
##   godot --headless --path game --script res://tools/check_combat.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const SEEDS := 20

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
	for name in ["unarmed_vs_a_wolf_is_a_bad_fight", "a_spear_and_a_cloak_make_it_survivable",
			"subdue_stops_at_strength_one", "morale_breaks_a_losing_side", "an_ally_comes_by_opinion",
			"a_treated_injury_heals_an_untreated_one_lasts", "injuries_slow_you_down",
			"a_deer_flees_and_a_sling_brings_it_down", "animals_spawn_only_in_season_and_never_beside_the_player",
			"drops_are_in_the_ledger_and_a_dead_animal_is_removed_within_a_day", "wolves_hunt_when_hungry", "walls_fires_and_company_keep_wolves_off",
			"people_fight_or_flee_by_stance", "rest_brings_hp_and_strength_back", "the_commands_check_their_arguments",
			"a_fight_is_identical_after_a_reload", "a_v8_world_migrates"]:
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


func _give(w: World, e, item: String, qty := 1) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


## A walkable tile `d` away from `from` (Chebyshev), trying east, west, south, north.
func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


## Runs time with the player character's needs kept met; returns invariant problems.
func _run(w: World, seconds: int) -> PackedStringArray:
	var pc := w.pc_entity()
	var out := PackedStringArray()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		seconds -= s
		out.append_array(Invariants.check(w, defs))
		for ev in w.events:
			if ev.kind == "invariant_failed":
				out.append_array(ev.data.problems)
		if not out.is_empty():
			return out
	return out


## Runs minute by minute until nobody's fighting (or `minutes` have passed).
func _until_over(w: World, minutes: int) -> void:
	for i in minutes:
		Sim.run(w, defs, 60)
		var fighting := false
		for id in w.entity_ids():
			if not w.entities[id].combat.is_empty():
				fighting = true
		if not fighting:
			return


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


## Wren alone, with `kit`, in a stance, against one wolf beside her that goes for her at
## once. {"alive", "strength", "hp", "wolf_alive", "wolf_fled", "injuries"}.
func _duel(p_seed: int, kit: Array, intent: String, method: String) -> Dictionary:
	var w := _world(p_seed, false)
	var wren := w.pc_entity()
	wren.pos = _wild_tile(w, wren.pos)  # in the open: a wolf gives up on anyone inside the settlement (0.12)
	for item in kit:
		_give(w, wren, item)
	Combat.set_stance(w, defs, wren, intent, method)
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 1))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, wren)
	_until_over(w, 90)
	return {"alive": wren.alive, "strength": int(wren.attributes.strength), "hp": wren.hp, "wolf_alive": wolf.alive,
			"wolf_fled": not _events(w, "fled").filter(func(e): return e.who[0] == wolf.id).is_empty(),
			"injuries": wren.injuries.size(), "problems": Invariants.check(w, defs)}


func _tally(kit: Array, intent: String, method: String) -> Dictionary:
	var t := {"died": 0, "hurt": 0, "wolf_dead": 0, "wolf_fled": 0, "injured": 0, "problems": PackedStringArray()}
	for s in SEEDS:
		var r := _duel(100 + s, kit, intent, method)
		if not r.alive:
			t.died += 1
		elif r.strength < 10:
			t.hurt += 1
		if not r.wolf_alive:
			t.wolf_dead += 1
		if r.wolf_fled:
			t.wolf_fled += 1
		if r.injuries > 0:
			t.injured += 1
		t.problems.append_array(r.problems)
	return t


# --- scenarios ------------------------------------------------------------------------

## Bare hands (d4) against a wolf (6 HP, STR 12, d6): most such fights end with Wren dead
## or bleeding Strength, and a good share dead outright.
func unarmed_vs_a_wolf_is_a_bad_fight() -> String:
	var t := _tally([], "aggressive", "melee")
	if not t.problems.is_empty():
		return "invariants: %s" % t.problems
	var bad: int = t.died + t.hurt
	print("  unarmed vs a wolf, %d fights: Wren died %d, lost Strength %d; the wolf died %d, ran %d" % [SEEDS, t.died, t.hurt, t.wolf_dead, t.wolf_fled])
	if t.died < SEEDS * 0.25 or bad < SEEDS * 0.5:  # a d4 bite (0.12 balance: lone woodcutters were dying every autumn): a bad fight, not a certain death
		return "unarmed: died %d, hurt %d, wolf dead %d, wolf fled %d of %d (expected to die in 25%%+ and come to harm in 50%%+)" % [t.died, t.hurt, t.wolf_dead, t.wolf_fled, SEEDS]
	return ""


## A spear (d8) and a hide cloak (armour 1): Wren lives through nearly every lone-wolf fight.
func a_spear_and_a_cloak_make_it_survivable() -> String:
	var t := _tally(["spear", "hide_cloak"], "aggressive", "melee")
	if not t.problems.is_empty():
		return "invariants: %s" % t.problems
	print("  spear and cloak vs a wolf, %d fights: Wren died %d, lost Strength %d; the wolf died %d, ran %d" % [SEEDS, t.died, t.hurt, t.wolf_dead, t.wolf_fled])
	if t.died > SEEDS * 0.1 or t.wolf_dead + t.wolf_fled < SEEDS * 0.8:
		return "spear and cloak: died %d, hurt %d, wolf dead %d, wolf fled %d of %d (expected to die in 10%% at most, and see the wolf off in 80%%+)" % [t.died, t.hurt, t.wolf_dead, t.wolf_fled, SEEDS]
	return ""


func subdue_stops_at_strength_one() -> String:
	var w := _world(3, false)
	var wren := w.pc_entity()
	wren.hp_max = 40
	wren.hp = 40
	_give(w, wren, "club")
	Combat.set_stance(w, defs, wren, "subdue", "melee")
	wren.pos = _wild_tile(w, wren.pos)   # 0.43: out in the open (at home the wolf gives up and outruns a club)
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 1))
	wolf.attributes["strength"] = 4
	wolf.attributes["willpower"] = 20   # 0.43: it holds its nerve (with a blow every 20 s a blooded wolf often breaks and outruns a club)
	Combat.engage(w, defs, wren, wolf)
	_until_over(w, 60)
	if not wolf.alive or int(wolf.attributes.strength) != 1:
		return "the wolf should be alive at Strength 1, is %s at %d" % ["alive" if wolf.alive else "dead", int(wolf.attributes.strength)]
	if _events(w, "subdued").is_empty() or not _events(w, "killed").is_empty():
		return "a subdued event and no kill: subdued %d, killed %d" % [_events(w, "subdued").size(), _events(w, "killed").size()]
	return "" if wren.combat.is_empty() else "Wren should be out of the fight once the wolf is beaten"


func morale_breaks_a_losing_side() -> String:
	var w := _world(5, false)
	var wren := w.pc_entity()
	# The save itself: Willpower 1 nearly always fails, 25 never does.
	var broke := 0
	for i in 20:
		wren.attributes["willpower"] = 1
		wren.combat = {"next": 0}
		wren.stance = {"intent": "defensive", "method": "melee"}
		if not Combat.morale_check(w, defs, wren):
			broke += 1
			if wren.stance.intent != "flee" or not wren.combat.get("panic", false):
				return "a failed check should put the intent to flee and mark the panic"
	wren.combat = {}
	wren.stance = {"intent": "defensive", "method": "melee"}
	if broke < 15:
		return "Willpower 1 broke only %d of 20 checks" % broke
	wren.attributes["willpower"] = 25
	for i in 20:
		wren.combat = {"next": 0}
		if not Combat.morale_check(w, defs, wren):
			return "Willpower 25 should never break"
	wren.combat = {}
	# A pair of wolves: when one dies the other is at half its side and checks its nerve;
	# and a wolf brought to 0 HP checks it too. Over several fights, some break and run.
	var fled := 0
	var fights := 0
	for s in 10:
		var x := _world(200 + s, false)
		var pc := x.pc_entity()
		pc.pos = _wild_tile(x, pc.pos)
		pc.hp_max = 60
		pc.hp = 60
		_give(x, pc, "spear")
		Combat.set_stance(x, defs, pc, "aggressive", "melee")
		var a = Animals.spawn_at(x, defs, "wolf", _tile_at(x, pc.pos, 1))
		var b = Animals.spawn_at(x, defs, "wolf", _tile_at(x, pc.pos, 2))
		Combat.engage(x, defs, a, pc)
		Combat.engage(x, defs, b, pc)
		_until_over(x, 90)
		fights += 1
		for ev in _events(x, "morale_broke"):
			if ev.who[0] == a.id or ev.who[0] == b.id:
				fled += 1
				break
		if not pc.alive:
			return "with 60 HP and a spear Wren shouldn't die to two wolves (seed %d)" % (200 + s)
	return "" if fled >= 3 else "wolves broke in only %d of %d pack fights" % [fled, fights]


func an_ally_comes_by_opinion() -> String:
	var joined := 0
	var declined := 0
	var broken := 0
	for s in 10:
		for liking in [100.0, -100.0]:
			var w := _world(300 + s)
			var wren := w.pc_entity()
			# (0.72.2: a friend from another village: a housemate always comes, whatever they think)
			var hale = _who(w, "Bree")
			hale.pos = _tile_at(w, wren.pos, 2)
			hale.tier = 1
			hale.action = null
			hale.combat = {}
			hale.stance = {"intent": "defensive", "method": "melee"}
			if not Social.bonds_between(w, hale.id, wren.id).any(func(b): return b.type == "friend"):
				Social.form(w, "friend", hale.id, wren.id, {}, true)
				w.touch_bonds()
			w.opinions[Vector2i(hale.id, wren.id)] = liking
			var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 1))
			Combat.engage(w, defs, wolf, wren)
			var came: bool = not _events(w, "ally_joined").filter(func(e): return e.who[0] == hale.id).is_empty()
			if liking > 0.0:
				if came:
					joined += 1
					if int(hale.combat.get("target", -1)) != wolf.id or hale.stance.intent != "protect":
						return "an ally who comes should target the wolf in the protect stance"
			else:
				if not came:
					declined += 1
				if not _events(w, "obligation_broken").filter(func(e): return e.who[0] == hale.id and e.data.action == "defend_from_aggressor").is_empty():
					broken += 1
	if joined < 8:
		return "a friend at opinion 100 came only %d of 10 times" % joined
	if declined < 8 or broken < 8:
		return "a friend at opinion -100 should mostly stay away (%d of 10) and break his obligation (%d of 10)" % [declined, broken]
	return ""


func a_treated_injury_heals_an_untreated_one_lasts() -> String:
	var w := _world(7)
	var wren := w.pc_entity()
	var hale = _who(w, "Hale")  # medicine 6
	hale.pos = _tile_at(w, wren.pos, 1)
	hale.action = null
	Injuries.inflict(w, defs, wren, "deep_cut")
	var err := Commands.apply(w, defs, {"type": "treat", "who": hale.id, "target": wren.id})
	if err != "" or not wren.injuries.is_empty() or _events(w, "treated").is_empty():
		return "a fresh cut should be treated away: '%s', injuries %s" % [err, wren.injuries]
	Injuries.inflict(w, defs, wren, "limp")
	w.time += 30 * Clock.HOUR  # past its 24-hour window
	err = Commands.apply(w, defs, {"type": "treat", "who": hale.id, "target": wren.id})
	if not err.begins_with("Too late") or wren.injuries.size() != 1:
		return "a day-old limp should be too late to treat: '%s'" % err
	w.time += 60 * Clock.DAY
	Injuries.tick_day(w, defs, wren)
	if wren.injuries.size() != 1:
		return "an untreated limp never heals on its own"
	Injuries.inflict(w, defs, wren, "deep_cut")
	w.time += 21 * Clock.DAY
	Injuries.tick_day(w, defs, wren)
	if wren.injuries.size() != 1 or wren.injuries[0].id != "limp" or _events(w, "injury_healed").is_empty():
		return "an untreated cut closes after twenty days: %s" % [wren.injuries]
	# Asking for treatment is a request, answered by opinion.
	w.time += Clock.HOUR
	Injuries.inflict(w, defs, wren, "broken_arm")
	w.opinions[Vector2i(hale.id, wren.id)] = 100.0
	var opts: Array = Requests_options(w, wren, hale)
	if not "treat" in opts:
		return "Hale should offer treatment: %s" % [opts]
	err = Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "treat"})
	if err != "" or Injuries.has(wren, "broken_arm"):
		return "asking a friend with medicine should get the arm set: '%s' %s" % [err, wren.injuries]
	return ""


func Requests_options(w: World, asker, target) -> Array:
	return preload("res://sim/systems/requests.gd").options(w, defs, asker, target).map(func(o): return o[0])


func injuries_slow_you_down() -> String:
	var w := _world(7, false)
	var wren := w.pc_entity()
	_give(w, wren, "sling")
	var open := Needs.capacity(defs, wren)
	var reach := Combat.reach(defs, wren, "ranged")
	Injuries.inflict(w, defs, wren, "broken_arm")
	if absf(Needs.capacity(defs, wren) - open * 0.7) > 1e-6 or Combat.attr(defs, wren, "dexterity") != 8:
		return "a broken arm: capacity x0.7 (%.2f) and Dexterity -2 (%d)" % [Needs.capacity(defs, wren), Combat.attr(defs, wren, "dexterity")]
	Injuries.inflict(w, defs, wren, "limp")
	var next := _tile_at(w, wren.pos, 1)
	var limping := Movement.step_seconds(w, defs, wren.pos, next, Needs.capacity(defs, wren) * Injuries.walk_mult(defs, wren))
	var sound := Movement.step_seconds(w, defs, wren.pos, next, open)
	if limping < sound * 1.9:
		return "a limp and a broken arm should make a step about twice as slow: %d vs %d s" % [limping, sound]
	Injuries.inflict(w, defs, wren, "lost_eye")
	return "" if Combat.reach(defs, wren, "ranged") == reach / 2 else "a lost eye should halve a sling's reach (%d -> %d)" % [reach, Combat.reach(defs, wren, "ranged")]


func a_deer_flees_and_a_sling_brings_it_down() -> String:
	var w := _world(11, false)
	var wren := w.pc_entity()
	_give(w, wren, "sling")
	wren.skills["ranged"] = 4.0
	Combat.set_stance(w, defs, wren, "aggressive", "ranged")
	var deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, wren.pos, 6))
	var err := Commands.apply(w, defs, {"type": "attack", "target": deer.id})
	if err != "":
		return err
	Sim.run(w, defs, 100)
	if not deer.alive or Combat.dist(deer.pos, wren.pos) <= 6:
		return "a hunted deer should bolt out of a sling's reach (it's %d away, %s)" % [Combat.dist(deer.pos, wren.pos), "alive" if deer.alive else "dead"]
	if deer.hp == deer.hp_max and int(deer.attributes.strength) == 6:
		return "a round of sling fire at a deer 6 tiles off should hit it"
	# Stalking: whenever it's out of reach, Wren closes to five tiles and shoots again.
	for i in 400:
		if not deer.alive:
			break
		if Combat.dist(deer.pos, wren.pos) > 6:
			var spot := Vector2i(-1, -1)
			for d in [5, 4, 3]:
				spot = _tile_at(w, deer.pos, d)
				if spot.x >= 0:
					break
			wren.pos = spot
			if not wren.combat.has("target"):
				Commands.apply(w, defs, {"type": "attack", "target": deer.id})
		Sim.run(w, defs, 10)
	if deer.alive:
		return "the deer should be down within 400 rounds (hp %d, strength %d)" % [deer.hp, int(deer.attributes.strength)]
	if Inventory.count(wren.inventory, "raw_meat") < 1 or _events(w, "hunted").is_empty():
		return "a kill should put meat in the pack and record a hunt"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "after the hunt: %s" % p


func animals_spawn_only_in_season_and_never_beside_the_player() -> String:
	var w := _world(7)
	var pc := w.pc_entity()
	for i in 1000:  # spring: deer come, wolves don't
		Animals.spawn_tick(w, defs)
	var deer := 0
	var wolves := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "animal":
			continue
		if e.animal == "wolf":
			wolves += 1
		elif e.animal == "deer":
			deer += 1
			if not w.map.has_tag(e.pos, "meadow"):
				return "a deer should appear on a meadow, not %s" % w.map.terrain_at(e.pos)
	if wolves > 0 or deer < 1 or deer > Animals.MAX_ALIVE:
		return "spring: %d deer (expected 1..%d) and %d wolves (expected none)" % [deer, Animals.MAX_ALIVE, wolves]
	Animals.clear(w)
	for i in 10:  # never within min_distance of the player, never on a structure
		var made := Animals.spawn_pack(w, defs, "wolf")
		for e in made:
			if Combat.dist(e.pos, pc.pos) < 30 or not w.map.walkable(e.pos) or w.structure_at(e.pos) != null:
				return "a wolf appeared %d tiles from Wren" % Combat.dist(e.pos, pc.pos)
		if Animals.alive_count(w) > Animals.MAX_ALIVE:
			return "more than %d animals alive" % Animals.MAX_ALIVE
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "with animals about: %s" % p
	Animals.clear(w)
	w.skipping = true
	for i in 500:
		Animals.spawn_tick(w, defs)
	w.skipping = false
	return "" if Animals.alive_count(w) == 0 else "nothing should spawn while the years are skipped"


func drops_are_in_the_ledger_and_a_dead_animal_is_removed_within_a_day() -> String:
	for s in 10:
		var w := _world(400 + s, false)
		var wren := w.pc_entity()
		wren.hp_max = 40
		wren.hp = 40
		_give(w, wren, "spear")
		Combat.set_stance(w, defs, wren, "aggressive", "melee")
		if s >= 5:
			wren.pos = _wild_tile(w, wren.pos)   # 0.43: and in the open, where it doesn't give up
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 1))
		if s >= 5:
			wolf.attributes["willpower"] = 20   # 0.43: half the seeds with a wolf that holds its nerve (with a blow every 20 s a blooded one often breaks and gets away)
		Combat.engage(w, defs, wren, wolf)
		_until_over(w, 60)
		if wolf.alive:
			continue  # it ran: try another seed
		if Inventory.count(wren.inventory, "hide") != 1 or Inventory.count(wren.inventory, "raw_meat") != 3:
			return "a wolf should drop a hide and three raw meat into the pack: %s" % [wren.inventory]
		var hunted := _events(w, "hunted")
		if hunted.is_empty() or int(hunted[0].data.drops.get("hide", 0)) != 1:
			return "the hunt should be recorded with its drops: %s" % [hunted]
		if int(w.ledger.get("hide", 0)) != 1 or not Invariants.check(w, defs).is_empty():
			return "the drops should be in the ledger: %s" % Invariants.check(w, defs)
		if not w.entities.has(wolf.id) or wolf.alive:
			return "the dead wolf should still lie there for now"
		var p := _run(w, 25 * Clock.HOUR)
		if not p.is_empty():
			return "the day after: %s" % p
		return "" if not w.entities.has(wolf.id) else "a dead wolf should be gone after a day"
	return "the wolf ran in ten fights out of ten: the spear isn't what it should be"


func wolves_hunt_when_hungry() -> String:
	var w := _world(9, false)
	var wren := w.pc_entity()
	wren.pos = _wild_tile(w, wren.pos)  # out of the settlement and off the fire: in the open, prey
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 8))
	wolf.needs["food"] = 30.0
	Sim.run(w, defs, 3 * 60)
	if _events(w, "engaged").filter(func(e): return e.who[0] == wolf.id).is_empty() or wren.combat.is_empty():
		return "a hungry wolf 8 tiles off should go for Wren within minutes"
	var x := _world(9, false)
	var pc := x.pc_entity()
	pc.pos = _wild_tile(x, pc.pos)
	Combat.set_stance(x, defs, pc, "flee", "melee")
	var fed = Animals.spawn_at(x, defs, "wolf", _tile_at(x, pc.pos, 8))
	fed.needs["food"] = 100.0
	Sim.run(x, defs, Clock.HOUR)
	if not _events(x, "engaged").is_empty():
		return "a fed wolf should leave people be"
	# A wolf that feeds is satisfied: after a kill its hunger is full.
	var y := _world(9, false)
	var prey := y.pc_entity()
	prey.pos = _wild_tile(y, prey.pos)
	var hunter = Animals.spawn_at(y, defs, "wolf", _tile_at(y, prey.pos, 1))
	hunter.needs["food"] = 10.0
	prey.hp = 0
	prey.attributes["strength"] = 1
	Combat.engage(y, defs, hunter, prey)
	Sim.run(y, defs, 60)
	if prey.alive or prey.cause != "wounds":
		return "a wolf on a dying character should finish it: alive %s, cause '%s'" % [prey.alive, prey.cause]
	if y.obituaries.is_empty() or y.obituaries[-1].cause != "wounds":
		return "a death by wounds goes in the obituaries as such"
	return "" if float(hunter.needs.food) >= 99.0 and hunter.combat.is_empty() else "a wolf that has killed should be fed and done (food %.0f)" % hunter.needs.food


func people_fight_or_flee_by_stance() -> String:
	var w := _world(13)
	var wren := w.pc_entity()
	var tamsin = _who(w, "Tamsin")   # unarmed
	var hale = _who(w, "Hale")
	wren.pos = Vector2i(50, 133)  # out of the way
	tamsin.pos = Vector2i(53, 130)
	tamsin.action = null
	hale.pos = Vector2i(44, 130)
	hale.action = null
	_give(w, hale, "club")
	Combat.set_stance(w, defs, hale, "aggressive", "melee")
	var wolf = Animals.spawn_at(w, defs, "wolf", Vector2i(56, 130))
	wolf.needs["food"] = 100.0  # not hunting: just there
	var before := Combat.dist(tamsin.pos, wolf.pos)
	Sim.run(w, defs, 60)
	if not tamsin.combat.get("flight", false):
		return "unarmed Tamsin should run from a wolf 3 tiles off (combat %s)" % [tamsin.combat]
	if int(hale.combat.get("target", -1)) != wolf.id:
		return "Hale, armed and aggressive, should go for the wolf (combat %s)" % [hale.combat]
	Sim.run(w, defs, 5 * 60)
	if tamsin.alive and tamsin.combat.get("flight", false) and Combat.dist(tamsin.pos, Vector2i(56, 130)) <= before:
		return "Tamsin should have put ground between her and where the wolf was"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func rest_brings_hp_and_strength_back() -> String:
	var w := _world(7, false)
	var wren := w.pc_entity()
	wren.hp = 2
	wren.attributes["strength"] = 7
	wren.wounds = 3
	wren.needs["rest"] = 40.0
	var err := Commands.apply(w, defs, {"type": "sleep"})
	if err != "":
		return err
	if wren.hp != wren.hp_max:
		return "a night's sleep should bring HP back to %d (it's %d)" % [wren.hp_max, wren.hp]
	w.time = Clock.DAY * 2 - 60
	Sim.run(w, defs, 120)
	if int(wren.attributes.strength) != 8 or wren.wounds != 2:
		return "a day should bring a point of Strength back: %d (wounds %d)" % [int(wren.attributes.strength), wren.wounds]
	return ""


func the_commands_check_their_arguments() -> String:
	var w := _world(7)
	var wren := w.pc_entity()
	var hale = _who(w, "Hale")
	if Commands.apply(w, defs, {"type": "stance", "intent": "berserk", "method": "melee"}) == "":
		return "an unknown intent should be refused"
	if Commands.apply(w, defs, {"type": "stance", "intent": "aggressive", "method": "ranged"}) != "" or wren.stance.intent != "aggressive":
		return "a known stance should be set"
	if Combat.effective_method(w, defs, wren) != "melee":
		return "ranged without a sling should fall back to melee"
	_give(w, wren, "sling")
	if Combat.effective_method(w, defs, wren) != "ranged":
		return "ranged with a sling should be ranged"
	if Commands.apply(w, defs, {"type": "flee"}) != "" or wren.stance.intent != "flee" or wren.stance.method != "ranged":
		return "flee should set the intent and keep the method"
	if not Commands.apply(w, defs, {"type": "attack", "target": _who(w, "Orrin").id}).contains("too far"):
		return "attacking someone across the map should be refused"
	if not Commands.apply(w, defs, {"type": "attack", "target": 999999}).begins_with("Attack what"):
		return "attacking nothing should be refused"
	if not Commands.apply(w, defs, {"type": "treat", "target": hale.id}).contains("doesn't know medicine"):
		return "Wren knows no medicine"
	hale.pos = _tile_at(w, wren.pos, 1)
	if not Commands.apply(w, defs, {"type": "treat", "who": hale.id, "target": wren.id}).contains("no injuries"):
		return "treating the uninjured should say so"
	return ""


func a_fight_is_identical_after_a_reload() -> String:
	var dir := ProjectSettings.globalize_path("user://check_combat_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(17)
	var wren := w.pc_entity()
	wren.hp_max = 30
	wren.hp = 30
	_give(w, wren, "spear")
	Combat.set_stance(w, defs, wren, "aggressive", "melee")
	Animals.spawn_at(w, defs, "deer", _tile_at(w, wren.pos, 6))  # something wandering, too
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 3))
	wolf.needs["food"] = 20.0
	var other = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 4))
	other.needs["food"] = 20.0
	Sim.run(w, defs, 120)
	if wren.combat.is_empty() and wolf.combat.is_empty():
		return "the wolves should have gone for Wren by now"
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	if w2 == null:
		return "the fight didn't save and load"
	w2.checks = true
	for x in [w, w2]:
		Sim.run(x, defs, 10 * 60)
	if _form(w) != _form(w2):
		s.wipe()
		return "ten minutes of fighting went differently after a reload"
	for x in [w, w2]:
		_run(x, 26 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "the day after the fight went differently after a reload"


func a_v8_world_migrates() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v8_pending.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and not Places.home_id(w, e) in ["homestead", "brackenford", "hermitage", "eastmere"]:
			continue   # (0.56: the grown land's villagers, gained on load, are made now, of their peoples)
		if e.kind == "person" and (e.hp != 6 or e.hp_max != 6 or e.stance.intent != "defensive" or e.stance.method != "melee" or not e.combat.is_empty()):
			return "%s should come through whole, defensive and hand to hand" % e.name
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "a migrated world should pass its invariants: %s" % p
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	return ""


## Balance (2026-11-12, after a winter pack killed a village in the open): a wolf won't hunt
## someone by a lit fire, inside walls, or in company, gives up on one who gets there, and a
## person running from a wolf makes for such a spot.
func walls_fires_and_company_keep_wolves_off() -> String:
	var w := _world(9, false)
	var wren := w.pc_entity()
	wren.pos = _by_fire(w)
	if not Combat.safe_from_animals(w, defs, wren):
		return "beside the lit campfire is a refuge (warmth %.1f at %s)" % [w.warmth_at(wren.pos), wren.pos]
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, wren.pos, 8))
	wolf.needs["food"] = 10.0
	Sim.run(w, defs, Clock.HOUR)
	if not _events(w, "engaged").is_empty():
		return "a starving wolf should leave someone by the fire alone"
	# Caught in the open just outside the homestead, running: the flight heads for safety
	# (the settlement's edge, a fire, walls), and the wolf gives up there.
	var x := _world(9, false)
	var pc := x.pc_entity()
	var home := Places.area(x, "homestead")
	pc.pos = _wild_tile(x, pc.pos, 4)
	if Combat.safe_from_animals(x, defs, pc):
		return "a tile outside the homestead's area is no refuge"
	Combat.set_stance(x, defs, pc, "flee", "melee")
	pc.attributes["strength"] = 40  # tough enough to take the bites: this is about where the flight goes
	var hunter = Animals.spawn_at(x, defs, "wolf", _tile_at(x, pc.pos, 5))
	hunter.needs["food"] = 10.0
	Combat.engage(x, defs, hunter, pc)
	var d0 := _dist_to(home, pc.pos)
	Sim.run(x, defs, 2 * 60)
	if not Combat.safe_from_animals(x, defs, pc) and _dist_to(home, pc.pos) >= d0:
		return "the flight should head for safety (was %d tiles from home, now %d)" % [d0, _dist_to(home, pc.pos)]
	Sim.run(x, defs, 8 * 60)
	if not Combat.safe_from_animals(x, defs, pc):
		return "ten minutes of running should reach the settlement (at %s, %d tiles off)" % [pc.pos, _dist_to(home, pc.pos)]
	if hunter.combat.has("target"):
		return "the wolf should give up on someone who reached safety"
	Sim.run(x, defs, 5 * 60)
	if hunter.alive and Combat.dist(hunter.pos, pc.pos) <= 2:
		return "and run off, not stand in the yard to be struck (wolf at %s, Wren at %s)" % [hunter.pos, pc.pos]
	# 0.35: driven off, it is leaving: it hunts no more, and once out of everyone's sight it's gone.
	if hunter.alive:
		if not hunter.ai.has("leaving"):
			return "a wolf that gave up at a refuge should be leaving"
		hunter.needs["food"] = 5.0
		pc.pos = _wild_tile(x, pc.pos, 4)
		pc.action = null
		Sim.run(x, defs, 30 * 60)
		if hunter.alive and not hunter.combat.is_empty():
			return "a leaving wolf shouldn't come back for more, however hungry"
		Sim.run(x, defs, 3 * Clock.HOUR)
		if x.entities.has(hunter.id):
			return "a leaving wolf out of everyone's sight is gone within hours (at %s, Wren at %s)" % [hunter.pos, pc.pos]
	# Company: two others close by make a third person no prey.
	var y := _world(9, true)
	var p := y.pc_entity()
	p.pos = _wild_tile(y, p.pos)
	var n := 0
	for id in y.entity_ids():
		var o = y.entities[id]
		if o.kind == "person" and o != p and o.alive and n < 2:
			o.pos = _tile_at(y, p.pos, 1 + n)
			o.tier = 1
			n += 1
	if not Combat.safe_from_animals(y, defs, p):
		return "two people within three tiles should count as company"
	return ""


## A walkable tile next to the map's lit campfire.
func _by_fire(w: World) -> Vector2i:
	for s in w.structures:
		if s.type == "campfire" and float(s.get("fuel", 0.0)) > 0.0:
			var at := Vector2i(s.pos[0], s.pos[1])
			for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if w.map.walkable(at + dir) and w.structure_at(at + dir) == null:
					return at + dir
	return Vector2i(-1, -1)


## A walkable tile outside every place's area, `margin` tiles clear of the nearest one,
## as close to `from` as such a tile comes.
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
					if _dist_to(Places.area(w, pl.id), p) < margin:
						clear = false
				if clear:
					return p
	return Vector2i(-1, -1)


## Chebyshev distance from a tile to a rectangle (0 inside).
static func _dist_to(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)
