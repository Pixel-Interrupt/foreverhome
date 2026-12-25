extends SceneTree
## 0.56: one blow a strike, one method a round (the player, playing 0.55.0 as Yara, Aggressive ·
## Magic, a longbow and an axe in the pack: "I suspect the magic stance fires both Firebolt and
## my longbow at the same time, which would explain why I murder everything so easily").
##
## Every fight here is run tick by tick and every blow is recorded with its game time (the
## `attacked` events: a cleave's carried-on half is the same blow and isn't counted). It fails
## if anyone strikes twice inside combat.strike_seconds, twice in one round, or with two methods
## in one round; or if a bolt is paid for (`cast` of a combat spell) anywhere but in a blow.
## The paths: Combat's own rounds alone (`_blow`), with friends about (team.gd's `_blow`s),
## the player's taps on targets mid-fight (`attack`, `cast firebolt`), fight casts (ward, calm),
## the fall from a spent bolt to the bow and from the bow to the axe at arm's length, a fight
## ended and a new one begun (the arm is not rested by it), and the player's own fight from his
## world when it is on this machine.
## tests/test_stance056.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")

## The player's world at day 130 (0.55.0); its last fight, against the Greyfell band, is read when present.
const PLAYTEST := "user://playtest/world3.json"
const PLAYTEST_FIGHT := [9075240, 9075950]
const PAD := 200   # HP and Strength for the fighters under test: they see the fight out

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_clock", "playtest_own_fight", "the_player_warm_enough_for_every_bolt", "the_player_running_low",
			"a_villager_warm_enough", "a_villager_running_low", "with_friends_about", "the_players_taps",
			"a_warding_caster", "a_new_fight_waits_for_the_arm", "a_new_hunt_waits_for_the_arm"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- the audit -----------------------------------------------------------------------------

## Every blow in `events` by each of `ids` (all attackers when empty), checked: no two inside
## strike_seconds, none twice a round, no two methods a round; every bolt paid for is a blow.
## {why: "" or the first fault, lines: [evidence per fighter], blows: {id: [[t, method, what]]}}.
func _audit(events: Array, ids: Array, strike: int, round_s: int, names := {}) -> Dictionary:
	var blows := {}
	var bolts := {}
	for ev in events:
		var who: Array = ev.get("who", [])
		if who.is_empty():
			continue
		var a := int(who[0])
		if not ids.is_empty() and not a in ids:
			continue
		var d: Dictionary = ev.get("data", {})
		# (0.82: a modifier's burn is recorded as its setter's `attacked`, a round at a time after the
		# bolt: the bolt's after-effect, not a blow of theirs)
		# (0.95: a riposte is a free blow after a parry, outside the cadence)
		if String(ev.kind) == "attacked" and not bool(d.get("cleave", false)) and not bool(d.get("burn", false)) and not bool(d.get("riposte", false)):
			var what := String(d.get("spell", "")) if String(d.get("spell", "")) != "" else String(d.get("item", "hand"))
			if not blows.has(a):
				blows[a] = []
			blows[a].append([int(ev.t), String(d.get("method", "")), what])
		elif String(ev.kind) == "cast" and String(d.get("kind", "")) == "combat":
			if not bolts.has(a):
				bolts[a] = []
			bolts[a].append(int(ev.t))
	var why := ""
	var lines := []
	var keys := blows.keys()
	keys.sort()
	for a in keys:
		var list: Array = blows[a]
		list.sort_custom(func(x, y): return x[0] < y[0])
		var per_round := {}
		var most := 0
		var least_gap := 1 << 30
		var by_what := {}
		for i in list.size():
			var b: Array = list[i]
			by_what[b[2]] = int(by_what.get(b[2], 0)) + 1
			var r := int(b[0]) / round_s
			if not per_round.has(r):
				per_round[r] = []
			per_round[r].append(b)
			most = maxi(most, per_round[r].size())
			if i > 0:
				var gap := int(b[0]) - int(list[i - 1][0])
				least_gap = mini(least_gap, gap)
				if gap < strike and why == "":
					why = "%s struck at %d (%s %s) and again %d s later at %d (%s %s): a blow is every %d s" % [
							names.get(a, str(a)), list[i - 1][0], list[i - 1][1], list[i - 1][2], gap, b[0], b[1], b[2], strike]
		for r in per_round:
			var methods := {}
			for b in per_round[r]:
				methods[b[1]] = true
			if (per_round[r].size() > 1 or methods.size() > 1) and why == "":
				why = "%s struck %d times in the round from %d (%s)" % [names.get(a, str(a)), per_round[r].size(), r * round_s, per_round[r]]
		for t in bolts.get(a, []):
			if not list.any(func(b): return int(b[0]) == int(t) and String(b[1]) == "magic") and why == "":
				why = "%s paid for a bolt at %d with no blow thrown then: a bolt outside a blow" % [names.get(a, str(a)), t]
		var span: int = int(list[-1][0]) - int(list[0][0])
		lines.append("%s: %d blows over %d rounds (%s), at most %d a round, the least gap %s s" % [names.get(a, str(a)), list.size(),
				span / round_s + 1, ", ".join(by_what.keys().map(func(k): return "%s %d" % [k, by_what[k]])), most,
				str(least_gap) if list.size() > 1 else "-"])
	return {"why": why, "lines": lines, "blows": blows}


func _strike() -> int:
	return Combat.strike_seconds(defs)


func _round_s() -> int:
	return int(defs.config.combat.round_seconds)


func _say(lines: Array) -> void:
	for l in lines:
		print("  " + l)


# --- set-ups --------------------------------------------------------------------------------

## A world without villagers, a clear stretch of wild ground.
func _arena(p_seed: int) -> Array:
	var w := Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 6)
	return [w, at]


func _give(w: World, e, items: Array) -> void:
	for it in items:
		Inventory.add(e.inventory, String(it), 1)
		w.ledger_change(String(it), 1)


func _strip(w: World, e) -> void:
	for s in e.inventory:
		w.ledger_change(s.item, -int(s.qty))
	e.inventory = []


## Yara's kit: firebolt known, Aggressive · Magic, a longbow and an axe; seen through the fight.
func _caster(w: World, e, at: Vector2i, intent := "aggressive") -> void:
	_strip(w, e)
	_give(w, e, ["longbow", "axe"])
	Magic.learn(w, defs, e, "firebolt")
	e.pos = at
	e.bed = null
	e.action = null
	e.combat = {}
	e.stance = {"intent": intent, "method": "magic"}
	e.hp_max = PAD
	e.hp = PAD
	e.attributes["strength"] = PAD
	e.attributes["willpower"] = 30   # no panic: the fight is seen out
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


## A band: `n` hostile people with clubs, Aggressive (they come on), tough enough to last.
func _band(w: World, at: Vector2i, n: int, gap: int, kit := ["club"]) -> Array:
	var out := []
	for i in n:
		var b = Duel.person(w, defs, "Band%d" % i, at + Vector2i(gap + (i % 3), i - n / 2), kit, "aggressive", "melee")
		b.hostile = true
		b.hp_max = 24
		b.hp = 24
		b.attributes["willpower"] = 30
		out.append(b)
	return out


## Tick by tick until nobody is fighting or `minutes` pass. `warm`: the casters' warmth is kept
## full (every bolt payable); else only their other needs are, and warmth runs down by the bolts.
## `each`: called every tick (the player's taps).
func _fight(w: World, minutes: int, casters: Array, warm: bool, each := Callable()) -> void:
	var end: int = w.time + minutes * 60
	while w.time < end:
		Sim.step(w, defs)
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind != "person" or not o.alive:
				continue
			for n in defs.ids("needs"):
				if n == "warmth" and o in casters and not warm:
					continue
				o.needs[n] = 100.0
		if each.is_valid():
			each.call()
		var fighting := false
		for id in w.entity_ids():
			if w.entities[id].alive and not w.entities[id].combat.is_empty():
				fighting = true
				break
		if not fighting:
			return


func _names(w: World) -> Dictionary:
	var out := {}
	for id in w.entity_ids():
		out[id] = String(w.entities[id].name)
	return out


func _methods(res: Dictionary, id: int) -> Dictionary:
	var out := {}
	for b in res.blows.get(id, []):
		out[String(b[1])] = int(out.get(String(b[1]), 0)) + 1
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


# --- scenarios ------------------------------------------------------------------------------

func the_clock() -> String:
	if _strike() < _round_s():
		return "a blow is no more often than a round (strike %d, round %d)" % [_strike(), _round_s()]
	print("  a round is %d s, a blow every %d s: at most one blow in any %d s, one action a round" % [_round_s(), _strike(), _strike()])
	return ""


## The player's world, read as data: every blow of the Greyfell fight with its time.
const RECORDED_STRIKE := 20   # combat.strike_seconds when the player's Greyfell fight was fought (0.43-0.65)

func playtest_own_fight() -> String:
	if not FileAccess.file_exists(PLAYTEST):
		print("  (the player's world isn't on this machine: skipped)")
		return ""
	var d = JSON.parse_string(FileAccess.get_file_as_string(PLAYTEST))
	if not d is Dictionary:
		return "couldn't read %s" % PLAYTEST
	var evs: Array = d.events.filter(func(e): return int(e.t) >= int(PLAYTEST_FIGHT[0]) and int(e.t) <= int(PLAYTEST_FIGHT[1]))
	var names := {}
	for e in d.entities:
		names[int(e.id)] = String(e.name)
	# 0.66: the record was fought at its build's cadence (a blow every 20 s); today's is slower, so the
	# record is held to the one it was fought at, not to the data's now.
	var res := _audit(evs, [], RECORDED_STRIKE, _round_s(), names)
	_say(res.lines)
	var yara: Array = res.blows.get(int(d.pc), [])
	if yara.is_empty():
		return "Yara's blows should be in the record"
	var order := PackedStringArray()
	for b in yara:
		if order.is_empty() or order[-1] != String(b[2]):
			order.append(String(b[2]))
	print("  Yara, in order: %s (times %s)" % [" -> ".join(order), ", ".join(yara.map(func(b): return str(int(b[0]) - int(yara[0][0])))) ])
	return res.why


func _player_case(p_seed: int, warm: bool) -> Array:
	var s := _arena(p_seed)
	var w: World = s[0]
	var at: Vector2i = s[1]
	var pc := w.pc_entity()
	_caster(w, pc, at)
	if not warm:
		pc.needs["warmth"] = 100.0   # some bolts' worth before the stance stops short of freezing (Magic.survivable): two at 25 a bolt, five at 15
	var band := _band(w, at, 4, 6)
	Combat.engage(w, defs, pc, band[0])
	for b in band:
		Combat.engage(w, defs, b, pc)
	_fight(w, 30, [pc], warm)
	return [w, pc, band]


func the_player_warm_enough_for_every_bolt() -> String:
	var why := ""
	for p_seed in [3, 4, 5]:
		var s := _player_case(p_seed, true)
		var w: World = s[0]
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		var m := _methods(res, w.pc)
		if int(m.get("magic", 0)) < 6:
			return "warm the whole fight, the player should throw bolt after bolt: %s" % [m]
		why = res.why if why == "" else why
		if why != "":
			return why
		var p := _problems(w)
		if p != "":
			return p
	return why


func the_player_running_low() -> String:
	# 0.68: as many bolts as the stance allows from full warmth, from the data: a cast leaves a
	# second's price above the deadly line (Magic.survivable), so n while 100 - (n + 2) x price is
	# above it: two at 0.42's price of 25, five at 15.
	var price := float(Magic.costs(defs, "firebolt")[0].drain)
	var most := maxi(1, int(ceil((100.0 - Magic.deadly_floor(defs.get_def("needs", "warmth"))) / price - 2.0 - 1e-9)))
	for p_seed in [6, 7, 8]:
		var s := _player_case(p_seed, false)
		var w: World = s[0]
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		var m := _methods(res, w.pc)
		if int(m.get("magic", 0)) < 1 or int(m.get("magic", 0)) > most or int(m.get("ranged", 0)) < 1:
			return "from full warmth: %d bolts at most (%.0f warmth a bolt), then the longbow (%s)" % [most, price, m]
		var mine: Array = res.blows.get(w.pc, [])
		var last_bolt := -1
		var first_bolt := -1
		for b in mine:
			if String(b[1]) == "magic":
				last_bolt = int(b[0])
				if first_bolt < 0:
					first_bolt = int(b[0])
		var gather := Magic.cooldown(defs, "firebolt") * _round_s()
		var prev_bolt := -1
		for b in mine:
			# 0.58 (the lead, the player's raid): the bow may come first, at a foe past the bolt's reach;
			# between the first bolt and the last it would be a bolt not thrown that could have been.
			# 0.82: unless the bolt was still gathering (its cooldown from the last): the stance falls
			# back to the bow then by design (Combat._gives_way "cooling"), and comes back to the bolt
			if String(b[1]) == "magic":
				prev_bolt = int(b[0])
			elif String(b[1]) == "ranged" and int(b[0]) < last_bolt and int(b[0]) > first_bolt and int(b[0]) - prev_bolt >= gather:
				return "the bow comes after the bolts are spent, not between them (but while it gathers): %s" % [mine]
		if res.why != "":
			return res.why
		# The switches say why, step by step (0.56: drawing the axe at arm's length was said
		# "Too spent for a bolt", as was taking up the bow again once clear).
		var said := _switches(w, w.pc)
		if p_seed == 6:
			print("  the switches: %s" % ", ".join(said.map(func(x): return "%s->%s (%s)" % x)))
		for x in said:
			var want := {"magic>ranged": "spent", "ranged>melee": "pressed", "magic>melee": "pressed", "melee>ranged": "clear", "melee>magic": "clear", "ranged>magic": "clear"}
			var k := "%s>%s" % [x[0], x[1]]
			if k == "magic>ranged" and String(x[2]) == "beyond":
				continue   # 0.58: the foe past the bolt's reach, within the bow's
			if String(x[0]) == "magic" and String(x[2]) == "cooling":
				continue   # 0.82: the bolt still gathering (its cooldown): the bow or the axe till it's ready
			if want.has(k) and String(want[k]) != String(x[2]):
				return "%s to %s should be said as %s, not %s" % [x[0], x[1], want[k], x[2]]
		var p := _problems(w)
		if p != "":
			return p
	return ""


func _switches(w: World, id: int) -> Array:
	var out := []
	for ev in w.events:
		if String(ev.kind) == "took_up" and int(ev.who[0]) == id:
			out.append([String(ev.data.get("from", "")), String(ev.data.get("method", "")), String(ev.data.get("why", ""))])
	return out


func _villager_case(p_seed: int, warm: bool) -> Array:
	var s := _arena(p_seed)
	var w: World = s[0]
	var at: Vector2i = s[1]
	w.pc_entity().pos = at + Vector2i(-30, 0)   # the player looks on from out of it
	var v = Duel.person(w, defs, "Caster", at, [], "aggressive", "magic")
	_caster(w, v, at)
	if not warm:
		v.needs["warmth"] = 100.0   # a villager stops at the weak stage: one or two bolts
	var band := _band(w, at, 4, 6)
	for b in band:
		Combat.engage(w, defs, b, v)
	_fight(w, 30, [v], warm)
	return [w, v, band]


func a_villager_warm_enough() -> String:
	for p_seed in [11, 12]:
		var s := _villager_case(p_seed, true)
		var w: World = s[0]
		var v = s[1]
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		if int(_methods(res, v.id).get("magic", 0)) < 6:
			return "warm the whole fight, the villager throws bolt after bolt: %s" % [_methods(res, v.id)]
		if res.why != "":
			return res.why
	return ""


func a_villager_running_low() -> String:
	for p_seed in [13, 14]:
		var s := _villager_case(p_seed, false)
		var w: World = s[0]
		var v = s[1]
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		var m := _methods(res, v.id)
		if int(m.get("magic", 0)) < 1 or int(m.get("ranged", 0)) + int(m.get("melee", 0)) < 1:
			return "a bolt or two, then the bow or the axe: %s" % [m]
		if res.why != "":
			return res.why
	return ""


## The team's own ways (team.gd: a shooter stepping behind a friend, Protect covering) strike
## through Combat._blow too: the player and two friends, all of them with a bolt and a bow.
func with_friends_about() -> String:
	for p_seed in [21, 22]:
		var s := _arena(p_seed)
		var w: World = s[0]
		var at: Vector2i = s[1]
		var pc := w.pc_entity()
		_caster(w, pc, at)
		var f1 = Duel.person(w, defs, "Friend1", at + Vector2i(0, 1), [], "protect", "magic")
		var f2 = Duel.person(w, defs, "Friend2", at + Vector2i(0, -1), [], "defensive", "magic")
		_caster(w, f1, at + Vector2i(0, 1), "protect")
		_caster(w, f2, at + Vector2i(0, -1), "defensive")
		Magic.learn(w, defs, f1, "ward")
		for f in [f1, f2]:
			w.opinions[Vector2i(f.id, pc.id)] = 80.0
			w.opinions[Vector2i(pc.id, f.id)] = 80.0
		pc.needs["warmth"] = 100.0
		var band := _band(w, at, 5, 6)
		for b in band:
			Combat.engage(w, defs, b, pc)
		_fight(w, 30, [pc, f1, f2], p_seed == 22)
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		if res.why != "":
			return res.why
		if res.blows.get(f1.id, []).is_empty() and res.blows.get(f2.id, []).is_empty():
			return "the friends should have fought"
		var p := _problems(w)
		if p != "":
			return p
	return ""


## The player taps away mid-fight: Attack on one foe then another, Cast firebolt at each in
## turn, every tick. Taps choose the target; Combat still throws one blow a strike.
func the_players_taps() -> String:
	for p_seed in [31, 32]:
		var s := _arena(p_seed)
		var w: World = s[0]
		var at: Vector2i = s[1]
		var pc := w.pc_entity()
		_caster(w, pc, at)
		var band := _band(w, at, 4, 4)
		for b in band:
			Combat.engage(w, defs, b, pc)
		var n := [0]
		var refused := {}
		var tap := func():
			n[0] += 1
			var alive := band.filter(func(b): return b.alive)
			if alive.is_empty():
				return
			var t = alive[n[0] % alive.size()]
			var cmd := {"type": "attack", "target": t.id} if n[0] % 2 == 0 else {"type": "cast", "spell": "firebolt", "target": t.id}
			var r := Commands.apply(w, defs, cmd)
			if r != "":
				refused[r] = true
		_fight(w, 30, [pc], p_seed == 31, tap)
		var res := _audit(w.events, [], _strike(), _round_s(), _names(w))
		_say(res.lines)
		print("  %d taps (%s refused)" % [n[0], ", ".join(refused.keys()) if not refused.is_empty() else "none"])
		if res.why != "":
			return res.why
		if res.blows.get(pc.id, []).size() < 4:
			return "the player should have fought on: %s" % [res.blows.get(pc.id, [])]
	return ""


## Protect · Magic wards a friend before it throws: a ward is the round's whole action, a bolt
## follows only when the arm is ready. Casts and blows together, one a round.
func a_warding_caster() -> String:
	var s := _arena(41)
	var w: World = s[0]
	var at: Vector2i = s[1]
	var pc := w.pc_entity()
	_caster(w, pc, at, "protect")
	Magic.learn(w, defs, pc, "ward")
	var friend = Duel.person(w, defs, "Friend", at + Vector2i(1, 0), ["club"], "aggressive", "melee")
	friend.hp_max = PAD
	friend.hp = PAD
	friend.attributes["strength"] = PAD
	var band := _band(w, at, 3, 3)
	for b in band:
		Combat.engage(w, defs, b, friend)
	Combat.engage(w, defs, pc, band[0])
	_fight(w, 20, [pc], true)
	var res := _audit(w.events, [pc.id], _strike(), _round_s(), _names(w))
	_say(res.lines)
	if res.why != "":
		return res.why
	# One action a round: a ward cast and a blow never in the same round.
	var wards := w.events.filter(func(e): return String(e.kind) == "cast" and int(e.who[0]) == pc.id and String(e.data.get("spell", "")) == "ward")
	print("  %d wards cast" % wards.size())
	for c in wards:
		var r := int(c.t) / _round_s()
		for b in res.blows.get(pc.id, []):
			if int(b[0]) / _round_s() == r:
				return "a ward at %d and a blow at %d in the one round" % [int(c.t), int(b[0])]
	return _problems(w)


## A fight that ends and a new one begun straight after: the arm isn't rested by the first
## fight ending. The player cuts down a foe with the axe; another comes on at once.
func a_new_fight_waits_for_the_arm() -> String:
	var s := _arena(51)
	var w: World = s[0]
	var at: Vector2i = s[1]
	var pc := w.pc_entity()
	_caster(w, pc, at)
	pc.spells = []
	pc.stance = {"intent": "aggressive", "method": "melee"}
	var first = _band(w, at, 1, 1)[0]
	first.pos = at + Vector2i(1, 0)
	first.hp = 0
	first.attributes["strength"] = 1   # the first axe blow kills
	Combat.engage(w, defs, pc, first)
	var t_kill := -1
	for i in 40:
		Sim.step(w, defs)
		if not first.alive:
			t_kill = w.time
			break
	if t_kill < 0:
		return "the first foe should fall to the first blow"
	# The fight is over when nobody is left in it (the next round); another comes on at once.
	for i in 40:
		if pc.combat.is_empty():
			break
		Sim.step(w, defs)
	if not pc.combat.is_empty():
		return "the first fight should be over"
	var second = _band(w, at, 1, 1)[0]
	second.pos = at + Vector2i(-1, 0)
	Combat.engage(w, defs, second, pc)
	print("  the first foe fell at %d, the fight was over at %d, the next came on then" % [t_kill, w.time])
	_fight(w, 5, [pc], true)
	var res := _audit(w.events, [pc.id], _strike(), _round_s(), _names(w))
	_say(res.lines)
	return res.why


## The same with a bow and the beasts: a rabbit shot, the next one tapped at once.
func a_new_hunt_waits_for_the_arm() -> String:
	var Animals = load("res://sim/systems/animals.gd")
	var s := _arena(52)
	var w: World = s[0]
	var at: Vector2i = s[1]
	var pc := w.pc_entity()
	_caster(w, pc, at)
	pc.spells = []
	pc.skills["ranged"] = 60.0   # every shot lands
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	for id in w.entity_ids().duplicate():
		var e = w.entities.get(id)
		if e != null and e.kind == "animal":
			Animals.remove(w, e)
	var shots := 0
	for k in 3:
		var r = Animals.spawn_at(w, defs, "rabbit", at + Vector2i(3, k - 1))
		r.attributes["strength"] = 1
		r.hp = 0
		if Commands.apply(w, defs, {"type": "attack", "target": r.id}) != "":
			return "tap the rabbit"
		for i in 30:
			Sim.step(w, defs)
			if not r.alive:
				break
		for i in 10:   # the hunt is over a round later; the next rabbit is tapped the moment it is
			if pc.combat.is_empty():
				break
			Sim.step(w, defs)
		shots += 1
		pc.pos = at   # (back where they stood)
	var res := _audit(w.events, [pc.id], _strike(), _round_s(), _names(w))
	_say(res.lines)
	return res.why
