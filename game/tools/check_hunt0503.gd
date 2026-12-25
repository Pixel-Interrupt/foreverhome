extends SceneTree
## 0.50.3: hunting (the player, playtesting 0.50: "killing a wild boar with a bow and level 5
## hunting/level 0 ranged was way too easy, it died before it had a chance to move. Give it
## some more HP and/or check other balance options."; then "don't do too much with range...
## if I lose range I won't be able to catch the damn things").
## tests/test_hunt0503.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --stats N` prints only the trials' table (N trials a cell), for before/after numbers.
## 0.54.2 (aim: the player, "I'm one-shotting every rabbit I come across with hunting 6 and ranged 0"):
## shots miss (Combat.hit_chance), bolts too, a hunter gets nearer before game bolts
## (Animals.startle_reach), the boar retuned; `-- --stats N boar deer` for some animals only.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Magic := preload("res://sim/systems/magic.gd")

## The hunter's Strength is padded by this so a trial never kills the player character (a dead
## player freezes the world); "would have died" is damage taken past HP + their real Strength.
const PAD := 200
const STRENGTH := 10
## The hunters: the player's (ranged 0, hunting 5) and a practised one.
const NOVICE := {"ranged": 0.0, "hunting": 5.0}
const SKILLED := {"ranged": 12.0, "hunting": 12.0}
const SPOT := Vector2i(120, 170)
const TRIAL_STEPS := 360   # half an hour of game time
## Shooting from close: a hunter who stood still near it (prey bolts from someone standing only
## within half its sight), or stalked it step by step.
const CLOSE := 4

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1 and args[0] == "--stats":
		var n := int(args[1]) if args.size() > 1 else 200
		_print_table(_table(n, true, args.slice(2)))   # (0.54.2: `--stats N boar deer`: those animals only)
		quit(0)
		return
	var failed := 0
	var only := args
	for name in ["the_data", "a_hurt_boar_charges_the_archer", "it_gives_up_on_one_who_runs", "cornered_it_turns",
			"prey_still_flees", "a_wolf_still_fights", "hunting_counts_toward_a_shot",
			"attacking_a_villager", "an_assault_that_kills_or_is_fled",
			"hit_chances_by_skill_distance_and_target", "a_novice_misses_a_master_rarely", "bolts_miss_too",
			"a_missed_rabbit_bolts", "the_longbow_changes_damage_not_chance", "a_hunter_gets_nearer",
			"the_trials"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

## A world without villagers in high summer (no wolves come by spawn then; the trials place
## their own), the player at SPOT with nothing else wild about.
func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", false)
	w._defs = defs
	var cal: Dictionary = defs.config.calendar
	w.time = (int(cal.season_days) + 1) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var pc := w.pc_entity()
	pc.pos = SPOT
	Tiers.update(w, defs)
	_clear_wild(w, null)
	return w


func _clear_wild(w: World, keep) -> void:
	for id in w.entity_ids().duplicate():
		var e = w.entities.get(id)
		if e != null and e.kind == "animal" and e != keep:
			Animals.remove(w, e)


## The player made a hunter afresh: whole, the weapon only (or "bow+spear": a bow to shoot and a
## spear for when it comes to hands), the skills given, Aggressive with it (the screen's Hunt
## sets Aggressive and keeps the method).
func _hunter(w: World, weapon: String, skills: Dictionary, intent := "aggressive") -> void:
	var pc := w.pc_entity()
	for s in pc.inventory:
		w.ledger_change(s.item, -int(s.qty))
	pc.inventory = []
	for item in weapon.split("+"):
		Inventory.add(pc.inventory, item, 1)
		w.ledger_change(item, 1)
	weapon = weapon.split("+")[0]
	pc.spells = []
	var magic: bool = defs.has("spells", weapon)
	if magic:   # 0.54.2: a bolt known instead of a weapon carried (its skill is magic, not ranged)
		for s in pc.inventory.duplicate():
			if String(s.item) == weapon:
				Inventory.take(pc.inventory, weapon, 1)
				w.ledger_change(weapon, -1)
		pc.spells = [weapon]
		pc.ai.erase("bolt")
	pc.combat = {}
	pc.ai.erase("arm_at")   # 0.56: a fresh hunter for each trial (a fight's end no longer rests the arm: Combat.leave_combat)
	for k in [Magic.COOL, Magic.XP, Magic.MODS, Magic.FREE]:
		pc.ai.erase(k)   # 0.82: afresh in the spell too: no bolt still gathering from the last trial, no XP or modifiers grown over them
	pc.action = null
	pc.pos = SPOT
	pc.hp_max = int(defs.config.combat.base_hp)
	pc.hp = pc.hp_max
	pc.wounds = 0
	pc.injuries = []
	pc.attributes["strength"] = STRENGTH + PAD
	pc.skills = {}
	for k in skills:
		pc.skills[("magic" if magic and k == "ranged" else k)] = float(skills[k])   # a mage's "ranged" is their magic
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.health = 100.0
	var method := "magic" if magic else ("ranged" if _kind(weapon) == "ranged" else "melee")
	Commands.apply(w, defs, {"type": "stance", "intent": intent, "method": method})


## A weapon's kind ("ranged", "melee"), or "magic" for a bolt spell.
func _kind(weapon: String) -> String:
	if defs.has("spells", weapon):
		return "magic"
	return String(defs.get_def("items", weapon).get("weapon", {}).get("kind", "melee"))


## How far a weapon (or a bolt) reaches.
func _range(weapon: String) -> int:
	if defs.has("spells", weapon):
		return int(defs.get_def("spells", weapon).range)
	return int(defs.get_def("items", weapon).weapon.get("range", 1))


## A walkable free tile at Chebyshev distance d from `from` (east first, then round).
func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return from + Vector2i(d, 0)


## Where a hunter shoots from: the weapon's range, or for prey the nearest a walking hunter
## gets before it startles (sight + 1: it bolts from someone walking within its sight).
func _start_distance(animal: String, weapon: String, close := false, skills := {}) -> int:
	var d: Dictionary = defs.get_def("animals", animal)
	var r := _range(weapon.split("+")[0])
	if close:
		return mini(r, CLOSE)
	if bool(d.get("hostile", false)):
		return r
	return mini(r, _startles(animal, skills) + 1)


## The nearest a walking hunter with these skills gets before the animal bolts (0.54.2: nearer
## for a hunter, Animals.startle_reach).
func _startles(animal: String, skills: Dictionary) -> int:
	return Animals.startle_reach(defs, int(defs.get_def("animals", animal).sight), {"skills": skills}, true)


## One hunt: the player shoots at an animal `dist` off and the fight runs to its end, the
## animal's death, the hunter's (by the unpadded count) or half an hour. Seeded per trial.
func _trial(w: World, animal: String, weapon: String, skills: Dictionary, p_seed: int, dist := -1, log := false) -> Dictionary:
	_hunter(w, weapon, skills)
	_clear_wild(w, null)
	w.rng.seed = p_seed
	var pc := w.pc_entity()
	var d := dist if dist >= 0 else _start_distance(animal, weapon, false, skills)
	var a = Animals.spawn_at(w, defs, animal, _tile_at(w, pc.pos, d))
	var err := Commands.apply(w, defs, {"type": "attack", "target": a.id})
	var out := {"killed": false, "shots": 0, "missed": 0, "blows": 0, "seconds": 0, "taken": 0, "hurt": false, "died": false,
			"reached": false, "closest": d, "err": err}
	if err != "":
		return out
	var t0 := w.time
	var n0 := w.events.size()
	var full: int = pc.hp_max + STRENGTH + PAD
	for i in TRIAL_STEPS:
		Sim.step(w, defs)
		for k in range(n0, w.events.size()):
			var ev = w.events[k]
			if ev.kind == "attacked" and ev.who.size() >= 2:
				if int(ev.who[0]) == pc.id and int(ev.who[1]) == a.id:
					out.shots += 1 if String(ev.data.get("method", "")) in ["ranged", "magic"] else 0
					out.missed += 1 if bool(ev.data.get("missed", false)) else 0
					out.blows += 1
					if not out.killed and int(a.attributes.strength) <= 0:
						out.killed = true
				elif int(ev.who[0]) == a.id:
					out.reached = true
			if log and ev.kind in ["attacked", "killed", "morale_broke", "fled", "fight_over", "took_up", "charged"]:
				print("    t+%3ds %s %s %s" % [w.time - t0, ev.kind, ev.who, ev.data])
		n0 = w.events.size()
		if a.pos != null and pc.pos != null:
			out.closest = mini(int(out.closest), Combat.dist(a.pos, pc.pos))
		if log and (w.time - t0) % 10 == 0:
			print("    t+%3ds pc %s hp %d str %d | %s %s hp %d str %d d=%d %s" % [w.time - t0, pc.pos, pc.hp, int(pc.attributes.strength) - PAD, animal, a.pos, a.hp, a.attributes.strength, Combat.dist(pc.pos, a.pos), a.combat.keys()])
		var taken: int = full - int(pc.hp) - int(pc.attributes.strength)
		if taken >= pc.hp_max + STRENGTH:
			out.died = true
			break
		if not a.alive:
			out.killed = true
			break
		if a.combat.is_empty() and pc.combat.is_empty():
			break
	out.seconds = w.time - t0
	out.taken = full - int(pc.hp) - int(pc.attributes.strength)
	out.hurt = int(out.taken) > 0
	_clear_wild(w, null)
	Combat.leave_combat(w, pc)
	return out


## n trials a cell: an animal, a weapon, a hunter. Each cell its own world (a summer's half hours).
func _cell(animal: String, weapon: String, skills: Dictionary, n: int, close := false, base_seed := 5000) -> Dictionary:
	var w := _world(7)
	var r := {"n": n, "kills": 0, "shots": 0, "all_shots": 0, "missed": 0, "seconds": 0, "taken": 0.0, "hurt": 0, "died": 0, "reached": 0, "two": 0, "dist": _start_distance(animal, weapon, close, skills)}
	for i in n:
		var t := _trial(w, animal, weapon, skills, base_seed + i, int(r.dist))
		if String(t.err) != "":
			r["err"] = t.err
			return r
		r.all_shots += int(t.shots)
		r.missed += int(t.missed)
		if t.killed:
			r.kills += 1
			r.shots += int(t.blows)
			r.seconds += int(t.seconds)
			if int(t.blows) <= 2:
				r.two += 1
		r.taken += float(t.taken)
		r.hurt += 1 if t.hurt else 0
		r.died += 1 if t.died else 0
		r.reached += 1 if t.reached else 0
	r["problems"] = Invariants.check(w, defs)
	return r


## 0.54.2: rabbits, the longbow and the firebolt too; the scenario's quicker table (`full` false)
## leaves the longbow and the bolt at the wolf out and runs the cells 0.50.3 had (boar, deer and
## wolf with bow and sling) at `n`, the rest at `n_new`.
func _table(n: int, full := true, only := [], n_new := -1) -> Array:
	var rows := []
	for animal in ["boar", "deer", "rabbit", "wolf"]:
		if not only.is_empty() and not animal in only:
			continue
		for weapon in ["bow", "longbow", "sling", "firebolt"]:
			if not full and animal == "wolf" and weapon in ["longbow", "firebolt"]:
				continue
			for who in ["novice", "skilled"]:
				for close in ([false, true] if animal != "wolf" else [false]):   # (a wolf comes to you)
					var m := n if n_new < 0 or (animal in ["boar", "deer", "wolf"] and weapon in ["bow", "sling"]) else n_new
					var c := _cell(animal, weapon, NOVICE if who == "novice" else SKILLED, m, close)
					c["animal"] = animal
					c["weapon"] = weapon
					c["who"] = who
					c["close"] = close
					if c.has("err"):
						print("ERROR %s %s %s: %s" % [animal, weapon, who, c.err])
					rows.append(c)
	return rows


func _print_table(rows: Array) -> void:
	print("animal weapon    hunter  from  killed  blows/kill  rounds/kill  2-shot  reached  hurt  dmg-taken  died   hit%")
	for c in rows:
		var k := maxi(1, int(c.kills))
		print("%-6s %-9s %-7s %4d  %5.1f%%  %10.1f  %11.1f  %5.1f%%  %6.1f%%  %4.1f%%  %9.2f  %4.1f%%  %5.1f%%" % [c.animal, c.weapon, c.who, int(c.dist),
				100.0 * c.kills / c.n, float(c.shots) / k, float(c.seconds) / k / float(defs.config.combat.round_seconds),
				100.0 * c.two / c.n, 100.0 * c.reached / c.n, 100.0 * c.hurt / c.n, c.taken / c.n, 100.0 * c.died / c.n,
				100.0 * (1.0 - float(c.get("missed", 0)) / maxf(1.0, float(c.get("all_shots", 0))))])


func _row(rows: Array, animal: String, weapon: String, who: String, close := false) -> Dictionary:
	for c in rows:
		if c.animal == animal and c.weapon == weapon and c.who == who and bool(c.close) == close:
			return c
	return {}


# --- scenarios --------------------------------------------------------------------------

func the_data() -> String:
	var boar: Dictionary = defs.get_def("animals", "boar")
	if not bool(boar.get("charges_when_hurt", false)) or not bool(boar.get("at_bay", false)):
		return "the boar should be at_bay and charges_when_hurt"
	if int(boar.hp) + int(boar.strength) <= 21:
		return "the boar should be tougher than 0.48's 8 HP + 13 Strength (%d + %d)" % [boar.hp, boar.strength]
	for kind in ["deer", "rabbit", "wolf"]:
		if bool(defs.get_def("animals", kind).get("charges_when_hurt", false)):
			return "%s shouldn't charge when hurt (prey flees, wolves fight anyway)" % kind
	# Playtest: don't touch range.
	if int(defs.get_def("items", "bow").weapon.range) != 8 or int(defs.get_def("items", "sling").weapon.range) != 6:
		return "the bow's and sling's ranges stay 8 and 6"
	return ""


## Shot from the bow's range, the boar comes at the archer and gores.
func a_hurt_boar_charges_the_archer() -> String:
	# 0.91.1: the first seed whose first arrow hits (a novice's 59%: which seed that is moves with
	# every draw in the world before the shot; a missed boar just runs)
	var w: World
	var t := {}
	for sd in range(11, 23):
		w = _world(7)
		t = _trial(w, "boar", "bow", NOVICE, sd, 7)
		if t.err != "":
			return "attack: %s" % t.err
		if int(t.blows) > int(t.missed) or t.reached:
			break
	if not t.reached:
		return "a boar shot from 7 tiles should charge and reach the archer (closest %d, killed %s after %d blows)" % [t.closest, t.killed, t.blows]
	if not w.events.any(func(ev): return ev.kind == "charged"):
		return "a charge is an event (charged)"
	return _problems(w)


## Anger lasts a minute past the last hurt: someone who stops and runs is let go.
func it_gives_up_on_one_who_runs() -> String:
	var w := _world(7)
	_hunter(w, "bow", NOVICE)
	var pc := w.pc_entity()
	w.rng.seed = 3
	var a = Animals.spawn_at(w, defs, "boar", _tile_at(w, pc.pos, 6))
	a.hp = 30
	a.hp_max = 30
	Commands.apply(w, defs, {"type": "attack", "target": a.id})
	var charged := false
	for i in 12:
		Sim.step(w, defs)
		charged = charged or a.combat.get("charging", false)
		if not pc.combat.is_empty() and pc.combat.has("fought"):
			break
	if not charged:
		return "the boar should be charging after the first arrow (%s)" % [a.combat]
	Commands.apply(w, defs, {"type": "stance", "intent": "flee", "method": "ranged"})
	var let_go := false
	for i in 360:
		Sim.step(w, defs)
		if not a.combat.get("charging", false) or a.combat.is_empty():
			let_go = true
			break
	if not let_go:
		return "a boar should give up its charge on someone who ran from it a while back"
	return _problems(w)


## A boar with nowhere to run turns on whoever is after it. Its charge is switched off for
## this, so only the cornering can bring it on; in the open the same boar runs.
func cornered_it_turns() -> String:
	var bd: Dictionary = defs.get_def("animals", "boar")
	var was: bool = bool(bd.get("charges_when_hurt", false))
	bd["charges_when_hurt"] = false
	var msg := ""
	for walled in [false, true]:
		var w := _world(7)
		_hunter(w, "bow", NOVICE)
		var pc := w.pc_entity()
		var at := _tile_at(w, pc.pos, 4)
		if walled:   # a pocket: water all round the boar but the lane back to the hunter
			for dy in range(-8, 9):
				for dx in range(-8, 9):
					var p: Vector2i = at + Vector2i(dx, dy)
					var lane: bool = p.y == pc.pos.y and p.x >= mini(pc.pos.x, at.x) and p.x <= maxi(pc.pos.x, at.x)
					if not lane and Combat.dist(p, pc.pos) >= 2:
						w.map.set_terrain(p, "stream")
		w.rng.seed = 21
		var a = Animals.spawn_at(w, defs, "boar", at)
		a.hp = 30
		a.hp_max = 30
		Commands.apply(w, defs, {"type": "attack", "target": a.id})
		var reached := false
		for i in 120:
			Sim.step(w, defs)
			if pc.hp < pc.hp_max or int(pc.attributes.strength) < STRENGTH + PAD:
				reached = true
				break
			if a.combat.is_empty() and pc.combat.is_empty():
				break
		if walled and not reached:
			msg = "a cornered boar should turn and gore (at %s, the hunter at %s)" % [a.pos, pc.pos]
		elif not walled and reached:
			msg = "without its charge, a boar in the open should run, not gore"
		if msg == "":
			msg = _problems(w)
		if msg != "":
			break
	bd["charges_when_hurt"] = was
	return msg


## Deer and rabbits run when hurt, and never come at the hunter.
func prey_still_flees() -> String:
	var w := _world(7)
	for animal in ["deer", "rabbit"]:
		for i in 30:
			var t := _trial(w, animal, "sling", NOVICE, 200 + i)
			if t.reached:
				return "a %s struck back (trial %d)" % [animal, i]
			var from := _start_distance(animal, "sling", false, NOVICE)
			if int(t.closest) < from:
				return "a %s came closer to the hunter (%d from %d, trial %d)" % [animal, t.closest, from, i]
	return _problems(w)


## A wolf shot at comes on and fights, as it always did.
func a_wolf_still_fights() -> String:
	var w := _world(7)
	var came := 0
	var reached := 0
	for i in 30:
		var t := _trial(w, "wolf", "sling", NOVICE, 300 + i)
		if int(t.closest) < _start_distance("wolf", "sling"):
			came += 1
		if t.reached:
			reached += 1
	if came < 27 or reached < 5:
		return "a wolf shot at should come on (%d of 30 came closer, %d reached the hunter)" % [came, reached]
	return _problems(w)


## A hunter's eye: half the hunting skill counts with ranged toward a shot at an animal (not at a person).
func hunting_counts_toward_a_shot() -> String:
	var w := _world(7)
	var pc := w.pc_entity()
	_hunter(w, "bow", {"ranged": 0.0, "hunting": 16.0})
	var a = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 5))
	var b_animal := Combat._skill_bonus(defs, pc, "ranged", a)
	var b_none := Combat._skill_bonus(defs, pc, "ranged")
	if b_animal != 2 or b_none != 0:
		return "hunting 16, ranged 0: +2 at an animal, +0 otherwise (%d, %d)" % [b_animal, b_none]
	pc.skills["ranged"] = 8.0
	if Combat._skill_bonus(defs, pc, "ranged", a) != 4 or Combat._skill_bonus(defs, pc, "ranged") != 2:
		return "hunting 16, ranged 8: +4 at an animal, +2 otherwise (%d, %d)" % [Combat._skill_bonus(defs, pc, "ranged", a), Combat._skill_bonus(defs, pc, "ranged")]
	if Combat._skill_bonus(defs, pc, "melee", a) != 0:
		return "hunting adds to a shot, not a blow in hand"
	return ""


# --- attacking someone (0.50.3, playtest: "how do I start a fight with a person?") ----------

func _named(w: World, nm: String):
	for p in w.living_people():
		if p.name == nm:
			return p
	return null


## A peopled world at mid-morning in summer, the player beside Bree in Brackenford, armed with
## a club (Strength padded, so the player outlives any fight), Orrin her housemate three tiles
## off and Hale (of the homestead) four: a housemate and a stranger to see it.
func _village(p_seed: int, weapon := "club") -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	var cal: Dictionary = defs.config.calendar
	w.time = (int(cal.season_days) + 2) * Clock.DAY + 11 * Clock.HOUR + 20 * 60   # (off the hour: News.hour reads what came after its last turn)
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var bree = _named(w, "Bree")
	var pc := w.pc_entity()
	var spot := _open_at(w, Places.area(w, "brackenford").get_center())
	for who in [[bree, spot], [pc, _open_at(w, spot + Vector2i(1, 0))], [_named(w, "Orrin"), _open_at(w, spot + Vector2i(0, 3))], [_named(w, "Hale"), _open_at(w, spot + Vector2i(-4, 0))]]:
		who[0].pos = who[1]
		who[0].action = null
		who[0].tier = 1
	Tiers.update(w, defs)
	_hunter(w, weapon, {"melee": 2.0})
	pc.pos = _open_at(w, spot + Vector2i(1, 0))
	Commands.apply(w, defs, {"type": "stance", "intent": "aggressive", "method": "melee"})
	return w


func _open_at(w: World, at: Vector2i) -> Vector2i:
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := at + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and w.map.walkable(p) and w.structure_at(p) == null \
						and w.living_people().all(func(o): return o.pos != p):
					return p
	return at


## Runs the fight out (at most an hour); true if it ended (nobody left in a fight).
func _fight_out(w: World) -> bool:
	for i in 720:
		Sim.step(w, defs)
		var any := false
		for p in w.living_people():
			if not p.combat.is_empty():
				any = true
		if not any:
			return true
	return false


## Bree attacked in sight of Orrin (her housemate) and Hale: what each thinks, the bond, allies,
## the record, the news, and a fight that ends.
func attacking_a_villager() -> String:
	var joined := false
	for p_seed in [3, 4, 5, 6, 7]:
		var w := _village(p_seed)
		var pc := w.pc_entity()
		var bree = _named(w, "Bree")
		var orrin = _named(w, "Orrin")
		var hale = _named(w, "Hale")
		var Social = load("res://sim/systems/social.gd")
		Social.form(w, "friend", pc.id, bree.id)
		w.opinions[Vector2i(bree.id, pc.id)] = 25.0
		w.opinions[Vector2i(pc.id, bree.id)] = 25.0
		var before := {bree.id: Social.opinion(w, bree.id, pc.id), orrin.id: Social.opinion(w, orrin.id, pc.id), hale.id: Social.opinion(w, hale.id, pc.id)}
		var costs: Dictionary = Combat.assault_costs(w, defs, pc, bree)
		if not bool(costs.unprovoked) or not costs.household.has(orrin) or not costs.witnesses.has(hale) or costs.witnesses.has(orrin):
			return "the sheet's costs: unprovoked, Orrin of her household, Hale watching (%s)" % [costs]
		var err := Commands.apply(w, defs, {"type": "attack", "target": bree.id})
		if err != "":
			return "attack: %s" % err
		var fell: float = before[bree.id] - Social.opinion(w, bree.id, pc.id)
		if fell < Combat.ASSAULT_VICTIM - 0.01:
			return "Bree should think %d less of her attacker (%.1f)" % [Combat.ASSAULT_VICTIM, fell]
		if before[orrin.id] - Social.opinion(w, orrin.id, pc.id) < Combat.ASSAULT_HOUSEHOLD - 0.01:
			return "Orrin, her housemate, should think %d less (%.1f)" % [Combat.ASSAULT_HOUSEHOLD, before[orrin.id] - Social.opinion(w, orrin.id, pc.id)]
		if before[hale.id] - Social.opinion(w, hale.id, pc.id) < Combat.ASSAULT_WITNESS - 0.01:
			return "Hale, who saw it, should think %d less (%.1f)" % [Combat.ASSAULT_WITNESS, before[hale.id] - Social.opinion(w, hale.id, pc.id)]
		if not Social.bonds_between(w, pc.id, bree.id, "friend").is_empty():
			return "the friendship should be tested and end (Bree at %.1f)" % Social.opinion(w, bree.id, pc.id)
		var ev = w.events.filter(func(e): return e.kind == "assaulted")
		if ev.size() != 1 or int(ev[0].who[0]) != pc.id or int(ev[0].who[1]) != bree.id or int(ev[0].data.get("seen", 0)) < 1:
			return "one assaulted event, seen (%s)" % [ev]
		if not w.events.any(func(e): return e.kind == "assaulted"):
			return "the player's assault belongs in the history"
		joined = joined or w.events.any(func(e): return e.kind == "ally_joined" and int(e.data.get("for", -1)) == bree.id)
		if not _fight_out(w):
			return "the fight should end within the hour (seed %d)" % p_seed
		Sim.run(w, defs, Clock.HOUR)
		var heard := false
		for p in w.living_people():
			if p.id != pc.id and p.id != bree.id:
				for it in p.ai.get("news", []):
					heard = heard or (String(it.k) == "assault" and int(it.a) == pc.id)
		if not heard:
			return "word of it should go round (an assault piece)"
		var prob := _problems(w)
		if prob != "":
			return prob
	if not joined:
		return "in five tries someone of hers should have come to Bree's side"
	return ""


## A death leaves kin grudges; a victim who runs ends the fight cleanly; a fight at her own hut
## door leaves the doors and the invariants sound.
func an_assault_that_kills_or_is_fled() -> String:
	var Social = load("res://sim/systems/social.gd")
	var Grudges = load("res://sim/systems/grudges.gd")
	var w := _village(3, "spear")
	var pc := w.pc_entity()
	var bree = _named(w, "Bree")
	var orrin = _named(w, "Orrin")
	Social.form(w, "partner", bree.id, orrin.id)
	bree.hp = 0
	bree.attributes["strength"] = 1
	Commands.apply(w, defs, {"type": "attack", "target": bree.id})
	_fight_out(w)
	if bree.alive:
		return "Bree should have died of the blow"
	if Grudges.between(w, orrin.id, pc.id).is_empty():
		return "her partner should hold her death against the player"
	var prob := _problems(w)
	if prob != "":
		return prob
	# She runs.
	w = _village(4)
	pc = w.pc_entity()
	bree = _named(w, "Bree")
	bree.stance = {"intent": "flee", "method": "melee"}
	Commands.apply(w, defs, {"type": "attack", "target": bree.id})
	if not _fight_out(w):
		return "a fight with someone running away should end"
	prob = _problems(w)
	if prob != "":
		return prob
	# At her own door: Bree in her bed's tile, the player outside beside it.
	w = _village(5)
	pc = w.pc_entity()
	bree = _named(w, "Bree")
	if bree.bed == null:
		return "set-up: Bree should have a bed"
	bree.pos = bree.bed
	var door := Vector2i(-1, -1)
	for s in Combat.STEPS:
		var p: Vector2i = bree.bed + s
		if w.map.walkable(p) and w.structure_at(p) == null:
			door = p
	if door.x < 0:
		for r in range(2, 5):
			for s in Combat.STEPS:
				var p: Vector2i = bree.bed + s * r
				if door.x < 0 and w.map.walkable(p) and w.structure_at(p) == null:
					door = p
	pc.pos = door
	Tiers.update(w, defs)
	Commands.apply(w, defs, {"type": "attack", "target": bree.id})
	if not _fight_out(w):
		return "a fight at her hut should end"
	return _problems(w)


# --- aim (0.54.2) -------------------------------------------------------------------------

## The chance of a shot from the player (the weapon given) at `animal` `d` tiles off.
func _chance(w: World, weapon: String, skills: Dictionary, animal: String, d: int) -> float:
	_hunter(w, weapon, skills)
	_clear_wild(w, null)
	var pc := w.pc_entity()
	var a = Animals.spawn_at(w, defs, animal, _tile_at(w, pc.pos, d))
	var p := Combat.hit_chance(w, defs, pc, a)
	Animals.remove(w, a)
	return p


## The odds: by skill, by distance, by target; the beginner's and the practised hand's numbers.
func hit_chances_by_skill_distance_and_target() -> String:
	var w := _world(7)
	var beg := {"ranged": 0.0, "hunting": 5.0}
	var prac := {"ranged": 10.0, "hunting": 10.0}
	var r6 := _chance(w, "bow", beg, "rabbit", 6)
	var d8 := _chance(w, "bow", beg, "deer", 8)
	if r6 < 0.25 or r6 > 0.42:
		return "a beginner should hit a rabbit 6 tiles off about a third of the time (%.2f)" % r6
	if d8 < 0.4 or d8 > 0.6:
		return "a beginner should hit a deer 8 tiles off about half the time (%.2f)" % d8
	if _chance(w, "bow", prac, "rabbit", 6) < 0.65 or _chance(w, "bow", prac, "deer", 8) < 0.8:
		return "a practised archer should hit most of the time (rabbit at 6 %.2f, deer at 8 %.2f)" % [_chance(w, "bow", prac, "rabbit", 6), _chance(w, "bow", prac, "deer", 8)]
	if _chance(w, "bow", {"ranged": 40.0, "hunting": 40.0}, "rabbit", 8) < Combat.AIM_MOST - 0.001:
		return "a master's shot should be as sure as a shot gets"
	# Distance: point-blank the surest, and each tile further harder.
	var last := 2.0
	for d in [1, 2, 3, 5, 8]:
		var p := _chance(w, "bow", beg, "deer", d)
		if p > last + 1e-9 or (d > Combat.AIM_CLOSE and p > last - 0.01):
			return "further should be harder (deer at %d: %.2f after %.2f)" % [d, p, last]
		last = p
	# The target: rabbit < wolf < deer < boar at one distance.
	var by := []
	for an in ["rabbit", "wolf", "deer", "boar"]:
		by.append(_chance(w, "bow", beg, an, 5))
	for i in range(1, by.size()):
		if by[i] <= by[i - 1]:
			return "small and quick should be harder than big and slow (rabbit, wolf, deer, boar at 5: %s)" % [by]
	# Skill: ranged and hunting both count at an animal; Dexterity a little.
	if _chance(w, "bow", {"ranged": 8.0, "hunting": 0.0}, "deer", 6) <= _chance(w, "bow", {"ranged": 0.0, "hunting": 0.0}, "deer", 6) \
			or _chance(w, "bow", {"ranged": 0.0, "hunting": 8.0}, "deer", 6) <= _chance(w, "bow", {"ranged": 0.0, "hunting": 0.0}, "deer", 6):
		return "ranged and hunting should each make a shot at an animal surer"
	_hunter(w, "bow", beg)
	var pc := w.pc_entity()
	var deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 6))
	var dex := int(pc.attributes.get("dexterity", 10))
	var p10 := Combat.hit_chance(w, defs, pc, deer)
	pc.attributes["dexterity"] = dex + 4
	var p14 := Combat.hit_chance(w, defs, pc, deer)
	pc.attributes["dexterity"] = dex
	if p14 <= p10 or p14 - p10 > 0.1:
		return "Dexterity should help a little (%.2f -> %.2f at +4)" % [p10, p14]
	# A beast coming straight at the shooter is easier: a boar charging.
	var boar = Animals.spawn_at(w, defs, "boar", _tile_at(w, pc.pos, 4))
	var calm := Combat.hit_chance(w, defs, pc, boar)
	boar.combat = {"target": pc.id, "charging": true, "next": w.time}
	var coming := Combat.hit_chance(w, defs, pc, boar)
	boar.combat = {}
	if coming > calm - Combat.AIM_COMING + 0.001 and coming > Combat.AIM_LEAST + 0.001:   # (0.54.2, playtest: head-on and fast is hard to stop)
		return "a charging boar should be harder to hit (%.2f against %.2f)" % [coming, calm]
	# A blow in hand always lands.
	pc.stance = {"intent": "aggressive", "method": "melee"}
	if Combat.hit_chance(w, defs, pc, deer, 1) != 1.0:
		return "a blow in hand should always land"
	# People: one standing is easier than one in a fight, one running harder still; no hunting share at a person.
	var v := _village(3, "bow")
	pc = v.pc_entity()
	_hunter(v, "bow", {"ranged": 0.0, "hunting": 20.0})
	var bree = _named(v, "Bree")
	bree.pos = _open_at(v, pc.pos + Vector2i(5, 0))
	var at := Combat.dist(pc.pos, bree.pos)
	var fighting := Combat.hit_chance(v, defs, pc, bree)
	bree.combat = {"flight": true, "next": v.time}
	var running := Combat.hit_chance(v, defs, pc, bree)
	bree.combat = {}
	var hunting_none := {"ranged": 0.0, "hunting": 0.0}
	pc.skills = hunting_none.duplicate()
	if absf(Combat.hit_chance(v, defs, pc, bree) - fighting) > 1e-9:
		return "hunting should count nothing toward a shot at a person"
	if running >= fighting - 0.05:
		return "someone running should be harder to hit (%.2f against %.2f, %d tiles)" % [running, fighting, at]
	return ""


## Seeded shots, straight through Combat.attack: a beginner misses often, a master rarely, and a
## miss is said (an `attacked` event with `missed`, no damage), teaches, and hurts nothing.
func _shots(w: World, weapon: String, skills: Dictionary, animal: String, d: int, n: int, p_seed: int) -> Dictionary:
	_hunter(w, weapon, skills)
	_clear_wild(w, null)
	var pc := w.pc_entity()
	var a = Animals.spawn_at(w, defs, animal, _tile_at(w, pc.pos, d))
	a.hp = 10000
	a.hp_max = 10000
	w.rng.seed = p_seed
	var out := {"missed": 0, "n": n, "said": 0, "hurt_on_miss": 0, "taught": true}
	var skills0: Dictionary = pc.skills.duplicate()
	for i in n:
		pc.skills = skills0.duplicate()   # (each shot teaches: 300 of them would make the beginner a fair shot)
		for k in [Magic.COOL, Magic.XP, Magic.MODS, Magic.FREE]:
			pc.ai.erase(k)   # 0.82: and each bolt would leave the next gathering (its cooldown: the method gives way), and grow the spell
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		var hp0: int = a.hp
		var skill0 := float(pc.skills.get("magic" if defs.has("spells", weapon) else "ranged", 0.0))
		var n0 := w.events.size()
		var r: Dictionary = Combat.attack(w, defs, pc, a)
		if bool(r.get("missed", false)):
			out.missed += 1
			if a.hp != hp0:
				out.hurt_on_miss += 1
			for k in range(n0, w.events.size()):
				var ev = w.events[k]
				if ev.kind == "attacked" and bool(ev.data.get("missed", false)) and int(ev.data.damage) == 0:
					out.said += 1
			if float(pc.skills.get("magic" if defs.has("spells", weapon) else "ranged", 0.0)) <= skill0:
				out.taught = false
		a.hp = 10000
		a.attributes["strength"] = int(defs.get_def("animals", animal).strength)
		a.combat = {}
	Animals.remove(w, a)
	return out


func a_novice_misses_a_master_rarely() -> String:
	var w := _world(7)
	var nov := _shots(w, "bow", NOVICE, "rabbit", 6, 300, 41)
	var mas := _shots(w, "bow", {"ranged": 30.0, "hunting": 30.0}, "rabbit", 6, 300, 42)
	if float(nov.missed) / nov.n < 0.5 or float(nov.missed) / nov.n > 0.8:
		return "a beginner should miss a rabbit at 6 tiles about two times in three (%d of %d)" % [nov.missed, nov.n]
	if float(mas.missed) / mas.n > 0.1:
		return "a master should rarely miss (%d of %d)" % [mas.missed, mas.n]
	if nov.said != nov.missed or nov.hurt_on_miss > 0:
		return "each miss should be one attacked event with missed and no damage, and hurt nothing (%s)" % [nov]
	if not nov.taught:
		return "a missed shot should still teach ranged"
	return _problems(w)


## A bolt rolls the same way (magic for ranged, Willpower for Dexterity), and a missed one is still paid for.
func bolts_miss_too() -> String:
	var w := _world(7)
	var nov := _shots(w, "firebolt", {"ranged": 0.0, "hunting": 0.0}, "deer", 5, 300, 43)
	var mas := _shots(w, "firebolt", {"ranged": 30.0, "hunting": 0.0}, "deer", 5, 300, 44)
	if float(nov.missed) / nov.n < 0.3 or float(nov.missed) / nov.n > 0.7:
		return "a beginner's firebolt at a deer 5 tiles off should miss about half the time (%d of %d)" % [nov.missed, nov.n]
	if float(mas.missed) / mas.n > 0.1:
		return "a master's bolt should rarely miss (%d of %d)" % [mas.missed, mas.n]
	if not nov.taught or nov.said != nov.missed:
		return "a missed bolt should be said and still teach magic (%s)" % [nov]
	# Distance: the bolt's reach (firebolt 5) is harder than point-blank.
	var far := _chance(w, "firebolt", {"ranged": 4.0, "hunting": 0.0}, "deer", 5)
	var near := _chance(w, "firebolt", {"ranged": 4.0, "hunting": 0.0}, "deer", 2)
	if far >= near - 0.08:
		return "a bolt should be harder from its reach than point-blank (%.2f against %.2f)" % [far, near]
	# Willpower, not Dexterity, steadies a bolt.
	_hunter(w, "firebolt", {"ranged": 4.0})
	var pc := w.pc_entity()
	var deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 4))
	var p0 := Combat.hit_chance(w, defs, pc, deer)
	pc.attributes["dexterity"] = int(pc.attributes.get("dexterity", 10)) + 5
	var pd := Combat.hit_chance(w, defs, pc, deer)
	pc.attributes["willpower"] = int(pc.attributes.get("willpower", 10)) + 5
	var pw := Combat.hit_chance(w, defs, pc, deer)
	if absf(pd - p0) > 1e-9 or pw <= pd:
		return "Willpower should steady a bolt, not Dexterity (%.2f, %.2f, %.2f)" % [p0, pd, pw]
	# A missed bolt is still paid for: its need drained and a cast written.
	var need := String(defs.get_def("spells", "firebolt").cast_cost.need)
	for i in 40:
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		if not deer.alive:   # (0.68: a bolt that hit may have killed it: another to shoot at)
			deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 4))
		deer.combat = {}
		pc.ai.erase(Magic.COOL)   # (0.82: forty bolts in an instant: none still gathering from the last)
		var n0 := w.events.size()
		var r: Dictionary = Combat.attack(w, defs, pc, deer)
		if bool(r.get("missed", false)):
			if float(pc.needs[need]) >= 100.0:
				return "a missed bolt should still drain its %s" % need
			if not w.events.slice(n0).any(func(ev): return ev.kind == "cast"):
				return "a missed bolt was still cast (a cast event)"
			return _problems(w)
	return "in forty bolts at 4 tiles a skill-4 caster should miss at least once"


## A rabbit missed runs from the hunter as one startled does (and isn't hurt).
func a_missed_rabbit_bolts() -> String:
	var w := _world(7)
	for i in 40:
		_hunter(w, "sling", NOVICE)
		_clear_wild(w, null)
		var pc := w.pc_entity()
		w.rng.seed = 900 + i
		var a = Animals.spawn_at(w, defs, "rabbit", _tile_at(w, pc.pos, 5))
		Commands.apply(w, defs, {"type": "attack", "target": a.id})
		var n0 := w.events.size()
		var first = null
		for k in 12:
			Sim.step(w, defs)
			for j in range(n0, w.events.size()):
				if w.events[j].kind == "attacked" and int(w.events[j].who[0]) == pc.id:
					first = w.events[j]
					break
			if first != null:
				break
		if first == null or not bool(first.data.get("missed", false)):
			Combat.leave_combat(w, pc)
			continue
		var at: int = Combat.dist(a.pos, pc.pos)
		if a.hp != a.hp_max:
			return "a missed rabbit shouldn't be hurt"
		var fled := false
		for k in 60:
			Sim.step(w, defs)
			if not a.alive:
				break
			if Combat.dist(a.pos, pc.pos) > at:
				fled = true
				break
		if not fled and a.alive:
			return "a missed rabbit should bolt (it stayed %d tiles off)" % at
		return _problems(w)
	return "in forty first shots a beginner should miss a rabbit at least once"


## The weapon sets the damage only: a longbow's shot is as sure as a bow's and harder.
func the_longbow_changes_damage_not_chance() -> String:
	var w := _world(7)
	for sk in [NOVICE, SKILLED]:
		for an in ["rabbit", "deer", "boar"]:
			for d in [3, 6, 8]:
				var pb := _chance(w, "bow", sk, an, d)
				var pl := _chance(w, "longbow", sk, an, d)
				if absf(pb - pl) > 1e-9:
					return "the longbow should hit as often as the bow (%s at %d: %.2f against %.2f)" % [an, d, pl, pb]
	var bow := _shots(w, "bow", SKILLED, "deer", 4, 200, 51)
	var lb := _shots(w, "longbow", SKILLED, "deer", 4, 200, 51)
	if absf(float(bow.missed) - float(lb.missed)) > 0.0:
		return "the same seeded shots should miss alike with either bow (%d, %d)" % [bow.missed, lb.missed]
	if Combat._avg(String(defs.get_def("items", "longbow").weapon.damage)) <= Combat._avg(String(defs.get_def("items", "bow").weapon.damage)):
		return "the longbow should hit harder than the bow"
	return ""


## Game lets a hunter nearer before it bolts: continuous in the skill, never under a tile or two;
## wolves come on regardless.
func a_hunter_gets_nearer() -> String:
	var w := _world(7)
	var last := 1 << 20
	for h in [0, 5, 10, 20, 40, 100]:
		var r := Animals.startle_reach(defs, 8, {"skills": {"hunting": float(h)}}, true)
		if r > last:
			return "a better hunter shouldn't startle a deer from further (hunting %d: %d)" % [h, r]
		last = r
	if Animals.startle_reach(defs, 8, {"skills": {}}, true) != 8 or Animals.startle_reach(defs, 8, {"skills": {}}, false) != 4:
		return "a non-hunter startles a deer at its sight walking and half of it standing, as before"
	if Animals.startle_reach(defs, 8, {"skills": {"hunting": 100.0}}, true) > 4:
		return "a master hunter should get within half a deer's sight"
	for sight in [3, 5, 8]:
		if Animals.startle_reach(defs, sight, {"skills": {"hunting": 100.0}}, true) < Animals.STARTLE_LEAST_TILES \
				or Animals.startle_reach(defs, sight, {"skills": {"hunting": 100.0}}, false) < 1:
			return "never under %d tiles walking or 1 standing (sight %d)" % [Animals.STARTLE_LEAST_TILES, sight]
	# Live: a deer six tiles from someone walking bolts from a beginner, not from a master.
	for h in [0.0, 30.0]:
		_hunter(w, "bow", {"ranged": 0.0, "hunting": h})
		_clear_wild(w, null)
		var pc := w.pc_entity()
		var deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 6))
		pc.action = {"type": "walk", "path": [], "progress": 0}
		var near = Animals._nearest_person(w, deer, int(defs.get_def("animals", "deer").sight), true, defs)
		pc.action = null
		if (near != null) != (h == 0.0):
			return "a deer six tiles off should bolt from a walking beginner and not from a master (hunting %d: %s)" % [h, near != null]
	# A hungry wolf still comes for a master hunter as for anyone (hunters of people aren't startled).
	for h in [0.0, 30.0]:
		_hunter(w, "sling", {"ranged": 0.0, "hunting": h})
		_clear_wild(w, null)
		var pc := w.pc_entity()
		w.rng.seed = 77
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 8))
		wolf.needs["food"] = 20.0
		var came := false
		for i in 60:
			Sim.step(w, defs)
			if int(wolf.combat.get("target", -1)) == pc.id:
				came = true
				break
		Combat.leave_combat(w, pc)
		_clear_wild(w, null)
		if not came:
			return "a hungry wolf should come for a hunter whatever their hunting (hunting %d)" % h
	return _problems(w)


## The statistics: 200 trials a cell, seeded through world.rng (0.54.2: the new cells, rabbits,
## the longbow and the firebolt, 100).
func the_trials() -> String:
	var rows := _table(200, false, [], 100)
	_print_table(rows)
	for c in rows:
		if c.has("err"):
			return "%s %s %s: %s" % [c.animal, c.weapon, c.who, c.err]
		if not (c.problems as Array).is_empty():
			return "%s %s %s: invariants %s" % [c.animal, c.weapon, c.who, c.problems]
	var nb := _row(rows, "boar", "bow", "novice")
	if nb.two > 0:
		return "a novice archer should never drop a boar in two shots (%d of %d)" % [nb.two, nb.n]
	if float(nb.reached) / nb.n < 0.6:
		return "a novice archer's boar should mostly reach them (%d of %d)" % [nb.reached, nb.n]
	if float(nb.hurt) / nb.n < 0.4:
		return "a novice archer should often be hurt by a boar (%d of %d)" % [nb.hurt, nb.n]
	if float(nb.died) / nb.n > 0.35:   # (0.54.2, the player on his boar: a charging boar is hard to stop; was 0.25)
		return "a boar should be a risk, not a death sentence, for a novice archer (%d of %d died)" % [nb.died, nb.n]
	var nc := _row(rows, "boar", "bow", "novice", true)   # the player's hunt: a novice archer from four tiles
	# 0.66 (the Arena release: a shot every 40 s, a boar's charge 2.5 tiles a round): from four tiles a
	# beginner gets a shot before the gore and the boar mostly gets away hurt; it was "still mostly
	# die" (>= 50%; 0.54.2 measured 75%), now 29% (and the hunter dies 15%, was 25%).
	# 0.67.1 (playtest: "I still one-shot boars... a big, tough beast; it should take several good
	# blows"): HP 12 -> 20. A beginner now brings one down seldom (measured 12%, and dies 28%): 8%.
	if float(nc.reached) / nc.n < 0.9 or float(nc.died) / nc.n > 0.4 or float(nc.kills) / nc.n < 0.08:
		return "from four tiles a novice archer's boar should nearly always reach them, kill them now and then, and die often enough (%d reached, %d died, %d killed of %d)" % [nc.reached, nc.died, nc.kills, nc.n]
	var sb := _row(rows, "boar", "bow", "skilled")
	# 0.66: "better" by the damage taken, not how many are touched at all: every boar a practised archer
	# hits charges them (all 200 now), where a beginner's misses leave some boars never coming (189).
	# 0.67.1: the boar's HP 20: a practised archer kills it 73% (was 83%): "mostly" is 65%
	if float(sb.kills) / sb.n < 0.65 or float(sb.taken) > float(nb.taken) or sb.died > nb.died or float(sb.died) / sb.n > 0.04:
		return "a skilled archer should mostly kill a boar and come off better than a novice (%s vs %s)" % [sb, nb]
	for weapon in ["bow", "sling"]:
		for who in ["novice", "skilled"]:
			var d := _row(rows, "deer", weapon, who)
			if d.reached > 0:
				return "a deer fought back (%s %s)" % [weapon, who]
			# 0.54.2: 4.5 -> 6: a beginner now misses a third of the shots even from four tiles, and a
			# deer takes about three hits from a bow (measured 4.3-4.6 shots a kill there)
			# 0.99 (wounded_game_slow): a novice's deer used to get away nearly every time (0-4% kills,
			# measured with the slowing off); slowed by its wounds it is now brought down 24-65% of the time,
			# at 6.6-6.8 shots, the long chases that once ended in escape: 7.5 for novices, 6 still for the skilled
			if d.kills > 0 and float(d.shots) / d.kills > (7.5 if who == "novice" else 6.0):
				return "a deer should take a few shots, not %.1f (%s %s)" % [float(d.shots) / d.kills, weapon, who]
	# 0.54.2: shots miss. A beginner no longer drops every rabbit with the first arrow (0.54.1: 98%
	# in two shots or fewer), a practised hunter still does; the hit rate is what hit_chance says.
	for weapon in ["bow", "longbow", "sling"]:
		var nr := _row(rows, "rabbit", weapon, "novice")
		var sr := _row(rows, "rabbit", weapon, "skilled")
		if float(nr.two) / nr.n > 0.6 or float(nr.kills) / nr.n > 0.85:
			return "a beginner should often miss a rabbit with a %s (%d of %d in two shots, %d killed)" % [weapon, nr.two, nr.n, nr.kills]
		if float(nr.missed) / maxf(1.0, nr.all_shots) < 0.4:
			return "a beginner should miss a rabbit more often than not, near enough (%d of %d shots with a %s)" % [nr.missed, nr.all_shots, weapon]
		# 0.91.1: everyone walks four ways, so a missed rabbit bolting straight off is out of a sling's
		# six tiles before the next stone (it ran the corner at sqrt(2) the step): the practised kill
		# is the first shot's (the sling's 88%), where it was 95%+ with a second
		if float(sr.kills) / sr.n < 0.85 or float(sr.missed) / maxf(1.0, sr.all_shots) > 0.2:
			return "a practised hunter should mostly hit and kill a rabbit (%s: %d killed, %d of %d missed)" % [weapon, sr.kills, sr.missed, sr.all_shots]
	var nf := _row(rows, "rabbit", "firebolt", "novice")
	if float(nf.kills) / nf.n > 0.6:
		return "a beginner's firebolt should miss a rabbit often (%d of %d killed; 0.54.1: 73%%)" % [nf.kills, nf.n]
	# 0.66: from four tiles (a bolt every 40 s: from the edge of its startling, 5, a deer hit once is out
	# of a bolt's reach before the next; there 16%, from four 80%)
	# 0.82 (Magic Expansion: each spell its own cooldown, firebolt 8 rounds, "so Firebolt can't be
	# spammed"): the second bolt comes 80 s after the first, not 40, and a deer hit once is long out of
	# reach by then; a lone firebolt takes a deer only when the first bolt drops it (measured 16%, was
	# 80%). Still now and then, never as a rule: 10%
	var sf := _row(rows, "deer", "firebolt", "skilled", true)
	if float(sf.kills) / sf.n < 0.1:
		return "a practised caster should still take a deer with bolts now and then (%d of %d)" % [sf.kills, sf.n]
	# A hunter gets nearer before the game bolts, so the practised shot is the close one.
	for an in ["deer", "rabbit"]:
		if int(_row(rows, an, "bow", "skilled").dist) >= int(_row(rows, an, "bow", "novice").dist):
			return "a practised hunter should shoot a %s from nearer than a beginner" % an
	return ""


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]
