extends SceneTree
## 0.66, the Arena release's combat rules (sim/systems/combat.gd, cover.gd, movement.gd):
##  1. The data: the knobs at 1.0, the cadence, the beasts' charge, palisade cover, armour's weight.
##  2. The cadence: a blow in hand every strike_seconds, a shot every shot_seconds (several rounds).
##  3. Combat.tune: each knob from world.tuning, else the config, else 1.0, and each changes fights.
##  4. A boar hurt from eight tiles charges two or three tiles a round: one or two shots before it
##     is on the archer.
##  5. A palisade is cover: shots from outside at someone on or behind it miss 0.25 more; no blow
##     in hand across it; a raider takes the shorter way in rounds (0.92.1, no slack): round its
##     end when that is no longer than the climb plus the steps over, over it when it is.
##  6. Archers whose side holds a palisade take places on or behind it.
##  7. Armour's weight (Movement.burden) in walk_capacity and tiles_an_hour, lightened by Strength,
##     the shield only while on the arm, the same for the player and a villager.
##  8. Fights at home while the player sleeps are written down (Fights): wolves shot by the
##     household that never came at anyone; a wolf that broke and was gone from the map.
##  9. A two-handed weapon: the shield gives nothing, weighs nothing, and the Pack's Equipped shows
##     it only while it is in hand (the markup guard is in tests/test_combat066.py).
## 10. Magic and a bow: never both in a round, never two blows inside a shot's time.
## tests/test_combat066.py runs it.
##   godot --headless --path game --script res://tools/check_combat066.gd [-- --only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Cover := preload("res://sim/systems/cover.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const History := preload("res://sim/systems/history.gd")   # 0.82: what the homestead's history keeps
const Duel := preload("res://tools/duel_lib.gd")

const PLAIN := ["steady", "curious"]
const PAD := 200

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for kind in defs.ids("animals"):
		defs.get_def("animals", kind).get("livestock", {}).erase("feral")
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["the_data_says_it", "the_cadence", "tune_scales_each_knob", "a_boar_from_eight_gives_one_or_two_shots",
			"a_palisade_is_cover_for_shots", "no_blow_across_a_palisade", "a_raider_goes_round_the_palisade", "a_long_way_round_is_climbed",
			"archers_take_the_palisade", "armour_weighs_on_the_pace", "wolves_shot_while_the_player_sleeps_are_a_fight",
			"a_wolf_gone_from_the_map_still_writes_the_fight", "two_hands_leave_the_shield_idle", "magic_and_bow_never_both"]:
		if args.size() > 0 and args[0] == "--only" and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _arena(p_seed: int, room := 8) -> Array:
	var w := Duel.world(defs, p_seed)
	return [w, Duel.wild_tile(w, w.pc_entity().pos, 14, room)]


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
	return e


func _tough(e, hp := PAD) -> void:
	e.hp_max = hp
	e.hp = hp
	e.attributes["strength"] = PAD
	e.attributes["willpower"] = 30


func _fed(w: World) -> void:
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive:
			for n in defs.ids("needs"):
				o.needs[n] = 100.0


## Tick by tick (5 s) for `seconds`, everyone's needs kept met; `each` after every tick.
func _run(w: World, seconds: int, each := Callable()) -> void:
	var end: int = w.time + seconds
	while w.time < end:
		Sim.step(w, defs)
		_fed(w)
		if each.is_valid():
			each.call()


func _blows(w: World, who: int, from := 0) -> Array:
	var out := []
	for i in range(from, w.events.size()):
		var ev = w.events[i]
		if ev.kind == "attacked" and int(ev.who[0]) == who and not bool(ev.data.get("cleave", false)):
			out.append(ev)
	return out


func _gaps(list: Array) -> Array:
	var out := []
	for i in range(1, list.size()):
		out.append(int(list[i].t) - int(list[i - 1].t))
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## A palisade (east-west, three tiles) at `at`, its inner side south (+1) unless said.
func _palisade(w: World, at: Vector2i, inner := 1, kind := "palisade") -> Dictionary:
	var s := w.add_structure(defs, kind, at)
	s["inner"] = inner
	w.index_structures(defs)
	return s


# --- 1. the data ----------------------------------------------------------------------------

func the_data_says_it() -> String:
	var c: Dictionary = defs.config.combat
	var t: Dictionary = c.get("tuning", {})
	if float(t.get("attack_speed", 0)) != 1.0 or float(t.get("charge_speed", 0)) != 1.0:
		return "config.combat.tuning has both knobs at 1.0 (%s)" % [t]
	if int(c.strike_seconds) < 3 * int(c.round_seconds) or int(c.get("shot_seconds", 0)) < 3 * int(c.round_seconds):
		return "blows and shots come every three rounds or slower (%s / %s)" % [c.strike_seconds, c.get("shot_seconds")]
	var boar_walk := float(defs.get_def("animals", "boar").walk_seconds)
	var tiles := float(c.round_seconds) / (boar_walk / float(c.beast_charge_mult))
	if tiles < 2.0 or tiles > 3.0:
		return "a boar's charge is 2-3 tiles a round (%.2f)" % tiles
	for kind in ["palisade", "palisade_ns"]:
		if absf(float(defs.get_def("structures", kind).get("cover", 0.0)) - 0.25) > 1e-6:
			return "%s is cover 0.25" % kind
	var full := 0.0
	for it in ["quilted_jerkin", "hide_cloak", "iron_cap", "shield"]:
		full += float(defs.get_def("items", it).get("encumbrance", 0.0))
	if absf(full - 0.06) > 1e-6:
		return "a full kit weighs 6%% of the pace (%.3f)" % full
	return ""


# --- 2. the cadence -------------------------------------------------------------------------

func the_cadence() -> String:
	var a := _arena(901)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var spear = _person(w, "Spear", at, ["spear"], "aggressive", "melee")
	var dummy = _person(w, "Dummy", at + Vector2i(1, 0), [], "defensive", "melee", true)
	var archer = _person(w, "Archer", at + Vector2i(0, 4), ["bow"], "aggressive", "ranged")
	var dummy2 = _person(w, "Dummy2", at + Vector2i(5, 4), [], "defensive", "melee", true)
	for e in [spear, dummy, archer, dummy2]:
		_tough(e)
	dummy.stance = {"intent": "flee", "method": "melee"}
	dummy2.stance = {"intent": "flee", "method": "melee"}
	dummy.attributes["dexterity"] = 0   # held at arm's length: never breaks away
	Combat.engage(w, defs, spear, dummy)
	Combat.engage(w, defs, archer, dummy2)
	_run(w, 600, func():
		dummy.pos = at + Vector2i(1, 0)
		dummy2.pos = at + Vector2i(5, 4))
	var strike := Combat.strike_seconds(defs, w)
	var shot := Combat.strike_seconds(defs, w, true)
	var sg := _gaps(_blows(w, spear.id))
	var ag := _gaps(_blows(w, archer.id))
	print("  a blow in hand every %d s (%d rounds), a shot every %d s: spear gaps %s, archer gaps %s" % [strike, strike / int(defs.config.combat.round_seconds), shot, sg, ag])
	if sg.size() < 5 or ag.size() < 5:
		return "too few blows to read the cadence (%d, %d)" % [sg.size(), ag.size()]
	for g in sg:
		if int(g) != strike:
			return "the spear's blows come every %d s, not %s" % [strike, sg]
	for g in ag:
		if int(g) != shot:
			return "the bow's shots come every %d s, not %s" % [shot, ag]
	return _problems(w)


# --- 3. the knobs ---------------------------------------------------------------------------

func tune_scales_each_knob() -> String:
	var w := Duel.world(defs, 902)
	if Combat.tune(w, defs, "attack_speed") != 1.0 or Combat.tune(w, defs, "charge_speed") != 1.0 or Combat.tune(w, defs, "no_such_knob") != 1.0:
		return "every knob is 1.0 as shipped (and an unknown one)"
	var base_s := Combat.strike_seconds(defs, w)
	var base_shot := Combat.strike_seconds(defs, w, true)
	w.tuning["attack_speed"] = 2.0
	if Combat.strike_seconds(defs, w) != roundi(base_s / 2.0) or Combat.strike_seconds(defs, w, true) != roundi(base_shot / 2.0):
		return "attack_speed 2 halves the time between blows (%d -> %d)" % [base_s, Combat.strike_seconds(defs, w)]
	w.tuning["attack_speed"] = 0.5
	if Combat.strike_seconds(defs, w) != base_s * 2:
		return "attack_speed 0.5 doubles it"
	w.tuning.erase("attack_speed")
	# The config's own knob counts when the world has none.
	defs.config.combat.tuning["attack_speed"] = 2.0
	var from_config := Combat.strike_seconds(defs, w)
	defs.config.combat.tuning["attack_speed"] = 1.0
	if from_config != roundi(base_s / 2.0):
		return "config.combat.tuning.attack_speed counts without a world's"
	# In a fight: twice as many blows in the same time.
	var counts := []
	for speed in [1.0, 2.0]:
		var a := _arena(903)
		var fw: World = a[0]
		fw.tuning["attack_speed"] = speed
		var s = _person(fw, "Spear", a[1], ["spear"], "aggressive", "melee")
		var d = _person(fw, "Dummy", a[1] + Vector2i(1, 0), [], "flee", "melee", true)
		_tough(s)
		_tough(d)
		d.attributes["dexterity"] = 0
		Combat.engage(fw, defs, s, d)
		_run(fw, 480, func(): d.pos = a[1] + Vector2i(1, 0))
		counts.append(_blows(fw, s.id).size())
	if counts[1] < 2 * counts[0] - 1:
		return "attack_speed 2 should near double the blows in eight minutes (%s)" % [counts]
	# charge_speed: a charging beast and a person closing cover more ground.
	var boar = Animals.spawn_at(w, defs, "boar", Vector2i(10, 10))
	boar.combat = {"charging": true}
	var person = Duel.person(w, defs, "Runner", Vector2i(12, 12), [], "aggressive", "melee")
	var b1 := Combat._charge(defs, boar, w)
	var p1 := Combat._charge(defs, person, w)
	w.tuning["charge_speed"] = 1.5
	if absf(Combat._charge(defs, boar, w) - 1.5 * b1) > 1e-6 or absf(Combat._charge(defs, person, w) - 1.5 * p1) > 1e-6:
		return "charge_speed scales a beast's charge and a person's run (%.2f, %.2f)" % [Combat._charge(defs, boar, w), Combat._charge(defs, person, w)]
	w.tuning.erase("charge_speed")
	boar.combat = {}
	if Combat._charge(defs, boar, w) != 1.0:
		return "a beast not charging walks"
	var fast := _charge_tiles(904, 2.0)
	var slow := _charge_tiles(904, 1.0)
	print("  attack_speed 1 / 2: %s blows in 8 min; a boar's charge %.2f tiles a round, %.2f at charge_speed 2" % [counts, slow, fast])
	if fast < slow * 1.5:
		return "charge_speed 2 should near double the ground a charge covers a round (%.2f -> %.2f)" % [slow, fast]
	return ""


## Tiles a round a hurt boar covers charging from ten tiles, at charge_speed `speed`.
func _charge_tiles(p_seed: int, speed: float) -> float:
	var a := _arena(p_seed, 10)
	var w: World = a[0]
	w.tuning["charge_speed"] = speed
	var h = _person(w, "Hunter", a[1], ["bow"], "aggressive", "ranged")
	_tough(h)
	var boar = Animals.spawn_at(w, defs, "boar", a[1] + Vector2i(9, 0))
	Combat.engage(w, defs, h, boar)
	boar.combat["hurt_by"] = h.id
	boar.combat["hurt_at"] = w.time
	h.combat["strike_at"] = w.time + 3600   # the hunter holds: only the charge moves
	var start := Combat.dist(boar.pos, h.pos)
	var rounds := 0
	while Combat.dist(boar.pos, h.pos) > 1 and rounds < 30:
		_run(w, 10)
		rounds += 1
		boar.combat["hurt_at"] = w.time
	return float(start - Combat.dist(boar.pos, h.pos)) / float(maxi(1, rounds))


# --- 4. the boar ----------------------------------------------------------------------------

func a_boar_from_eight_gives_one_or_two_shots() -> String:
	var shots := {}
	var gored := 0
	var n := 24
	for i in n:
		var a := _arena(5100 + i, 10)
		var w: World = a[0]
		var h = _person(w, "Hunter", a[1], ["bow"], "aggressive", "ranged")
		h.skills["ranged"] = 8.0
		h.skills["hunting"] = 8.0
		_tough(h)
		var boar = Animals.spawn_at(w, defs, "boar", a[1] + Vector2i(8, 0))
		Combat.engage(w, defs, h, boar)
		var n0 := w.events.size()
		var hurt_at := -1
		var count := 0
		var done := false
		var end := w.time + 900
		while w.time < end and not done:
			Sim.step(w, defs)
			_fed(w)
			for k in range(n0, w.events.size()):
				var ev = w.events[k]
				if ev.kind != "attacked":
					continue
				if int(ev.who[0]) == h.id and hurt_at < 0 and int(ev.data.get("damage", 0)) > 0:
					hurt_at = int(ev.t)
				if int(ev.who[0]) == h.id and hurt_at >= 0:
					count += 1
				elif int(ev.who[0]) == boar.id:
					done = true
					break
			n0 = w.events.size()
			if not boar.alive:
				done = true
		if hurt_at >= 0 and boar.alive:
			gored += 1
			shots[count] = int(shots.get(count, 0)) + 1
	print("  a practised archer, a boar from 8 tiles, %d hunts: shots from the first hurt to the gore %s (%d reached them)" % [n, shots, gored])
	if gored < n / 2:
		return "a hurt boar should mostly reach the archer (%d of %d)" % [gored, n]
	var one_two := int(shots.get(1, 0)) + int(shots.get(2, 0))
	if float(one_two) < 0.9 * gored:
		return "the archer should get one or two shots before the boar is on them (%s)" % [shots]
	return ""


# --- 5. cover -------------------------------------------------------------------------------

func a_palisade_is_cover_for_shots() -> String:
	var a := _arena(905, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var raider = _person(w, "Raider", at + Vector2i(1, -5), ["bow"], "aggressive", "ranged", true)
	var on_it = _person(w, "OnIt", at + Vector2i(1, 0), [], "defensive", "melee")
	var behind = _person(w, "Behind", at + Vector2i(1, 1), [], "defensive", "melee")
	var far_back = _person(w, "FarBack", at + Vector2i(1, 4), [], "defensive", "melee")
	var before := [Combat.hit_chance(w, defs, raider, on_it), Combat.hit_chance(w, defs, raider, behind), Combat.hit_chance(w, defs, raider, far_back)]
	_palisade(w, at)   # (at .. at + (2, 0)), inner side south
	var after := [Combat.hit_chance(w, defs, raider, on_it), Combat.hit_chance(w, defs, raider, behind), Combat.hit_chance(w, defs, raider, far_back)]
	print("  a shot from outside: on it %.2f -> %.2f, just behind %.2f -> %.2f, four tiles back %.2f -> %.2f" % [before[0], after[0], before[1], after[1], before[2], after[2]])
	if absf((before[0] - after[0]) - 0.25) > 1e-6 or absf((before[1] - after[1]) - 0.25) > 1e-6:
		return "a shot from outside at someone on or just behind a palisade misses 0.25 more (%s -> %s)" % [before, after]
	if absf(before[2] - after[2]) > 1e-6:
		return "four tiles behind it is no cover"
	# From inside, or round its end, no cover; the cap on armour is untouched (it isn't armour).
	var inside = _person(w, "Inside", at + Vector2i(1, 5), ["bow"], "aggressive", "ranged", true)
	if Cover.shot_cover(w, defs, inside.pos, on_it.pos) != 0.0:
		return "a shot from its inner side has no cover to cross"
	if Cover.shot_cover(w, defs, at + Vector2i(-3, 1), behind.pos) != 0.0:
		return "a shot along the line from beyond its end has no cover"
	if Combat.armour_of(defs, on_it, w) != 0:
		return "cover is not armour"
	# Shots from behind the wall out at the raider: no cover for the raider.
	if Cover.shot_cover(w, defs, on_it.pos, raider.pos) != 0.0:
		return "the defenders' shots out have no cover against them"
	return _problems(w)


func no_blow_across_a_palisade() -> String:
	var a := _arena(906, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	_palisade(w, at)
	var mid := at + Vector2i(1, 0)
	if not Cover.melee_blocked(w, defs, mid + Vector2i(0, -1), mid):
		return "from outside, someone on the palisade can't be struck in hand"
	if not Cover.melee_blocked(w, defs, mid + Vector2i(-1, -1), mid + Vector2i(0, 1)) and not Cover.melee_blocked(w, defs, mid + Vector2i(0, -1), mid + Vector2i(0, 1)):
		return "nor someone behind it, across it (a spear's reach)"
	if Cover.melee_blocked(w, defs, mid + Vector2i(0, 1), mid):
		return "from its inner side, someone on it can be struck"
	if Cover.melee_blocked(w, defs, at + Vector2i(-1, 0), at):
		return "round its end (in line with it), its end tile can be struck"
	if Cover.melee_blocked(w, defs, at + Vector2i(-1, -1), at + Vector2i(-2, -1)):
		return "away from it nothing is blocked"
	var closed := Cover.closed_to(w, defs, mid + Vector2i(0, -2))
	if closed.size() != 3 or Cover.closed_to(w, defs, mid + Vector2i(0, 2)).size() != 0:
		return "its outer side can't step onto it, its inner side can (%s)" % [closed]
	# A wall both ways with no inner side.
	var b := _arena(907, 10)
	var w2: World = b[0]
	_palisade(w2, b[1], 0)
	var m2: Vector2i = b[1] + Vector2i(1, 0)
	if not Cover.melee_blocked(w2, defs, m2 + Vector2i(0, 1), m2) or Cover.closed_to(w2, defs, m2 + Vector2i(0, 2)).size() != 3:
		return "a palisade with no inner side is a wall both ways"
	return ""


func a_raider_goes_round_the_palisade() -> String:
	var a := _arena(908, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	_palisade(w, at)
	var mid := at + Vector2i(1, 0)
	var defender = _person(w, "Defender", mid + Vector2i(0, 1), ["spear"], "defensive", "melee")
	# 0.91.1: past the wall's end, so the way round is no longer than the way over. 0.92.1: the
	# rule is an honest count of rounds both ways, and here the walk is the shorter (asserted)
	var raider = _person(w, "Raider", mid + Vector2i(3, -3), ["club"], "aggressive", "melee", true)
	_tough(defender)
	_tough(raider)
	defender.attributes["willpower"] = 30
	Combat.engage(w, defs, raider, defender)
	var on_wall := [false]
	var across := [0]
	var n0 := w.events.size()
	_run(w, 600, func():
		defender.pos = mid + Vector2i(0, 1)   # standing just behind it
		for t in [at, mid, at + Vector2i(2, 0)]:
			if raider.pos == t:
				on_wall[0] = true
		for k in range(n0, w.events.size()):
			var ev = w.events[k]
			if ev.kind == "attacked" and ev.who.size() > 1 and Cover.melee_blocked(w, defs, w.entities[int(ev.who[0])].pos, w.entities[int(ev.who[1])].pos):
				across[0] += 1
		n0 = w.events.size())
	var struck := _blows(w, raider.id)
	print("  the raider: %d blows on the defender, ends at %s (defender %s), climbed it: %s, blows across: %d" % [struck.size(), raider.pos, defender.pos, on_wall[0], across[0]])
	if on_wall[0]:
		return "the raider climbed the palisade from outside"
	if across[0] > 0:
		return "a blow was struck across the palisade (%d)" % across[0]
	if struck.is_empty():
		return "the raider should have gone round and reached the defender"
	if Cover.side(Cover.stretches(w, defs)[0], raider.pos) == -1:
		return "the raider struck from its outer side"
	return _problems(w)


## 0.92.1 (designer: "raiders should estimate the shortest path and do that"): the same palisade,
## the raider square in front of its middle, so the way round its end is several tiles longer
## than over: they climb it. And the sum itself: a tie walks, one round less climbs.
func a_long_way_round_is_climbed() -> String:
	var a := _arena(908, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	_palisade(w, at)
	var mid := at + Vector2i(1, 0)
	var defender = _person(w, "Defender", mid + Vector2i(0, 1), ["spear"], "defensive", "melee")
	var raider = _person(w, "Raider", mid + Vector2i(0, -2), ["club"], "aggressive", "melee", true)
	_tough(defender)
	_tough(raider)
	defender.attributes["willpower"] = 30
	var run: float = Combat._charge(defs, raider, w)
	var per: float = Combat._pace(defs, raider) / run / float(defs.config.combat.round_seconds)
	# the sum: 4 tiles round v 3 tiles over (the wall's one climbed): over = climb + 2 steps
	# 0.94: a climb is weighed at no less than Combat.CLIMB_TILES tiles of walking
	var climb := int(defs.get_def("structures", "palisade").climb_rounds)
	var cost := maxf(float(climb), Combat.CLIMB_TILES * per)
	var tie_round := int(ceil((cost + 2.0 * per) / per))
	if tie_round < 6:
		return "a palisade's climb should weigh at least four tiles round (tie at %d tiles)" % tie_round
	# 0.94: a stretch three wide is walked round from in front of its middle; two more beside it
	# (nine wide) make the way round long, and then the raider climbs
	_palisade(w, at + Vector2i(-3, 0))
	_palisade(w, at + Vector2i(3, 0))
	if Combat.climb_is_shorter(defs, raider, tie_round - 1, 3, climb, run):
		return "a way round shorter in rounds than over is walked (%d tiles round, %.1f rounds a tile)" % [tie_round - 1, per]
	if not Combat.climb_is_shorter(defs, raider, tie_round + 1, 3, climb, run):
		return "a way round longer in rounds than over is climbed (%d tiles round)" % (tie_round + 1)
	if Combat.climb_is_shorter(defs, raider, 3, 3, climb, run):
		return "no longer round than over: walked, never climbed"
	Combat.engage(w, defs, raider, defender)
	var on_wall := [false]
	_run(w, 600, func():
		defender.pos = mid + Vector2i(0, 1)
		if Combat.climbing(raider) or (raider.pos.y == at.y and absi(raider.pos.x - mid.x) <= 4):
			on_wall[0] = true)
	var struck := _blows(w, raider.id)
	print("  the raider: %d blows on the defender, ends at %s, climbed: %s" % [struck.size(), raider.pos, on_wall[0]])
	if not on_wall[0]:
		return "the way round its end is the longer: the raider should climb"
	if struck.is_empty():
		return "over the wall, the raider should reach the defender"
	return _problems(w)


func archers_take_the_palisade() -> String:
	var a := _arena(909, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	_palisade(w, at)
	var mid := at + Vector2i(1, 0)
	var archer = _person(w, "Archer", mid + Vector2i(3, 3), ["bow"], "defensive", "ranged")
	var friend = _person(w, "Friend", mid + Vector2i(-3, 3), ["spear", "shield"], "defensive", "melee")
	var raiders := []
	for i in 2:
		var r = _person(w, "Raider%d" % i, mid + Vector2i(i * 2 - 1, -8), ["club"], "aggressive", "melee", true)
		_tough(r)
		raiders.append(r)
	_tough(archer)
	_tough(friend)
	Combat.engage(w, defs, raiders[0], archer)
	Combat.engage(w, defs, raiders[1], friend)
	var covered_at := -1
	var t0 := w.time
	for i in 20:
		_run(w, 10)
		var near = Combat._nearest(archer, raiders.filter(func(x): return x.alive))
		if near != null and Cover.shot_cover(w, defs, near.pos, archer.pos) > 0.0:
			covered_at = w.time - t0
			break
	print("  the archer from (+3, +3) behind the wall: in cover at +%d s, at %s (wall %s..%s)" % [covered_at, archer.pos, at, at + Vector2i(2, 0)])
	if covered_at < 0:
		return "an archer of the side holding a palisade should take a place on it or behind it (at %s)" % [archer.pos]
	var st: Dictionary = Cover.stretches(w, defs)[0]
	if Cover.outer(st, archer.pos):
		return "the archer went out in front of it"
	return _problems(w)


# --- 7. armour's weight ---------------------------------------------------------------------

func armour_weighs_on_the_pace() -> String:
	var w := Duel.world(defs, 910)
	var pc := w.pc_entity()
	var kit := ["quilted_jerkin", "hide_cloak", "iron_cap", "shield", "spear"]
	var v = Duel.person(w, defs, "Villager", pc.pos + Vector2i(2, 0), kit, "defensive", "melee")
	for s in pc.inventory:
		w.ledger_change(s.item, -int(s.qty))
	pc.inventory = []
	for it in kit:
		Inventory.add(pc.inventory, it, 1)
		w.ledger_change(it, 1)
	pc.stance = {"intent": "defensive", "method": "melee"}
	for e in [pc, v]:
		e.attributes["strength"] = 10
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
	var bp := Movement.burden(defs, pc)
	var bv := Movement.burden(defs, v)
	if absf(bp - 0.06) > 1e-6 or absf(bv - bp) > 1e-9:
		return "a full kit at Strength 10 is 6%% off the pace, the player's as a villager's (%.4f, %.4f)" % [bp, bv]
	var bare = Duel.person(w, defs, "Bare", pc.pos + Vector2i(-2, 0), ["spear"], "defensive", "melee")
	bare.attributes["strength"] = 10
	for n in defs.ids("needs"):
		bare.needs[n] = 100.0
	var cap_bare := Movement.walk_capacity(defs, bare)
	var cap_kit := Movement.walk_capacity(defs, v)
	if absf(cap_kit - cap_bare * 0.94) > 1e-6:
		return "walk_capacity carries it (%.4f against %.4f)" % [cap_kit, cap_bare]
	if Movement.tiles_an_hour(defs, v) >= Movement.tiles_an_hour(defs, bare):
		return "the journeys off the map are slower in armour too (%d, %d tiles an hour)" % [Movement.tiles_an_hour(defs, v), Movement.tiles_an_hour(defs, bare)]
	var step_bare: int = Combat._step_cost(w, defs, bare, bare.pos, bare.pos + Vector2i(1, 0))
	var step_kit: int = Combat._step_cost(w, defs, v, v.pos, v.pos + Vector2i(1, 0))
	if step_kit <= step_bare:
		return "a fight's step is slower in armour (%d against %d s)" % [step_kit, step_bare]
	v.attributes["strength"] = 14
	var strong := Movement.burden(defs, v)
	v.attributes["strength"] = 7
	var weak := Movement.burden(defs, v)
	v.attributes["strength"] = 10
	if not (strong < bv and weak > bv):
		return "Strength carries it better, weakness worse (14: %.4f, 10: %.4f, 7: %.4f)" % [strong, bv, weak]
	# The shield weighs only on the arm: not with a bow out, nor a two-handed axe.
	v.stance = {"intent": "aggressive", "method": "ranged"}
	Inventory.add(v.inventory, "bow", 1)
	w.ledger_change("bow", 1)
	if absf(Movement.burden(defs, v) - 0.04) > 1e-6:
		return "with a bow out the shield is slung and weighs nothing on the arm (%.4f)" % Movement.burden(defs, v)
	print("  a full kit: %.1f%% off the pace at Strength 10 (player and villager alike), %.1f%% at 14, %.1f%% at 7; %d -> %d tiles an hour; a fight's step %d -> %d s" % [
			100 * bv, 100 * strong, 100 * weak, Movement.tiles_an_hour(defs, bare), Movement.tiles_an_hour(defs, w.entities[v.id]), step_bare, step_kit])
	return ""


# --- 8. fights while the player sleeps -------------------------------------------------------

## The homestead with its household; the player asleep in bed; a wolf just past the edge of
## home, shot by a housemate (it never comes at anyone: it doesn't hunt inside the home's area).
func wolves_shot_while_the_player_sleeps_are_a_fight() -> String:
	var w := World.new()
	w.found(defs, 911, "2026-01-01T00:00:00Z", true)
	w.checks = true
	var pc := w.pc_entity()
	pc.action = {"type": "sleep", "since": w.time}
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	var mates := Places.members(w, home).filter(func(o): return o.id != pc.id and o.alive)
	if mates.is_empty():
		return "the homestead has a housemate"
	var mate = mates[0]
	for s in mate.inventory:
		w.ledger_change(s.item, -int(s.qty))
	mate.inventory = []
	Inventory.add(mate.inventory, "bow", 1)
	w.ledger_change("bow", 1)
	mate.skills["ranged"] = 12.0
	mate.stance = {"intent": "aggressive", "method": "ranged"}
	mate.action = null
	var edge := Vector2i(-1, -1)
	for dy in range(0, area.size.y / 2):
		for sgn in [1, -1]:
			var p := Vector2i(area.end.x - 1, area.position.y + area.size.y / 2 + sgn * dy)
			if edge.x < 0 and _open(w, p) and _open(w, p + Vector2i(4, 0)) and _open(w, p + Vector2i(5, 1)):
				edge = p
	if edge.x < 0:
		return "no open ground at the edge of home"
	mate.pos = edge
	var wolves := []
	for i in 2:
		var spot := edge + Vector2i(4 + i, i)
		var wolf = Animals.spawn_at(w, defs, "wolf", spot)
		wolf.hostile = true
		wolf.hp = 1
		wolf.attributes["strength"] = 1
		wolves.append(wolf)
	Combat.engage(w, defs, mate, wolves[0])
	wolves[1].pos = wolves[1].pos   # (it waits its turn where it stands)
	var second_at := -1
	var end := w.time + 2400
	while w.time < end:
		Sim.step(w, defs)
		_fed(w)
		if wolves[0].alive == false and wolves[1].alive and mate.combat.is_empty() and second_at >= 0 and w.time >= second_at:
			Combat.engage(w, defs, mate, wolves[1])   # (later in the night: a fight of its own)
		elif wolves[0].alive == false and second_at < 0:
			second_at = w.time + 400
		if not wolves[0].alive and not wolves[1].alive and mate.combat.is_empty():
			break
	if wolves.any(func(x): return x.alive):
		return "the housemate should have shot both wolves (%s)" % [wolves.map(func(x): return x.alive)]
	if pc.action == null or String(pc.action.get("type", "")) != "sleep":
		return "the player slept through it"
	var fights := w.events.filter(func(ev): return ev.kind == "fight")
	var with_wolves := fights.filter(func(ev): return wolves.all(func(x): return x.id in ev.who) or wolves.any(func(x): return x.id in ev.who))
	var in_history := w.homestead_history.filter(func(ev): return ev.kind == "fight")
	print("  %d wolves shot by %s while the player slept: %d fights written (%d in the history)" % [wolves.size(), mate.name, with_wolves.size(), in_history.size()])
	if OS.get_cmdline_user_args().has("--log"):
		for ev in w.events:
			if ev.kind in ["engaged", "attacked", "killed", "fight", "fight_over", "fled"] and (wolves.any(func(x): return x.id in ev.who)):
				print("    %d %s %s" % [int(ev.t) - (end - 2400), ev.kind, ev.who])
	for wolf in wolves:
		if not with_wolves.any(func(ev): return wolf.id in ev.who):
			return "the wolf %d isn't in a fight written down (Fights): %s" % [wolf.id, fights.map(func(ev): return ev.who)]
	# 0.82 (the designer: the History shows "only the main points ... big fights with bands", not
	# "killed a rabbit"; sim/systems/history.gd): a wolf shot at the edge of home is the
	# household's fight but not a big one, so the homestead's history leaves it out. The Fights list
	# (view/history_screens.gd fights()) reads the event log as well as the history, and a `fight`
	# event is kept there for good (World.KEEP_KINDS): the night's fights are still on it.
	if in_history.any(func(ev): return wolves.any(func(x): return x.id in ev.who)):
		return "a fight with a lone wolf isn't a big fight: the history keeps it out (0.82)"
	if with_wolves.any(func(ev): return History.keeps(w, ev)):
		return "History.keeps says no to a fight with one wolf (0.82)"
	var problems := _problems(w)
	if problems != "":
		return problems
	w.time += (World.KEEP_DAYS + 1) * 86400
	w.purge_events()
	var listed := w.events.filter(func(ev): return ev.kind == "fight" and wolves.any(func(x): return x.id in ev.who))
	if listed.size() != with_wolves.size():
		return "the household's fights stay in the event log the Fights list reads, past KEEP_DAYS (%d of %d)" % [listed.size(), with_wolves.size()]
	return ""


func _open(w: World, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null


## A wolf that broke and ran is "still at it" when its foe's fight ends; gone from the map before
## it stops running, it still writes the fight down.
func a_wolf_gone_from_the_map_still_writes_the_fight() -> String:
	var a := _arena(912, 10)
	var w: World = a[0]
	var v = _person(w, "Villager", a[1], ["bow"], "aggressive", "ranged")
	v.skills["ranged"] = 12.0
	_tough(v, 12)
	var wolf = Animals.spawn_at(w, defs, "wolf", a[1] + Vector2i(4, 0))
	wolf.hostile = true
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, v)
	var end := w.time + 1200
	while w.time < end:
		Sim.step(w, defs)
		_fed(w)
		if wolf.alive and wolf.combat.get("flight", false):
			break
		if not wolf.alive:
			break
	if not wolf.alive:
		return ""   # (shot dead before it broke: _end writes it, as ever; nothing to test on this seed)
	if not wolf.combat.get("flight", false):
		wolf.combat["flight"] = true
		wolf.combat["fought"] = true
	Combat.leave_combat(w, v)
	Animals.remove(w, wolf)
	var fights := w.events.filter(func(ev): return ev.kind == "fight" and wolf.id in ev.who)
	if fights.is_empty():
		return "a fight whose last fighter left the map is written down all the same"
	return ""


# --- 9. two hands ---------------------------------------------------------------------------

func two_hands_leave_the_shield_idle() -> String:
	var w := Duel.world(defs, 913)
	var e = Duel.person(w, defs, "Axe", w.pc_entity().pos + Vector2i(2, 0), ["axe", "shield"], "aggressive", "melee")
	e.attributes["strength"] = 10
	if not Arms.shield_held(defs, e, "melee").is_empty():
		return "a two-handed axe leaves no hand for the shield"
	if Combat.armour_of(defs, e, w) != 0:
		return "the shield gives no armour beside a two-handed axe (%d)" % Combat.armour_of(defs, e, w)
	if Movement.burden(defs, e) != 0.0:
		return "nor weighs on the arm"
	var hit := Combat.hit_chance(w, defs, Duel.person(w, defs, "Bow", e.pos + Vector2i(4, 0), ["bow"], "aggressive", "ranged"), e)
	var one = Duel.person(w, defs, "Spear", e.pos + Vector2i(0, 2), ["spear", "shield"], "defensive", "melee")
	if Arms.shield_held(defs, one, "melee").is_empty() or Combat.armour_of(defs, one, w) != 1:
		return "beside a one-handed spear the shield is held (armour 1)"
	if hit <= 0.0:
		return "nothing else odd about them"
	return ""


# --- 10. magic and a bow --------------------------------------------------------------------

func magic_and_bow_never_both() -> String:
	var round_s := int(defs.config.combat.round_seconds)
	for who in ["villager", "player"]:
		var a := _arena(914, 10)
		var w: World = a[0]
		var at: Vector2i = a[1]
		var e = w.pc_entity() if who == "player" else _person(w, "Yara", at, [], "aggressive", "magic")
		for s in e.inventory:
			w.ledger_change(s.item, -int(s.qty))
		e.inventory = []
		for it in ["longbow", "axe"]:
			Inventory.add(e.inventory, it, 1)
			w.ledger_change(it, 1)
		Magic.learn(w, defs, e, "firebolt")
		e.pos = at
		e.action = null
		e.combat = {}
		e.stance = {"intent": "aggressive", "method": "magic"}
		_tough(e)
		var band := []
		for i in 3:
			var b = _person(w, "Band%d" % i, at + Vector2i(6 + i, i - 1), ["club"], "aggressive", "melee", true)
			_tough(b, 30)
			band.append(b)
		Combat.engage(w, defs, e, band[0])
		var n0 := w.events.size()
		# Warm half the fight (bolts), then let warmth run down (the bow, then the axe).
		var end := w.time + 1500
		while w.time < end:
			Sim.step(w, defs)
			for id in w.entity_ids():
				var o = w.entities[id]
				if o.kind == "person" and o.alive:
					for n in defs.ids("needs"):
						if not (o == e and n == "warmth" and w.time > end - 900):
							o.needs[n] = maxf(o.needs[n], 60.0) if (o == e and n == "warmth") else 100.0
			if who == "player" and e.combat.is_empty() and band.any(func(x): return x.alive):
				var t = band.filter(func(x): return x.alive)[0]
				Combat.engage(w, defs, e, t)
		var blows := _blows(w, e.id, n0).filter(func(ev): return not ev.data.get("riposte", false))   # (0.95: a riposte is a free blow, outside the cadence)
		var per_round := {}
		var methods := {}
		for ev in blows:
			var r := int(ev.t) / round_s
			if not per_round.has(r):
				per_round[r] = []
			per_round[r].append(String(ev.data.get("method", "")))
			methods[String(ev.data.get("method", ""))] = int(methods.get(String(ev.data.get("method", "")), 0)) + 1
		for r in per_round:
			if per_round[r].size() > 1:
				return "%s struck %d times in one round (%s)" % [who, per_round[r].size(), per_round[r]]
		var least := Combat.strike_seconds(defs, w)
		for g in _gaps(blows):
			if int(g) < least:
				return "%s struck twice inside %d s (%d)" % [who, least, g]
		var bolts := 0
		for k in range(n0, w.events.size()):
			var ev = w.events[k]
			if ev.kind == "cast" and int(ev.who[0]) == e.id and String(ev.data.get("kind", "")) == "combat":
				bolts += 1
				if not blows.any(func(b): return int(b.t) == int(ev.t) and String(b.data.get("method", "")) == "magic"):
					return "%s paid for a bolt with no blow thrown at that moment" % who
		print("  %s, Aggressive · Magic with a longbow and an axe: %d blows (%s), %d bolts paid, never two a round" % [who, blows.size(), methods, bolts])
		if blows.size() < 4 or not methods.has("magic"):
			return "%s should fight, bolts first (%s)" % [who, methods]
	return ""
