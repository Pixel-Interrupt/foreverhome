extends SceneTree
## 0.95 (the designer's decisions of 2026-12-19): parry and riposte; a shield blocks shots; sickness
## nursed by the hours actually spent abed; the Sower's store threshold, the Green's bare-ground
## warning and stop (and villagers looking past such ground), the Anvil's warning before a word lapses.
## tests/test_combat095.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Land := preload("res://sim/systems/land.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Places := preload("res://sim/systems/places.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["parry_rates_by_skill_and_stance", "no_parry_with_fists_shots_or_spells", "beasts_neither_parry_nor_are_parried",
			"parries_in_a_fight", "riposte_only_aggressive_or_bold", "block_rates_by_shield", "the_hand_free_rule",
			"blocks_in_a_fight", "a_blocked_shot_wears_the_shield", "rest_abed_helps_work_hurts", "hours_abed_are_counted",
			"the_sower_store_threshold", "the_green_warns_and_stops", "green_villagers_look_past_bare_ground",
			"the_anvil_warns_before_a_word_lapses", "a_fight_reloads_the_same", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## Two fighters face to face in the open, each the other's target: `a` strikes `b`.
func _pair(w: World, a_kit: Array, b_kit: Array, b_intent := "defensive", a_skill := 0.0, b_skill := 0.0, b_method := "melee") -> Array:
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var a = Duel.person(w, defs, "Ash", at, a_kit, "aggressive", "melee")
	var b = Duel.person(w, defs, "Birch", at + Vector2i(1, 0), b_kit, b_intent, b_method)
	for x in [a, b]:
		x.ai["traits"] = ["steady", "curious"]
	a.skills["melee"] = a_skill
	b.skills["melee"] = b_skill
	a.hostile = true
	Combat.engage(w, defs, a, b)
	a.combat["target"] = b.id
	b.combat["target"] = a.id
	return [a, b]


func _knife() -> Dictionary:
	return defs.get_def("items", "knife").weapon


# --- parry ----------------------------------------------------------------------------------------

func parry_rates_by_skill_and_stance() -> String:
	var w := _world()
	var rows := []
	for gap in [0, 5, 10, 20, -10]:
		for intent in ["aggressive", "defensive"]:
			var ab := _pair(w, ["knife"], ["knife"], intent, 0.0, float(maxi(0, gap)))
			if gap < 0:
				ab[0].skills["melee"] = float(-gap)
			var p := Combat.parry_chance(w, defs, ab[1], ab[0], _knife())
			var want := clampf(Combat.PARRY_EVEN + Combat.PARRY_PER_LEVEL * (Work.effective_level(defs, float(ab[1].skills.melee)) - Work.effective_level(defs, float(ab[0].skills.melee)))
					+ (Combat.PARRY_DEFENSIVE if intent == "defensive" else 0.0), 0.0, Combat.PARRY_MOST)
			rows.append("gap %d %s %.2f" % [gap, intent.left(3), p])
			if absf(p - want) > 1e-6:
				return "gap %d %s: %.3f (want %.3f)" % [gap, intent, p, want]
			for x in ab:
				Combat.leave_combat(w, x)
				w.entities.erase(x.id)
	print("  " + ", ".join(rows))
	var even := _pair(w, ["knife"], ["knife"], "aggressive")
	if absf(Combat.parry_chance(w, defs, even[1], even[0], _knife()) - Combat.PARRY_EVEN) > 1e-6:
		return "even skill, not Defensive: PARRY_EVEN"
	even[1].stance["intent"] = "defensive"
	if Combat.parry_chance(w, defs, even[1], even[0], _knife()) <= Combat.PARRY_EVEN:
		return "Defensive parries more often"
	var top := _pair(w, ["knife"], ["knife"], "defensive", 0.0, 40.0)
	if absf(Combat.parry_chance(w, defs, top[1], top[0], _knife()) - Combat.PARRY_MOST) > 1e-6:
		return "capped at PARRY_MOST"
	# once a round: a parry just made, none until the round is out
	top[1].combat["pa"] = w.time
	if Combat.parry_chance(w, defs, top[1], top[0], _knife()) != 0.0:
		return "a second parry inside the round"
	top[1].combat["pa"] = w.time - int(defs.config.combat.round_seconds)
	if Combat.parry_chance(w, defs, top[1], top[0], _knife()) <= 0.0:
		return "the next round, a parry again"
	# not facing the striker
	top[1].combat["target"] = -1
	if Combat.parry_chance(w, defs, top[1], top[0], _knife()) != 0.0:
		return "a blow from one they aren't facing is parried"
	return ""


func no_parry_with_fists_shots_or_spells() -> String:
	var w := _world()
	var fists := _pair(w, ["knife"], [], "defensive", 0.0, 10.0)
	if Combat.parry_chance(w, defs, fists[1], fists[0], _knife()) != 0.0:
		return "bare fists parry"
	var bow := _pair(w, ["knife"], ["bow"], "defensive", 0.0, 10.0, "ranged")
	bow[1].pos = bow[0].pos + Vector2i(4, 0)   # (out of arm's length: the bow stays in hand)
	if Combat.parry_chance(w, defs, bow[1], bow[0], _knife()) != 0.0:
		return "a bow in hand parries (%s)" % Combat.effective_method(w, defs, bow[1])
	var armed := _pair(w, ["bow"], ["knife"], "defensive", 0.0, 10.0)
	if Combat.parry_chance(w, defs, armed[1], armed[0], defs.get_def("items", "bow").weapon) != 0.0:
		return "a shot is parried"
	if Combat.parry_chance(w, defs, armed[1], armed[0], {"kind": "magic", "damage": "d6", "range": 1, "spell": "stone_fist"}) != 0.0:
		return "a spell's blow is parried"
	if Combat.parry_chance(w, defs, armed[1], armed[0], Combat.UNARMED) <= 0.0:
		return "a fist's blow can be parried by a blade"
	return ""


func beasts_neither_parry_nor_are_parried() -> String:
	var w := _world()
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Villager", at, ["spear"], "defensive", "melee", {}, 20.0)
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 0))
	Combat.engage(w, defs, wolf, v)
	v.combat["target"] = wolf.id
	wolf.combat["target"] = v.id
	if Combat.parry_chance(w, defs, v, wolf, {"kind": "melee", "damage": "d6", "range": 1}) != 0.0:
		return "a wolf's bite parried"
	if Combat.parry_chance(w, defs, wolf, v, defs.get_def("items", "spear").weapon) != 0.0:
		return "a wolf parries"
	return ""


func parries_in_a_fight() -> String:
	var w := _world()
	var ab := _pair(w, ["knife"], ["knife"], "defensive", 0.0, 0.0)
	var a = ab[0]
	var b = ab[1]
	b.ai["traits"] = ["steady", "caring"]
	var p := Combat.parry_chance(w, defs, b, a, _knife())
	var n := 600
	var parried := 0
	var dmg_parried := 0
	for k in n:
		b.hp = int(b.hp_max)
		b.attributes["strength"] = 10
		b.combat.erase("pa")
		for k2 in ["panic", "flight", "beaten", "was", "rally_at"]:   # (a blow may break their nerve: held in the fight, at their stance)
			b.combat.erase(k2)
		b.stance["intent"] = "defensive"
		b.combat["target"] = a.id
		a.skills["melee"] = 0.0   # (each blow and parry teaches: held where they were)
		b.skills["melee"] = 0.0
		var out: Dictionary = Combat.attack(w, defs, a, b)
		if out.get("parried", false):
			parried += 1
			dmg_parried += int(out.damage)
		w.time += int(defs.config.combat.round_seconds)
	var rate := float(parried) / n
	print("  %d of %d blows parried (%.2f, the chance %.2f); a parried blow does %d" % [parried, n, rate, p, dmg_parried])
	if absf(rate - p) > 0.05:
		return "parry rate %.2f against %.2f" % [rate, p]
	if dmg_parried != 0:
		return "a parried blow did damage"
	var evs := w.events.filter(func(ev): return ev.kind == "attacked" and ev.data.get("parried", false))
	if evs.size() != parried or int(evs[0].who[1]) != b.id or String(evs[0].data.get("by", "")) != "knife":
		return "the parries' events (%d)" % evs.size()
	if evs.any(func(ev): return ev.data.get("riposte", false)) or w.events.any(func(ev): return ev.kind == "attacked" and ev.data.get("riposte", false)):
		return "a Defensive steady fighter riposted"
	return _problems(w)


func riposte_only_aggressive_or_bold() -> String:
	var counts := {}
	for who in [["defensive", "steady"], ["aggressive", "steady"], ["defensive", "bold"]]:
		var w := _world()
		var ab := _pair(w, ["knife"], ["knife"], String(who[0]), 0.0, 30.0)
		var a = ab[0]
		var b = ab[1]
		b.ai["traits"] = [String(who[1]), "curious"]
		var parried := 0
		var rip := 0
		for k in 300:
			for x in [a, b]:
				x.hp = int(x.hp_max)
				x.attributes["strength"] = 10
			a.skills["melee"] = 0.0
			b.skills["melee"] = 30.0
			b.combat.erase("pa")
			for k2 in ["panic", "flight", "beaten", "was", "rally_at"]:
				b.combat.erase(k2)
			b.stance["intent"] = String(who[0])
			b.combat["target"] = a.id
			var out: Dictionary = Combat.attack(w, defs, a, b)
			if out.get("parried", false):
				parried += 1
				if out.has("riposte"):
					rip += 1
			w.time += int(defs.config.combat.round_seconds)
		var evs := w.events.filter(func(ev): return ev.kind == "attacked" and ev.data.get("riposte", false))
		counts["%s/%s" % who] = [parried, rip, evs.size()]
		var should: bool = who[0] == "aggressive" or who[1] == "bold"
		if parried == 0:
			return "%s: never parried" % [who]
		if should and (rip != parried or evs.size() != rip or int(evs[0].who[0]) != b.id):
			return "%s: %d parries, %d ripostes (%d events)" % [who, parried, rip, evs.size()]
		if not should and rip > 0:
			return "%s riposted" % [who]
		# a riposte can't itself be parried: the striker never parries it
		if w.events.any(func(ev): return ev.kind == "attacked" and ev.data.get("parried", false) and int(ev.who[1]) == a.id):
			return "a riposte parried"
	print("  [parries, ripostes, events]: %s" % [counts])
	return ""


# --- shields against shots ------------------------------------------------------------------------

func _archer_and(w: World, kit: Array, intent := "defensive", method := "melee") -> Array:
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var a = Duel.person(w, defs, "Archer", at, ["bow"], "aggressive", "ranged")
	var b = Duel.person(w, defs, "Shield", at + Vector2i(3, 0), kit, intent, method)
	a.hostile = true
	Combat.engage(w, defs, a, b)
	return [a, b]


func block_rates_by_shield() -> String:
	var w := _world()
	var bow: Dictionary = defs.get_def("items", "bow").weapon
	var none := _archer_and(w, ["spear"])
	var plain := _archer_and(w, ["spear", "shield"])
	var tower := _archer_and(w, ["spear", "tower_shield"])
	var got := [Combat.shot_block_of(w, defs, none[1], bow), Combat.shot_block_of(w, defs, plain[1], bow), Combat.shot_block_of(w, defs, tower[1], bow)]
	print("  no shield %.2f, a shield %.2f, a tower shield %.2f" % got)
	if got[0] != 0.0 or absf(got[1] - 0.15) > 1e-6 or absf(got[2] - 0.25) > 1e-6:
		return "block chances %s" % [got]
	if Combat.shot_block_of(w, defs, tower[1], {"kind": "magic", "damage": "d6", "range": 6, "spell": "firebolt"}) != 0.0:
		return "a bolt blocked"
	# one rule: the tower shield no longer makes shots miss more as well
	var e1 := Combat.evasion(w, defs, plain[0], plain[1])
	var e2 := Combat.evasion(w, defs, tower[0], tower[1])
	if absf(e1 - e2) > 1e-6 or defs.get_def("items", "tower_shield").has("shot_cover"):
		return "shot_cover still counts (%.2f against %.2f)" % [e2, e1]
	var wolf = Animals.spawn_at(w, defs, "wolf", plain[1].pos + Vector2i(0, 2))
	if Combat.shot_block_of(w, defs, wolf, bow) != 0.0:
		return "a beast blocks"
	return ""


func the_hand_free_rule() -> String:
	var w := _world()
	var bow: Dictionary = defs.get_def("items", "bow").weapon
	var axe := _archer_and(w, ["axe", "shield"], "aggressive")
	if not Arms.shield_held(defs, axe[1], "melee").is_empty() or Combat.shot_block_of(w, defs, axe[1], bow) != 0.0:
		return "a shield blocks beside a two-handed axe"
	var archer := _archer_and(w, ["bow", "shield"], "defensive", "ranged")
	archer[1].pos = archer[0].pos + Vector2i(5, 0)
	if Combat.shot_block_of(w, defs, archer[1], bow) != 0.0:
		return "a shield blocks with a bow out"
	var club := _archer_and(w, ["club", "shield"])
	if Combat.shot_block_of(w, defs, club[1], bow) <= 0.0:
		return "a shield beside a club blocks"
	club[1].ai["hand"] = {"shield": ["", 0]}   # (taken off: carried, not on the arm)
	if Combat.shot_block_of(w, defs, club[1], bow) != 0.0:
		return "a shield taken off blocks"
	return ""


func blocks_in_a_fight() -> String:
	var w := _world()
	defs.get_def("items", "tower_shield")["breaks_in_use"] = 0.0   # (here: the board holds)
	var ab := _archer_and(w, ["spear", "tower_shield"])
	var a = ab[0]
	var b = ab[1]
	a.skills["ranged"] = 20.0
	var shots := 0
	var blocked := 0
	var landed := 0
	for k in 800:
		b.hp = int(b.hp_max)
		b.attributes["strength"] = 10
		var out: Dictionary = Combat.attack(w, defs, a, b)
		shots += 1
		if out.get("blocked", false):
			blocked += 1
			if int(out.damage) != 0:
				return "a blocked shot did damage"
		elif not out.get("missed", false):
			landed += 1
	defs.get_def("items", "tower_shield")["breaks_in_use"] = 0.02
	var rate := float(blocked) / float(blocked + landed)
	print("  %d shots: %d blocked, %d landed (%.2f of those that would have landed)" % [shots, blocked, landed, rate])
	if absf(rate - 0.25) > 0.05:
		return "block rate %.2f" % rate
	var evs := w.events.filter(func(ev): return ev.kind == "attacked" and ev.data.get("blocked", false))
	if evs.size() != blocked or String(evs[0].data.get("by", "")) != "tower_shield":
		return "the blocks' events"
	return _problems(w)


func a_blocked_shot_wears_the_shield() -> String:
	var w := _world()
	var sd: Dictionary = defs.get_def("items", "shield")
	if float(sd.get("breaks_in_use", 0.0)) <= 0.0 or float(defs.get_def("items", "tower_shield").get("breaks_in_use", 0.0)) >= float(sd.breaks_in_use):
		return "the data: a shield cracks sometimes, a tower shield less often"
	sd["breaks_in_use"] = 1.0
	var ab := _archer_and(w, ["club", "shield"])
	var ledger := int(w.ledger.get("shield", 0))
	var broke := false
	for k in 200:
		ab[1].hp = int(ab[1].hp_max)
		var out: Dictionary = Combat.attack(w, defs, ab[0], ab[1])
		if out.get("blocked", false):
			broke = true
			break
	sd["breaks_in_use"] = 0.04
	if not broke:
		return "never blocked"
	if Inventory.count(ab[1].inventory, "shield") != 0 or int(w.ledger.get("shield", 0)) != ledger - 1:
		return "the shield is still carried, or the ledger didn't follow"
	if w.events.filter(func(ev): return ev.kind == "tool_broke" and String(ev.data.get("item", "")) == "shield").is_empty():
		return "no tool_broke event"
	if Combat.shot_block_of(w, defs, ab[1], defs.get_def("items", "bow").weapon) != 0.0:
		return "a broken shield still blocks"
	return _problems(w)


# --- sickness: rest abed --------------------------------------------------------------------------

func _sick(w: World):
	var v = null
	for e in w.living_people():
		if e.id != w.pc and e.bed != null:
			v = e
			break
	v.conditions = [{"id": "chill", "since": w.time, "stage": 1, "stage_since": w.time, "treated": false}]
	for n in defs.ids("needs"):
		v.needs[n] = 100.0
	return v


func rest_abed_helps_work_hurts() -> String:
	var w := _world()
	var v = _sick(w)
	var stage: Dictionary = Disease.stage_def(defs, v.conditions[0])
	var p := float(stage.get("effects", {}).get("breaks_per_day", 0.0))
	if p <= 0.0:
		return "the chill's fevered stage breaks (data)"
	var got := {}
	for h in [0, 8, 12, 16, 22]:
		v.ai[Disease.ABED] = h
		got[h] = Disease.break_chance(w, defs, v, stage) / Disease.Lazy.l("res://sim/systems/remedies.gd").break_mult(w, v) * Disease.frail_mult(v)
	print("  x plain by hours abed: %s" % [got.keys().map(func(k): return "%dh %.2f" % [k, got[k] / p])])
	if absf(got[0] - p) > 1e-6 or absf(got[8] - p) > 1e-6:
		return "a day at work, a night's sleep: the plain chance"
	if absf(got[12] / p - 1.25) > 1e-3 or absf(got[16] / p - Disease.BREAK_NURSED) > 1e-3 or absf(got[22] / p - Disease.BREAK_NURSED) > 1e-3:
		return "by the hour to x%.1f at %d hours" % [Disease.BREAK_NURSED, Disease.ABED_FULL]
	v.ai[Disease.ABED] = 20
	v.needs["food"] = 0.0
	var hungry := Disease.break_chance(w, defs, v, stage)
	if absf(hungry - p * Disease.BREAK_NEGLECTED * Disease.Lazy.l("res://sim/systems/remedies.gd").break_mult(w, v) / Disease.frail_mult(v)) > 1e-6:
		return "hungry at the roll: halved whatever the hours (%.3f)" % hungry
	v.needs["food"] = 100.0
	# a bed owned but not lain in no longer nurses
	v.ai.erase(Disease.ABED)
	if absf(Disease.break_chance(w, defs, v, stage) / Disease.Lazy.l("res://sim/systems/remedies.gd").break_mult(w, v) * Disease.frail_mult(v) - p) > 1e-6:
		return "owning a bed nurses"
	# away (tier 2), bedridden with a bed: the whole of it
	v.tier = 2
	var cap_was := Disease.capacity_mult(defs, v)
	if Disease.bedridden(defs, v):
		if absf(float(Disease.abed_hours(w, defs, v)) - Disease.ABED_FULL) > 0.0:
			return "away and bedridden: ABED_FULL"
	else:
		print("  (the chill's stage isn't bedridden at capacity %.2f: the away rule unchecked)" % cap_was)
	v.tier = 1
	return ""


func hours_abed_are_counted() -> String:
	var w := _world()
	var v = _sick(w)
	v.pos = v.bed
	v.action = {"type": "sleep", "since": w.time}
	if not Disease.abed(w, defs, v):
		return "asleep in their own bed is abed"
	v.action = null
	if not Disease.abed(w, defs, v):
		return "lying idle in bed is abed"
	v.action = {"type": "work", "process": "chop_firewood", "progress": 0, "done": 0, "repeat": true}
	if Disease.abed(w, defs, v):
		return "at work is abed"
	v.action = null
	v.pos = v.bed + Vector2i(3, 0)
	if Disease.abed(w, defs, v):
		return "out of bed is abed"
	# the live minutes count them: a run of hours in bed
	v.pos = v.bed
	v.ai.erase(Disease.ABED)
	w.time = (w.time / Clock.DAY) * Clock.DAY + 10 * Clock.HOUR
	Sim.run(w, defs, 5 * Clock.HOUR)
	var h := int(v.ai.get(Disease.ABED, 0))
	print("  five hours on: %d counted abed (%s at %s, bed %s)" % [h, v.action, v.pos, v.bed])
	if h <= 0 or h > 5:
		return "the hours counted (%d)" % h
	if not (v.ai[Disease.ABED] is int):
		return "whole numbers"
	# the roll begins it again
	Disease.day(w, defs)
	if v.ai.has(Disease.ABED):
		return "the daily roll leaves the count"
	return _problems(w)


# --- taboos -------------------------------------------------------------------------------------------

func _follower(w: World, g: String, who = null):
	var e = who
	if e == null:
		e = w.pc_entity()
	if not e.ai.has(Gods.KEY):
		e.ai[Gods.KEY] = {"g": "", "f": 0, "n": 0, "d": 0}
	e.ai[Gods.KEY]["g"] = g
	e.ai[Gods.KEY]["f"] = 80
	e.ai[Gods.KEY].erase("t")
	return e


func _taboos(w: World, e) -> int:
	return w.events.filter(func(ev): return ev.kind == "taboo_broken" and int(ev.who[0]) == e.id).size()


func the_sower_store_threshold() -> String:
	var w := _world()
	var pc = _follower(w, "sower")
	var home := Places.home_id(w, pc)
	var store = null
	for s in w.structures:
		if s.has("storage") and Places.area(w, home).has_point(Vector2i(s.pos[0], s.pos[1])):
			store = s
			break
	if store == null:
		return "no store at home"
	var ev := {"kind": "rotted", "who": [int(store.id)], "data": {"item": "berries", "qty": 1}, "t": w.time}
	Gods.from_event(w, defs, ev)
	if _taboos(w, pc) != 0:
		return "a portion gone off in the store broke it"
	ev.data.qty = int(Gods.cfg(defs).rot_store_most) - 1
	Gods.from_event(w, defs, ev)
	var after := _taboos(w, pc)
	print("  1 then %d more portions rotted in the store today: %d broken (at %d)" % [int(ev.data.qty), after, int(Gods.cfg(defs).rot_store_most)])
	if after != 1:
		return "a lot rotting at once breaks it (%d)" % after
	# the tally is the day's: tomorrow begins afresh
	pc.ai[Gods.KEY].erase("t")
	w.time += Clock.DAY
	ev["t"] = w.time
	ev.data.qty = 1
	Gods.from_event(w, defs, ev)
	if _taboos(w, pc) != 1:
		return "yesterday's rot counted today"
	# own pack: always
	Gods.from_event(w, defs, {"kind": "rotted", "who": [pc.id], "data": {"item": "berries", "qty": 1}, "t": w.time})
	if _taboos(w, pc) != 2:
		return "rot in their own pack always counts"
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var pe2 = r2.world.entities.get(int(r2.world.place_ids[home]))
	if pe2 == null or not (pe2.ai.get(Gods.ROT_DAY) is Array):
		return "the day's tally saved"
	return ""


func _forest_spot(w: World, near: Vector2i) -> Vector2i:
	return AI._nearest_tag_spot(w, defs, near, "forest", "chop_firewood")


func _woody(w: World, near: Vector2i) -> Vector2i:
	var best := near
	var most := 0
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var p := near + Vector2i(dx, dy)
			if not w.map.walkable(p) or w.map.has_tag(p, "forest") and not w.map.walkable(p):
				continue
			var k := 0
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					if (ox != 0 or oy != 0) and w.map.has_tag(p + Vector2i(ox, oy), "forest"):
						k += 1
			if k > most:
				most = k
				best = p
	return best


func _bare(w: World, p: Vector2i, pid := "chop_firewood") -> void:
	for k in 40:
		if Land.mult_at(w, defs, pid, p) < float(Gods.cfg(defs).bare_below) * 0.5:
			return
		Land.draw(w, defs, pid, Land.cell_of(w, defs, p), 50.0)


func the_green_warns_and_stops() -> String:
	var w := _world()
	var pc = _follower(w, "green")
	var spot := _forest_spot(w, pc.pos)
	if spot.x < 0:
		return "no forest near"
	spot = _woody(w, spot)   # (beside several trees: the next round has a tree to go to, so only the taboo stops it)
	pc.pos = spot
	var pid := "chop_firewood"
	var src = Work.check(w, defs, pc, pid).source
	if Gods.bare_at(w, defs, pc, pid, src):
		return "fresh ground is bare"
	_bare(w, spot)
	src = Work.check(w, defs, pc, pid).source
	print("  the ground there gives %.2f (bare below %.2f)" % [Land.mult_at(w, defs, pid, src), float(Gods.cfg(defs).bare_below)])
	if not Gods.bare_at(w, defs, pc, pid, src):
		return "worked ground isn't bare"
	_follower(w, "sower")
	if Gods.bare_at(w, defs, pc, pid, src):
		return "bare for a follower of another god"
	_follower(w, "green")
	# a run: the first round (begun by hand) breaks it; the repeat stops before the next
	for n in defs.ids("needs"):
		pc.needs[n] = 100.0
	pc.action = {"type": "work", "process": pid, "progress": 0, "done": 0, "repeat": true, "since": w.time}
	var need := Work.labour_seconds(defs, pc, pid, w)
	Work.tick(w, defs, pc, need + 1)
	var stops := w.events.filter(func(ev): return ev.kind == "work_stopped" and int(ev.who[0]) == pc.id)
	print("  one round: %d taboo broken; then %s" % [_taboos(w, pc), stops.map(func(ev): return ev.data.why)])
	if _taboos(w, pc) != 1:
		return "the round begun by hand breaks it (%d)" % _taboos(w, pc)
	if stops.is_empty() or String(stops[-1].data.why) != Gods.bare_words(defs) or pc.action != null:
		return "the repeat didn't stop before the next round"
	if not Gods.bare_words(defs).contains("Green"):
		return "the words name the Green"
	return _problems(w)


func green_villagers_look_past_bare_ground() -> String:
	var w := _world()
	var v = null
	for e in w.living_people():
		if e.id != w.pc:
			v = e
			break
	var spot := _forest_spot(w, v.pos)
	if spot.x < 0:
		return "no forest near"
	_bare(w, spot)
	var plain := AI._nearest_tag_spot(w, defs, v.pos, "forest", "chop_firewood", v)
	_follower(w, "green", v)
	var green := AI._nearest_tag_spot(w, defs, v.pos, "forest", "chop_firewood", v)
	print("  an unbelieving villager would cut at %s (%.2f); a follower of the Green at %s (%.2f)" % [plain, Land.mult_at(w, defs, "chop_firewood", plain), green, Land.mult_at(w, defs, "chop_firewood", green)])
	if green.x < 0:
		return "nowhere at all"
	if Gods.bare_at(w, defs, v, "chop_firewood", green):
		return "the follower still takes bare ground"
	return ""


func the_anvil_warns_before_a_word_lapses() -> String:
	var w := _world()
	var pc = _follower(w, "anvil")
	var v = null
	for e in w.living_people():
		if e.id != w.pc:
			v = e
			break
	var plan := {"id": 999001, "type": "hut", "pos": [0, 0], "delivered": {}}
	w.plans.append(plan)
	pc.ai["promise"] = {"kind": "help", "for": v.id, "plan": 999001, "since": w.time, "until": w.time + 6 * Clock.HOUR}
	var dues := func(): return w.events.filter(func(ev): return ev.kind == "word_due")
	Offers.hour(w, defs)
	if not dues.call().is_empty():
		return "warned six hours before"
	w.time += 2 * Clock.HOUR + 30 * 60
	Offers.hour(w, defs)
	var d: Array = dues.call()
	if d.size() != 1 or int(d[0].data.h) != 4 or int(d[0].who[1]) != v.id:
		return "warned three and a half hours before (%s)" % [d]
	Offers.hour(w, defs)
	if dues.call().size() != 1:
		return "warned twice"
	# a pledge too
	pc.ai.erase("promise")
	pc.ai["pledge"] = {"kind": "sick", "for": v.id, "who": v.id, "place": Places.home_id(w, v), "since": w.time, "until": w.time + 3 * Clock.HOUR}
	Gods.warn_word(w, defs, pc, pc.ai.pledge, "pledge")
	if dues.call().size() != 2:
		return "a pledge's warning"
	# not for a follower of another god
	_follower(w, "sower")
	pc.ai["promise"] = {"kind": "help", "for": v.id, "plan": 999001, "since": w.time, "until": w.time + 2 * Clock.HOUR}
	Offers.hour(w, defs)
	if dues.call().size() != 2:
		return "warned a follower of the Sower"
	# the Anvil's taboo: a promise let slide is a broken word
	_follower(w, "anvil")
	var task_err := _anvil_task(w, pc, v, dues)
	if task_err != "":
		return task_err
	Gods.from_event(w, defs, {"kind": "promise_broken", "who": [pc.id, v.id], "data": {"kind": "help"}, "t": w.time})
	if _taboos(w, pc) != 1:
		return "a promise broken doesn't break the Anvil's taboo"
	return ""


## 0.95 (the designer: "employer tasks too"): the player's employer's task (due a day after it is
## given) is warned four hours before, once, the mark saved; a task for a follower of another god isn't.
func _anvil_task(w: World, pc, v, dues: Callable) -> String:
	pc.ai.erase("promise")
	pc.ai.erase("pledge")
	w.plans = w.plans.filter(func(pl): return int(pl.id) != 999001)   # (the made-up plan above: no save of it)
	var before: int = dues.call().size()
	var b: Dictionary = Social.form(w, "employer", v.id, pc.id, {})
	var task: Dictionary = Requests.assign(w, b, v, {"process": "forage_berries", "rounds": 1})
	Offers.hour(w, defs)
	if dues.call().size() != before:
		return "a task warned a day before it's due"
	w.time = int(task.due) - 3 * Clock.HOUR - 20 * 60
	Offers.hour(w, defs)
	var d: Array = dues.call()
	if d.size() != before + 1 or String(d[-1].data.kind) != "task" or int(d[-1].who[1]) != v.id or int(d[-1].data.h) != 4:
		return "an employer's task wasn't warned once, four hours before (%s)" % [d.slice(before)]
	print("  (%s)" % EventText.told(d[-1], w, defs))
	# the mark is saved: a reload warns no more
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	var due2 := func(): return w2.events.filter(func(ev): return ev.kind == "word_due").size()
	var n2: int = due2.call()
	Offers.hour(w2, defs)
	if due2.call() != n2:
		return "a reload warned the task again"
	Offers.hour(w, defs)
	if dues.call().size() != before + 1:
		return "the task warned twice"
	# not for a follower of another god
	b.state.erase("task")
	_follower(w, "sower")
	var t2: Dictionary = Requests.assign(w, b, v, {"process": "forage_berries", "rounds": 1})
	w.time = int(t2.due) - 2 * Clock.HOUR
	Offers.hour(w, defs)
	if dues.call().size() != before + 1:
		return "a follower of the Sower was warned of a task"
	b.state.erase("task")
	_follower(w, "anvil")
	return ""


func a_fight_reloads_the_same() -> String:
	var w := _world(11)
	var ab := _pair(w, ["knife", "shield"], ["spear"], "aggressive", 5.0, 5.0)
	ab[1].ai["traits"] = ["bold", "curious"]
	Sim.run(w, defs, 60)
	var w2 = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs).world
	w2._defs = defs
	w2.checks = true
	Sim.run(w, defs, 600)
	Sim.run(w2, defs, 600)
	var s1 := JSON.stringify(Codec.to_dict(w, defs, "t"))
	var s2 := JSON.stringify(Codec.to_dict(w2, defs, "t"))
	var p1 := w.events.filter(func(ev): return ev.kind == "attacked" and (ev.data.get("parried", false) or ev.data.get("riposte", false))).size()
	print("  ten minutes on from a reload: %s; %d parries and ripostes" % ["the same" if s1 == s2 else "DIFFERENT", p1])
	return "" if s1 == s2 else "a reload went on differently"


func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var pc = w.pc_entity()
	print("  loaded; the player follows %s; %d sick" % [Gods.of(pc) if Gods.of(pc) != "" else "no god", w.living_people().filter(func(e): return not e.conditions.is_empty()).size()])
	Sim.run(w, defs, 6 * Clock.HOUR)
	var after := Invariants.check(w, defs)
	print("  six hours on, %d invariant notes (%d before)" % [after.size(), before])
	if after.size() > before:
		return "new invariant problems: %s" % [after]
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	return "" if r2.world != null else "didn't round-trip"
