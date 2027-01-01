extends SceneTree
## 0.43, fighting and tools (the player's playtest of 0.42):
##  1. Ranged weapons don't work in melee: with a foe at arm's length a slinger or archer
##     fights hand to hand with what else they carry, and shoots again once clear; the switch
##     is said once a switch (`took_up`). A slinger closing with a spearman is no sure thing.
##  2. Defensive (and Protect, Subdue) at low HP gives ground still striking (`retreat:
##     step_back`), no turned back, no free blows; against a wolf it is no longer a death
##     sentence. Flee and a panic still run. Blows fall every strike_seconds (half as often).
##  3. Methods fall back magic -> ranged -> melee when the chosen one can't be used this round;
##     never idle for want of a bolt.
##  4. Knives and axes as tools: the knife dresses game (`dressing`) and helps snaring and
##     thatch (`aided_by`); the Do rows point from cutting by hand to Fell timber; the notes
##     say what each piece of gear is for.
##  5. Villagers fight with the axe or knife when it suits their grip, a hunter takes the
##     store's knife, spare spears go back to the store and nobody makes more.
## tests/test_fight043.py runs it.
##   godot --headless --path game --script res://tools/check_fight043.gd [-- --seeds 20]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")
const EventText := preload("res://view/event_text.gd")
const ToolWords := preload("res://view/tool_words.gd")

## The player's day-112 export (0.41.0): Bree carried five spears. Used when present.
const EXPORT_112 := "user://playtest/ex112/foreverhome-2026-11-17-day112.json"

var defs: Defs
var seeds := 20


func _initialize() -> void:
	seeds = int(Args.parse().get("seeds", "20"))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_data_says_it", "ranged_gives_way_at_arms_length", "the_switch_is_said_once_a_switch",
			"a_slinger_closed_on_is_no_sure_thing", "blows_fall_half_as_often_steps_do_not", "defensive_gives_ground_still_striking",
			"defensive_against_a_wolf_is_no_death_sentence", "flee_still_runs",
			"magic_falls_back_to_ranged_then_melee", "never_idle_for_want_of_a_bolt",
			"a_knife_dresses_game", "a_knife_helps_at_the_reeds_and_the_snares", "the_axe_points_to_felling",
			"the_notes_say_what_each_is_for", "villagers_fight_with_axes_and_knives", "a_hunter_takes_the_stores_knife",
			"spare_spears_go_back_and_none_are_made"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7, people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, items: Array) -> void:
	for item in items:
		Inventory.add(e.inventory, String(item), 1)
		w.ledger_change(String(item), 1)


func _clear(w: World, e) -> void:
	for s in e.inventory.duplicate():
		w.ledger_change(String(s.item), -int(s.qty))
	e.inventory.clear()


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _events(w: World, kind: String, who := -1) -> Array:
	return w.events.filter(func(e): return e.kind == kind and (who < 0 or int(e.who[0]) == who))


## A villager in the wild with a kit and a stance, and a wolf `gap` tiles east, fighting.
func _wolf_on(p_seed: int, kit: Array, intent: String, method: String, gap: int) -> Array:
	var w := Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, kit, intent, method)
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(gap, 0))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, v)
	return [w, v, wolf]


## One round of `e` now (their round due), as Sim would call it.
func _round(w: World, e) -> void:
	e.combat["next"] = w.time
	Combat.tick(w, defs, e)


# --- 1. ranged weapons in melee -------------------------------------------------------

func the_data_says_it() -> String:
	var ranged: Dictionary = defs.get_def("methods", "ranged")
	if bool(ranged.get("in_melee", true)):
		return "ranged doesn't work in melee (in_melee false)"
	if String(defs.get_def("methods", "magic").fallback) != "ranged" or String(ranged.fallback) != "melee":
		return "magic falls back to ranged, ranged to melee"
	if String(defs.get_def("intents", "defensive").get("retreat", "run")) != "step_back":
		return "Defensive gives ground (retreat step_back)"
	if String(defs.get_def("intents", "flee").get("retreat", "run")) != "run" or String(defs.get_def("intents", "aggressive").get("retreat", "run")) != "run":
		return "Flee still runs (Aggressive never retreats)"
	for id in ["protect", "subdue"]:
		if String(defs.get_def("intents", id).get("retreat", "run")) != "step_back":
			return "%s gives ground too (running at its threshold was as deadly as Defensive's)" % id
	return ""


func ranged_gives_way_at_arms_length() -> String:
	var s: Array = _wolf_on(5, ["sling", "club"], "defensive", "ranged", 4)
	var w: World = s[0]
	var v = s[1]
	var wolf = s[2]
	if Combat.blow_method(w, defs, v) != ["ranged", ""]:
		return "four tiles off, the sling: %s" % [Combat.blow_method(w, defs, v)]
	wolf.pos = v.pos + Vector2i(1, 0)
	var bm := Combat.blow_method(w, defs, v)
	if bm != ["melee", "pressed"]:
		return "a wolf at arm's length: the club, pressed (got %s)" % [bm]
	if Combat.reach(defs, v, String(bm[0])) != 1 or String(Combat.weapon_of(defs, v, "melee").damage) != "d6":
		return "hand to hand with the club's d6"
	var before := w.events.size()
	_round(w, v)
	var blows := w.events.slice(before).filter(func(e): return e.kind == "attacked" and int(e.who[0]) == v.id)
	if blows.is_empty() or String(blows[0].data.method) != "melee":
		return "the round's blow is hand to hand: %s" % [blows]
	# Without a melee weapon: bare fists, never the sling.
	var s2: Array = _wolf_on(6, ["sling"], "aggressive", "ranged", 1)
	if Combat.blow_method(s2[0], defs, s2[1]) != ["melee", "pressed"] or Combat.weapon_of(defs, s2[1], "melee") != Combat.UNARMED:
		return "a sling alone at arm's length: bare fists"
	# The player alike.
	var pc = w.pc_entity()
	_give(w, pc, ["bow", "knife"])
	pc.stance = {"intent": "defensive", "method": "ranged"}
	pc.pos = Duel.wild_tile(w, pc.pos)
	wolf.pos = pc.pos + Vector2i(0, 1)
	wolf.hp = 6
	wolf.combat = {"target": pc.id, "next": w.time, "move": 0}   # (the club's blow may have broken its nerve)
	if Combat.blow_method(w, defs, pc) != ["melee", "pressed"]:
		return "the player too: %s" % [Combat.blow_method(w, defs, pc)]
	# A foe running away at arm's length doesn't press.
	wolf.combat["flight"] = true
	if Combat.blow_method(w, defs, pc)[0] != "ranged":
		return "a fleeing foe beside them doesn't stop a shot"
	return _problems(w)


func the_switch_is_said_once_a_switch() -> String:
	var said := 0
	var pressed := 0
	var cleared := 0
	for sd in seeds:
		var s: Array = _wolf_on(100 + sd, ["sling", "club"], "defensive", "ranged", 2)
		var w: World = s[0]
		var v = s[1]
		Duel.until_over(w, defs, 90)
		var took := _events(w, "took_up", v.id)
		var last := "ranged"
		for ev in took:
			if String(ev.data.method) == last:
				return "said again without a change: %s" % [took.map(func(e): return e.data)]
			last = String(ev.data.method)
			if String(ev.data.why) == "pressed":
				pressed += 1
				var text := EventText.sentence(ev, w, defs)
				# 1.2 (tools_wear): a club breaks one blow landed in a hundred, so one broken earlier in
				# the fight leaves bare hands, and the words say so
				var broke := _events(w, "tool_broke", v.id).any(func(b): return String(b.data.get("item", "")) == "club" and int(b.t) <= int(ev.t))
				var drawn := "fights with bare hands" if broke and String(ev.data.get("item", "")) == "" else "draws the club"
				if not text.contains(drawn) or not text.contains("arm's length"):
					return "the words: %s" % text
			if String(ev.data.why) == "clear":
				cleared += 1
		said += took.size()
		if not Invariants.check(w, defs).is_empty():
			return "invariants: %s" % [Invariants.check(w, defs)]
	print("  %d fights with a sling and a club: %d switches said (%d to the club at arm's length, %d back to the sling)" % [seeds, said, pressed, cleared])
	if pressed < seeds / 2:
		return "the wolf closes in most fights: the club is drawn (%d of %d)" % [pressed, seeds]
	return ""


## Before 0.43 a sling decided it (9-10 of 10 spearmen dead): shot after shot while they
## walked in, and shot after shot at arm's length.
func a_slinger_closed_on_is_no_sure_thing() -> String:
	var t := {"spear_dead": 0, "sling_dead": 0}
	for sd in seeds:
		var r := Duel.pair_duel(defs, 2000 + sd, ["spear"], ["aggressive", "melee"], ["sling"], ["defensive", "ranged"])
		if not r.problems.is_empty():
			return "invariants: %s" % [r.problems]
		t.spear_dead += 0 if r.a_alive else 1
		t.sling_dead += 0 if r.b_alive else 1
	print("  a spearman closing on a slinger from 3 tiles, %d fights: the spearman died %d, the slinger %d" % [seeds, t.spear_dead, t.sling_dead])
	if t.spear_dead >= seeds * 0.8:
		return "the slinger still wins near certainly: %d of %d" % [t.spear_dead, seeds]
	if t.sling_dead < seeds * 0.2:
		return "the spearman who closes should win some: %d of %d" % [t.sling_dead, seeds]
	return ""


## Playtest: "that bandit fight was over in like 2 real time seconds... cut everyone's attack
## speed in half but left movement speed the same". A blow at most every strike_seconds (20),
## for people and beasts alike; a charge still closes a tile in two rounds.
func blows_fall_half_as_often_steps_do_not() -> String:
	var strike := Combat.strike_seconds(defs)
	var round_s := int(defs.config.combat.round_seconds)
	if strike < 2 * round_s:   # (0.66: every four rounds; 0.43 had two)
		return "a blow every two rounds or more: strike %d, round %d" % [strike, round_s]
	var s: Array = _wolf_on(31, ["club"], "aggressive", "melee", 1)
	var w: World = s[0]
	var v = s[1]
	var wolf = s[2]
	for x in [v, wolf]:
		x.hp_max = 200
		x.hp = 200
		x.attributes["willpower"] = 30
	var t0: int = w.time
	Sim.run(w, defs, 120)
	var mine := _events(w, "attacked", v.id).size()
	var its := _events(w, "attacked", wolf.id).size()
	print("  two minutes toe to toe: the villager struck %d times, the wolf %d (a round is %d s, a blow %d s)" % [mine, its, round_s, strike])
	if mine > 120 / strike + 1 or its > 120 / strike + 1 or mine < 120 / strike - 1 or its < 120 / strike - 1:
		return "a blow every %d s each: %d and %d in 120 s" % [strike, mine, its]
	# Movement is the round's: a charging villager closes on a held foe at the same pace as before.
	var s2: Array = _wolf_on(32, [], "aggressive", "melee", 4)
	var w2: World = s2[0]
	var p = s2[1]
	var foe = s2[2]
	foe.combat = {}
	foe.hostile = true
	foe.pos = p.pos + Vector2i(4, 0)
	var start: Vector2i = p.pos
	Combat.engage(w2, defs, p, foe)
	foe.combat["flight"] = false
	var steps := 0
	for i in 4:
		p.combat["next"] = w2.time
		Combat.tick(w2, defs, p)
		w2.time += round_s
	steps = Combat.dist(p.pos, start)
	if steps < 1:
		return "a charge still covers ground every round or two: %d tiles in 4 rounds" % steps
	return _problems(w)


# --- 2. Defensive gives ground ---------------------------------------------------------

func defensive_gives_ground_still_striking() -> String:
	var s: Array = _wolf_on(9, ["club"], "defensive", "melee", 1)
	var w: World = s[0]
	var v = s[1]
	var wolf = s[2]
	v.hp = 1   # under three in ten
	wolf.hp_max = 60
	wolf.hp = 60   # it lives through the club and keeps its nerve, the better to watch
	wolf.attributes["willpower"] = 30
	var blows := 0
	var stepped := false
	for i in 30:
		if not v.alive or not wolf.alive or v.combat.is_empty():
			break
		wolf.pos = v.pos + Vector2i(1, 0)   # it keeps at their side
		var was: Vector2i = v.pos
		var before := w.events.size()
		_round(w, v)
		var mine := w.events.slice(before).filter(func(e): return int(e.who[0]) == v.id)
		if mine.any(func(e): return e.kind == "fled"):
			return "it turned and ran"
		blows += mine.filter(func(e): return e.kind == "attacked").size()
		if v.pos != was:
			stepped = true
			if Combat.dist(v.pos, wolf.pos) < 2:
				return "the step is away from the wolf"
			break
	if blows == 0:
		return "it strikes while giving ground"
	if not stepped:
		return "it gives ground as its pace allows (30 rounds, no step)"
	if _events(w, "gave_ground", v.id).size() != 1:
		return "said once: %d" % _events(w, "gave_ground", v.id).size()
	return _problems(w)


func defensive_against_a_wolf_is_no_death_sentence() -> String:
	var out := []
	for kit in [["club"], ["spear"], ["sling"]]:
		var died := 0
		var fled := 0
		for sd in seeds:
			var r := Duel.wolf_duel(defs, 1000 + sd, kit, "defensive", "ranged" if kit[0] == "sling" else "melee")
			if not r.problems.is_empty():
				return "invariants: %s" % [r.problems]
			died += 0 if r.alive else 1
		out.append([kit[0], died])
	print("  a wolf against Defensive, %d fights each: %s" % [seeds, ", ".join(out.map(func(x): return "%s died %d" % x))])
	for x in out:
		if int(x[1]) > seeds * 0.6:
			return "%s, Defensive, still dies most fights: %d of %d" % [x[0], x[1], seeds]
	return ""


func flee_still_runs() -> String:
	var s: Array = _wolf_on(11, ["club"], "flee", "melee", 3)
	var w: World = s[0]
	var v = s[1]
	var start: Vector2i = v.pos
	for i in 12:
		_round(w, v)
	if v.pos == start:
		return "Flee runs"
	if not _events(w, "attacked", v.id).is_empty():
		return "running, no blows struck"
	# A panic is still a run, whatever the stance (0.45: until it steadies, a minute at the soonest).
	var s2: Array = _wolf_on(12, ["spear", "shield"], "defensive", "melee", 1)
	var p = s2[1]
	p.hp = 1
	p.combat["panic"] = true
	for i in 5:
		_round(s2[0], p)
	if _events(s2[0], "gave_ground", p.id).size() > 0 or not _events(s2[0], "attacked", p.id).is_empty():
		return "a panic runs: no giving ground, no blows"
	return ""


# --- 3. methods fall back -------------------------------------------------------------

func magic_falls_back_to_ranged_then_melee() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "firebolt")
	pc.stance = {"intent": "aggressive", "method": "magic"}
	_give(w, pc, ["sling", "club"])
	pc.needs["warmth"] = 90.0
	if Combat.blow_method(w, defs, pc) != ["magic", ""]:
		return "warm: a bolt"
	pc.needs["warmth"] = 15.0
	if Combat.blow_method(w, defs, pc) != ["ranged", "spent"]:
		return "too spent: the sling (got %s)" % [Combat.blow_method(w, defs, pc)]
	Inventory.take(pc.inventory, "sling", 1)
	w.ledger_change("sling", -1)
	if Combat.blow_method(w, defs, pc) != ["melee", "spent"]:
		return "spent, no sling: the club (got %s)" % [Combat.blow_method(w, defs, pc)]
	var hale = _who(w, "Hale")
	_clear(w, hale)
	Magic.learn(w, defs, hale, "firebolt")
	hale.stance = {"intent": "defensive", "method": "magic"}
	_give(w, hale, ["sling"])
	hale.needs["warmth"] = 50.0   # a neighbour stops at the weak stage
	if Combat.effective_method(w, defs, hale) != "ranged":
		return "a villager too spent takes up the sling too: %s" % Combat.effective_method(w, defs, hale)
	# The words.
	var ev := {"t": 0, "kind": "took_up", "who": [pc.id], "data": {"method": "ranged", "from": "magic", "why": "spent", "item": "sling", "spell": "", "foe": -1}}
	var text := EventText.sentence(ev, w, defs)
	if text != "Too spent for a bolt: %s takes up the sling." % pc.name:
		return "the words: %s" % text
	return _problems(w)


## Playtest: "I mostly incinerated a wolf but... I wasn't casting bolt (not enough warmth) but I
## wasn't doing anything else either."
func never_idle_for_want_of_a_bolt() -> String:
	var s: Array = _wolf_on(13, ["sling"], "defensive", "magic", 4)
	var w: World = s[0]
	var v = s[1]
	var wolf = s[2]
	Magic.learn(w, defs, v, "firebolt")
	v.needs["warmth"] = 30.0
	wolf.combat.erase("target")   # it hangs back, four tiles off
	v.combat["target"] = wolf.id
	var before := w.events.size()
	_round(w, v)
	var blows := w.events.slice(before).filter(func(e): return e.kind == "attacked" and int(e.who[0]) == v.id)
	if blows.is_empty() or String(blows[0].data.method) != "ranged":
		return "spent, a wolf four tiles off: the sling, not standing idle (%s)" % [w.events.slice(before).map(func(e): return e.kind)]
	var took := _events(w, "took_up", v.id)
	if took.size() != 1 or String(took[0].data.why) != "spent":
		return "said once, why spent: %s" % [took.map(func(e): return e.data)]
	return _problems(w)


# --- 4. knives and axes ---------------------------------------------------------------

func a_knife_dresses_game() -> String:
	var got := {"with": 0, "without": 0}
	var w := Duel.world(defs, 300)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Hunter", at, ["spear"], "aggressive", "melee")
	for sd in seeds * 4:
		for knife in [true, false]:
			for item in ["raw_meat", "hide", "knife"]:
				var n := Inventory.count(v.inventory, item)
				if n > 0:
					Inventory.take(v.inventory, item, n)
					w.ledger_change(item, -n)
			if knife:
				_give(w, v, ["knife"])
			var deer = Animals.spawn_at(w, defs, "deer", at + Vector2i(1, 0))
			Combat.drops(w, defs, deer, v)
			deer.alive = false
			deer.died = w.time
			deer.cause = "wounds"
			got["with" if knife else "without"] += Inventory.count(v.inventory, "raw_meat") + Inventory.count(v.inventory, "hide")
	if not Invariants.check(w, defs).is_empty():
		return "invariants: %s" % [Invariants.check(w, defs)]
	print("  a deer dressed, %d times: %d meat and hide with a knife, %d without" % [seeds * 4, got.with, got.without])
	if got.with < got.without * 1.35 or got.with > got.without * 1.65:
		return "a knife brings about half as much again: %d vs %d" % [got.with, got.without]
	return ""


func a_knife_helps_at_the_reeds_and_the_snares() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_clear(w, hale)
	var bare := Work.labour_seconds(defs, hale, "cut_thatch", w)
	_give(w, hale, ["knife"])
	var cut := Work.labour_seconds(defs, hale, "cut_thatch", w)
	if absf(float(cut) / float(bare) - 0.67) > 0.02:
		return "thatch in two-thirds the time with a knife: %d vs %d s" % [cut, bare]
	var d: Dictionary = defs.get_def("processes", "hunt_small_game")
	hale.skills["hunting"] = 30.0   # 0.60: a practised snarer (a beginner's round is under one meat, and yields one either way)
	var sum := [0, 0]
	for i in 200:
		sum[0] += Work.yield_of(w, defs, hale, d, 2.0)
	Inventory.take(hale.inventory, "knife", 1)
	w.ledger_change("knife", -1)
	for i in 200:
		sum[1] += Work.yield_of(w, defs, hale, d, 2.0)
	if float(sum[0]) < float(sum[1]) * 1.35:
		return "snared game dressed with a knife: half as much meat again (%d vs %d)" % sum
	_give(w, hale, ["sling"])   # 0.96: hunting needs a sling or a bow in hand (0.91: a snare); with it, the knife is what would help
	if not ToolWords.words(defs, hale, "hunt_small_game", "").contains("With a knife"):
		return "the Do row says a knife would help: %s" % ToolWords.words(defs, hale, "hunt_small_game", "")
	return _problems(w)


func the_axe_points_to_felling() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_clear(w, pc)
	for pid in ["cut_poles", "chop_firewood"]:
		var t := ToolWords.words(defs, pc, pid, "")
		if not t.contains("With a steel axe, an iron axe, a stone axe, or a handaxe, Fell timber brings"):   # (1.2: steel, the best first)
			return "%s without an axe says what one would do: %s" % [pid, t]
	var fell := ToolWords.words(defs, pc, "fell_timber", "Needs an axe.")
	if not fell.contains("With a steel axe, an iron axe, a stone axe, or a handaxe") or not fell.contains("poles") or not fell.contains("firewood"):
		return "Fell timber without an axe: %s" % fell
	_give(w, pc, ["axe"])
	for pid in ["cut_poles", "chop_firewood"]:
		var t := ToolWords.words(defs, pc, pid, "")
		if not t.contains("With your iron axe, Fell timber brings poles and firewood at once"):
			return "%s with an axe points to felling: %s" % [pid, t]
	if ToolWords.words(defs, pc, "fell_timber", "") != "":
		return "Fell timber with the axe in hand says nothing more"
	return ""


func the_notes_say_what_each_is_for() -> String:
	for id in ["axe", "knife", "spear", "iron_spear", "club", "sling", "bow", "shield", "iron_cap"]:
		var d: Dictionary = defs.get_def("items", id)
		var n := String(d.get("notes", ""))
		if n == "" or n.contains("0.4") or n.length() > 420:
			return "%s: short notes with no version tags: %s" % [id, n]
		if d.has("weapon"):
			if not n.contains(String(d.weapon.damage)):
				return "%s's notes give its blow (%s)" % [id, d.weapon.damage]
			if not n.contains("two-handed" if int(d.weapon.get("hands", 1)) == 2 else "one-handed"):   # (1.5, say_hands)
				return "%s's notes say how many hands" % id
			if id in ["axe", "knife", "sling", "bow"] and not n.contains("At work"):
				return "%s's notes say what it is for at work" % id
		elif not n.contains("armour") and not n.contains("blow"):
			return "%s's notes say what it turns" % id
	if not String(defs.get_def("items", "axe").notes).contains("fells timber") or not String(defs.get_def("items", "knife").notes).contains("dresses game"):
		return "the axe's notes say it fells timber, the knife's that it dresses game"
	return ""


# --- 5. villagers with axes and knives ------------------------------------------------

func villagers_fight_with_axes_and_knives() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_clear(w, hale)
	_give(w, hale, ["knife"])
	hale.stance = {"intent": "defensive", "method": "melee"}
	if String(Arms.hand(defs, hale, "melee").item) != "knife" or String(Combat.weapon_of(defs, hale, "melee").damage) != "d6":
		return "a knife alone is drawn: %s" % [Arms.hand(defs, hale, "melee")]
	_give(w, hale, ["axe"])
	hale.stance = {"intent": "aggressive", "method": "melee"}
	if String(Arms.hand(defs, hale, "melee").item) != "axe":
		return "Aggressive takes up the axe: %s" % [Arms.hand(defs, hale, "melee")]
	hale.stance = {"intent": "defensive", "method": "melee"}
	if String(Arms.hand(defs, hale, "melee").item) != "axe":
		return "Defensive with an axe and a knife: the axe's d10 (%s)" % [Arms.hand(defs, hale, "melee")]
	_clear(w, hale)
	_give(w, hale, ["knife", "spear"])
	if String(Arms.hand(defs, hale, "melee").item) != "spear":
		return "Defensive with a knife and a spear: the spear's reach (%s)" % [Arms.hand(defs, hale, "melee")]
	_clear(w, hale)
	_give(w, hale, ["knife", "sling"])
	if String(Arms.hand(defs, hale, "melee").item) != "knife":
		return "a sling and a knife: the knife hand to hand (%s)" % [Arms.hand(defs, hale, "melee")]
	# A fight: the blow is the knife's (a d6 + skill, never past 6 + bonus).
	var s: Array = _wolf_on(21, ["knife"], "aggressive", "melee", 1)
	Duel.until_over(s[0], defs, 30)
	var blows := _events(s[0], "attacked", s[1].id)
	if blows.is_empty():
		return "the knife was used"
	# Unarmed villagers take the store's axe or knife when it's all there is.
	var bree = _who(w, "Bree")
	_clear(w, bree)
	bree.stance = {"intent": "aggressive", "method": "melee"}
	var want := Arms.want(defs, bree, [{"item": "knife", "qty": 1, "spoil": 0.0}, {"item": "axe", "qty": 1, "spoil": 0.0}])
	if not String(want.get("item", "")) in ["axe", "knife", "sling", "bow"]:
		return "unarmed with an axe and a knife in the store: %s" % [want]
	# A knife is kept beside the spear in hand: it is a tool now, not a spare.
	_clear(w, hale)
	_give(w, hale, ["spear", "knife", "torch"])
	if Arms.spare(defs, hale).any(func(x): return String(x[0]) in ["knife", "torch"]):
		return "the knife (a tool) and the torch (a light) aren't spares: %s" % [Arms.spare(defs, hale)]
	return _problems(w)


func a_hunter_takes_the_stores_knife() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	_clear(w, hale)
	_give(w, hale, ["spear"])
	hale.stance = {"intent": "defensive", "method": "melee"}
	var store := [{"item": "knife", "qty": 1, "spoil": 0.0}]
	hale.skills["hunting"] = 0.5
	hale.skills["construction"] = 0.5   # 0.60: cutting thatch is construction's now, and a knife aids it: no thatcher either
	hale.skills["foraging"] = 0.5       # 1.6: ...and foraging's since
	if String(Arms.want(defs, hale, store).get("item", "")) == "knife":
		return "no hunter: the knife stays"
	hale.skills["hunting"] = 3.0
	var want := Arms.want(defs, hale, store)
	if String(want.get("item", "")) != "knife" or String(want.pid) != "" or not bool(want.lesser):
		return "a hunter takes the store's knife: %s" % [want]
	return _problems(w)


func spare_spears_go_back_and_none_are_made() -> String:
	var w := _world(3)
	var bree = _who(w, "Bree")
	_clear(w, bree)
	_give(w, bree, ["spear", "spear", "spear", "spear", "spear", "sling", "hide_cloak"])
	bree.stance = {"intent": "protect", "method": "ranged"}
	var sp := Arms.spare(defs, bree)
	if sp != [["spear", 4]]:
		return "four spare spears: %s" % [sp]
	var home := Places.home_area(w, bree)
	var avail := Places.stock(w, defs, home) + [{"item": "spear", "qty": 4, "spoil": 0.0}]
	if String(Arms.want(defs, bree, avail).get("item", "")) in ["spear", "club"]:
		return "armed: no more spears (%s)" % [Arms.want(defs, bree, avail)]
	# The player there, so Bree is in full detail: she puts them away within a day.
	var pc := w.pc_entity()
	pc.pos = bree.pos + Vector2i(2, 0)
	if not w.map.walkable(pc.pos):
		pc.pos = bree.pos
	Sim.run(w, defs, Clock.DAY)
	var made := w.events.filter(func(e): return e.kind == "made" and e.data.get("made", {}).has("spear"))
	var carried := Inventory.count(bree.inventory, "spear")
	var stored := Inventory.count(Places.stock(w, defs, home), "spear")
	print("  Bree with five spears: a day on she carries %d, the stores at home hold %d; %d spears made" % [carried, stored, made.size()])
	if carried > 1 or stored < 4:
		return "the spares go to the store: carried %d, stored %d" % [carried, stored]
	if not made.is_empty():
		return "nobody makes a spear while the store has spares: %s" % [made.map(func(e): return w.entities[int(e.who[0])].name)]
	var p := _problems(w)
	if p != "":
		return p
	# The player's day-112 world (0.41.0), when it is to hand.
	if FileAccess.file_exists(EXPORT_112):
		var r := Store.read_world_file(EXPORT_112, defs)
		if r.world != null:
			var b = r.world.entities.get(16)
			if b != null and b.alive:
				var spare := Arms.spare(defs, b)
				var stock := Places.stock(r.world, defs, Places.home_area(r.world, b))
				var wb := Arms.want(defs, b, stock)
				print("  the player's day 112: Bree's spares %s; she'd next want %s" % [spare, wb])
				if not spare.any(func(x): return String(x[0]) == "spear" and int(x[1]) == 4):
					return "day 112: Bree's four spare spears go back: %s" % [spare]
				if String(wb.get("item", "")) in ["spear", "club"]:
					return "day 112: she wants no more spears: %s" % [wb]
	return ""
