extends SceneTree
## 0.66 (the Arena release; playtest: fights are too short for fighting together and nerve to
## matter, and ranged mows everyone down): how long fights last, in rounds, over a set of
## scripted fights. Only World, Combat, Animals and the duel library, so it runs on an older
## tree too for the before-and-after (copy it into that tree's tools/).
##   godot --headless --path game --script res://tools/fight_len066.gd [-- --seeds 40]
## Each row: fights, mean rounds from the first blow to the last fighter out, mean blows and
## shots, shots loosed before the first blow in hand, deaths each side, morale breaks, and the
## share of fights that ended with someone broken and running rather than a side wiped out.
## `-- --strike 40 --shot 40 --charge 2 --beast 5 --flee 1.5`, `--first_loss 1`, `--no_hp 1`,
## `--let_go 1` try numbers and switches over the data's; `--only bandits3,boar8` some rows;
## `--trace bandits3 --seed 7003` one fight round by round.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const PLAIN := ["steady", "curious"]
const LIMIT_SECONDS := 1800

var defs: Defs
var trace := false


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for kind in defs.ids("animals"):
		defs.get_def("animals", kind).get("livestock", {}).erase("feral")
	var args := Args.parse()
	var seeds := int(args.get("seeds", "40"))
	# (-- --strike 40 --shot 50 --charge 2 --beast 5: try numbers over the data's)
	for pair in [["strike", "strike_seconds"], ["shot", "shot_seconds"], ["charge", "charge_mult"], ["beast", "beast_charge_mult"], ["flee", "flee_mult"]]:
		if args.has(pair[0]):
			defs.config.combat[pair[1]] = float(args[pair[0]]) if pair[0] in ["charge", "beast", "flee"] else int(args[pair[0]])
	if args.has("no_hp"):
		defs.config.combat["morale_at_no_hp"] = String(args.no_hp) == "1"
	if args.has("let_go"):
		defs.config.combat["let_the_broken_go"] = String(args.let_go) == "1"
	if args.has("first_loss"):
		defs.config.combat["morale_first_loss"] = String(args.first_loss) == "1"
	var only: Array = String(args.get("only", "")).split(",", false)
	if args.has("trace"):   # (-- --trace bandits3 --seed 7003: one fight's blows, breaks and deaths, with where everyone stood)
		trace = true
		call(String(args.trace), int(args.get("seed", "7000")))
		quit(0)
		return
	print("strike_seconds %s, shot_seconds %s, charge_mult %s, beast_charge_mult %s, round %ss" % [defs.config.combat.get("strike_seconds", "-"), defs.config.combat.get("shot_seconds", "-"),
			defs.config.combat.get("charge_mult", "-"), defs.config.combat.get("beast_charge_mult", "-"), defs.config.combat.round_seconds])
	print("%-12s %5s %7s %6s %6s %8s %8s %8s %7s %7s" % ["fight", "n", "rounds", "blows", "shots", "pre-hand", "dead A", "dead B", "broke", "ended"])
	for name in ["bandits3", "archers3", "house4", "wolves3", "boar8", "bow_v_spear"]:
		if not only.is_empty() and not name in only:
			continue
		var acc := {"n": 0, "rounds": 0.0, "blows": 0, "shots": 0, "pre": 0, "dead_a": 0, "dead_b": 0, "broke": 0, "ended": 0}
		for s in seeds:
			var r: Dictionary = call(name, 7000 + s)
			acc.n += 1
			acc.rounds += float(r.rounds)
			acc.blows += int(r.blows)
			acc.shots += int(r.shots)
			acc.pre += int(r.pre)
			acc.dead_a += int(r.dead_a)
			acc.dead_b += int(r.dead_b)
			acc.broke += int(r.broke)
			acc.ended += 1 if r.by_morale else 0
		var n := float(acc.n)
		print("%-12s %5d %7.1f %6.1f %6.1f %8.2f %8.2f %8.2f %7.2f %6d%%" % [name, acc.n, acc.rounds / n, acc.blows / n, acc.shots / n,
				acc.pre / n, acc.dead_a / n, acc.dead_b / n, acc.broke / n, int(round(100.0 * acc.ended / n))])
	quit(0)


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
	return e


## Runs ten seconds at a time until nobody of `all` is fighting (or LIMIT_SECONDS): the numbers.
func _measure(w: World, side_a: Array, side_b: Array) -> Dictionary:
	var all := side_a + side_b
	var ids := {}
	for x in all:
		ids[x.id] = true
	var n0 := w.events.size()
	var first := -1
	var last := w.time
	var t := 0
	while t < LIMIT_SECONDS:
		Sim.run(w, defs, 10)
		t += 10
		for x in all:
			if x.kind == "person" and x.alive:
				for nd in defs.ids("needs"):
					x.needs[nd] = 100.0
		var fighting := false
		for x in all:
			if x.alive and not x.combat.is_empty():
				fighting = true
		if trace:
			var line := PackedStringArray()
			for x in all:
				line.append("%s%s %s hp%d s%d %s" % [x.name.left(5), "" if x.alive else "+", x.pos, x.hp, int(x.attributes.get("strength", 0)),
						",".join(x.combat.keys().filter(func(k): return k in ["panic", "flight", "hold", "pressing", "target"]))])
			print("t%4d  %s" % [t, " | ".join(line)])
		if fighting:
			last = w.time
		else:
			break
	var out := {"blows": 0, "shots": 0, "pre": 0, "broke": 0, "dead_a": 0, "dead_b": 0, "rounds": 0.0, "by_morale": false}
	var hand := false
	for k in range(n0, w.events.size()):
		var ev = w.events[k]
		if trace and ev.kind in ["morale_broke", "rallied", "killed", "fled", "attacked", "fight_over"]:
			print("  %d %s %s %s" % [int(ev.t) - (w.time - t), ev.kind, ev.who, {"d": ev.data.get("damage"), "m": ev.data.get("method")} if ev.kind == "attacked" else ""])
		if ev.who.is_empty() or not ids.has(int(ev.who[0])):
			continue
		if ev.kind == "attacked":
			if first < 0:
				first = int(ev.t) if ev.has("t") else w.time
			out.blows += 1
			var shot: bool = String(ev.data.get("method", "melee")) in ["ranged", "magic"]
			out.shots += 1 if shot else 0
			if not shot:
				hand = true
			elif not hand:
				out.pre += 1
		elif ev.kind == "morale_broke":
			out.broke += 1
	for x in side_a:
		out.dead_a += 0 if x.alive else 1
	for x in side_b:
		out.dead_b += 0 if x.alive else 1
	if first >= 0:
		out.rounds = float(last - first) / float(defs.config.combat.round_seconds)
	# Over by nerve: both sides still have someone standing (one broke and ran, or both drew off).
	out.by_morale = out.dead_a < side_a.size() and out.dead_b < side_b.size()
	return out


func _at(w: World) -> Vector2i:
	return Duel.wild_tile(w, w.pc_entity().pos, 14, 8)


## A household of three (Protect spear and shield, Aggressive axe, Defensive bow) against a band
## of three melee raiders (spear, spear, club) six tiles off.
func bandits3(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var hs := [_person(w, "Ash", at, ["spear", "shield"], "protect", "melee"), _person(w, "Birch", at + Vector2i(0, 1), ["axe"], "aggressive", "melee"),
			_person(w, "Cole", at + Vector2i(-1, 0), ["bow"], "defensive", "ranged")]
	var bs := []
	for i in 3:
		bs.append(_person(w, "Band%d" % i, at + Vector2i(6, i - 1), [["spear"], ["spear"], ["club"]][i], "aggressive", "melee", true))
	for i in 3:
		Combat.engage(w, defs, bs[i], hs[i])
	return _measure(w, hs, bs)


## The same household against a band with two bows and a spear, seven tiles off.
func archers3(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var hs := [_person(w, "Ash", at, ["spear", "shield"], "protect", "melee"), _person(w, "Birch", at + Vector2i(0, 1), ["axe"], "aggressive", "melee"),
			_person(w, "Cole", at + Vector2i(-1, 0), ["bow"], "defensive", "ranged")]
	var bs := [_person(w, "Band0", at + Vector2i(7, -1), ["bow"], "aggressive", "ranged", true), _person(w, "Band1", at + Vector2i(7, 0), ["bow"], "aggressive", "ranged", true),
			_person(w, "Band2", at + Vector2i(7, 1), ["spear"], "aggressive", "melee", true)]
	for i in 3:
		Combat.engage(w, defs, bs[i], hs[i])
	return _measure(w, hs, bs)


## check_team044's: a household of four with 0.42's kit against a band of three, four tiles off.
func house4(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var kits := [[["spear", "shield"], "protect", "melee"], [["axe"], "aggressive", "melee"], [["bow"], "defensive", "ranged"], [["club", "shield"], "defensive", "melee"]]
	var hs := []
	for i in 4:
		hs.append(_person(w, "House%d" % i, at + Vector2i(0, i - 1), kits[i][0], kits[i][1], kits[i][2]))
	var bs := []
	for i in 3:
		bs.append(_person(w, "Band%d" % i, at + Vector2i(4, i - 1), [["spear"], ["spear"], ["club"]][i], "aggressive", "melee", true))
	for i in 3:
		Combat.engage(w, defs, bs[i], hs[i])
	return _measure(w, hs, bs)


## Three hungry wolves come at two villagers (spear and shield, bow), six tiles off.
func wolves3(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var hs := [_person(w, "Ash", at, ["spear", "shield"], "defensive", "melee"), _person(w, "Cole", at + Vector2i(-1, 0), ["bow"], "defensive", "ranged")]
	var ws := []
	for i in 3:
		var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(6, i - 1))
		wolf.needs["food"] = 20.0
		wolf.hostile = true
		ws.append(wolf)
	for i in 3:
		Combat.engage(w, defs, ws[i], hs[i % 2])
	return _measure(w, hs, ws)


## A practised archer (ranged 8, hunting 8) looses at a boar eight tiles off: shots before it is
## on them ("pre-hand": the boar's gore counts as the first blow in hand).
func boar8(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var h = _person(w, "Hunter", at, ["bow"], "aggressive", "ranged")
	h.skills["ranged"] = 8.0
	h.skills["hunting"] = 8.0
	var boar = Animals.spawn_at(w, defs, "boar", at + Vector2i(8, 0))
	Combat.engage(w, defs, h, boar)
	return _measure(w, [h], [boar])


## A Defensive archer against an Aggressive spearman coming from eight tiles.
func bow_v_spear(p_seed: int) -> Dictionary:
	var w := Duel.world(defs, p_seed)
	var at := _at(w)
	var a = _person(w, "Archer", at, ["bow"], "defensive", "ranged")
	var b = _person(w, "Spear", at + Vector2i(8, 0), ["spear"], "aggressive", "melee", true)
	Combat.engage(w, defs, b, a)
	return _measure(w, [a], [b])
