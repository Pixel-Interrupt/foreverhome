extends SceneTree
## 0.75 Custom Stances (sim/systems/cards.gd): a stance is a card read top to bottom each round.
## Every fight here is the player's, in the open, run a combat round at a time.
##  1. presets: a card that writes a preset out (no opener, no reactions, no distance slots, the
##     close and the otherwise the stance's) fights exactly as the stance alone, event for event;
##     and cards kept but put by (`card_use -1`) change nothing.
##  2. each slot acts: the opener's casts, a reaction, the close (charge, stand, keep, flee), the
##     attack by distance (beside, near, far), the otherwise (wait, guard).
##  3. reactions are read top first, and one that can't act gives way to the next.
##  4. a heal goes to them by default; "only if in reach" stays put.
##  5. the rest guard holds a spell back below its mark.
##  6. the card wins over the formation.
##  7. a card survives a save and a load, and the fight after it goes on the same.
##  8. the commands (kept clean, at most five, a bar tap puts the card by) and the Arena.
## tests/test_stances075.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_stances075.gd [-- --only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Cards := preload("res://sim/systems/cards.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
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
	var only: Array = []
	var raw := OS.get_cmdline_user_args()
	var i := raw.find("--only")
	if i >= 0:
		only = raw.slice(i + 1)
	var failed := 0
	for name in ["presets_fight_as_the_stance", "cards_put_by_change_nothing", "the_opener", "a_reaction_goes_to_heal",
			"only_in_reach_stays_put", "reactions_top_first", "the_rest_guard", "beside_near_far", "charge_stand_keep_flee",
			"otherwise_wait_and_guard", "the_card_over_the_formation", "a_card_survives_save_and_load", "the_commands", "a_choice_in_the_fight_is_said_plainly", "the_arena", "a_healer_card"]:
		if not only.is_empty() and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _wild(p_seed: int, room := 9) -> Array:
	var w := Duel.world(defs, p_seed)
	Formations.forget()
	return [w, Duel.wild_tile(w, w.pc_entity().pos, 14, room)]


func _give(w: World, e, items: Array) -> void:
	for it in items:
		Inventory.add(e.inventory, String(it), 1)
		w.ledger_change(String(it), 1)


func _tough(e, hp := PAD) -> void:
	e.hp_max = hp
	e.hp = hp
	e.attributes["strength"] = PAD
	e.attributes["willpower"] = 30


## The player at `at`, carrying only `kit`, knowing `spells`, in a stance, tough and fed.
func _player(w: World, at: Vector2i, kit: Array, spells: Array, intent: String, method: String):
	var pc = w.pc_entity()
	for s in pc.inventory:
		w.ledger_change(s.item, -int(s.qty))
	pc.inventory = []
	_give(w, pc, kit)
	for sp in spells:
		Magic.learn(w, defs, pc, String(sp))
	pc.pos = at
	pc.bed = null
	pc.action = null
	pc.combat = {}
	pc.stance = {"intent": intent, "method": method}
	pc.ai["traits"] = PLAIN.duplicate()
	_tough(pc)
	_fill(pc)
	return pc


func _fill(e, keep := []) -> void:
	for n in defs.ids("needs"):
		if not n in keep:
			e.needs[n] = 100.0


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
	return e


func _foe(w: World, pos: Vector2i, intent := "aggressive", kit := ["club"]):
	var f = _person(w, "Raider", pos, kit, intent, "melee", true)
	_tough(f)
	return f


## A round (10 s) at a time for `rounds`; everyone's needs kept full but `keep` (the player's),
## `each(i)` after every round (a word back stops it).
func _rounds(w: World, rounds: int, keep := [], each := Callable()) -> String:
	for i in rounds:
		Sim.run(w, defs, int(defs.config.combat.round_seconds))
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.alive:
				_fill(o, keep if o.id == w.pc else [])
		if each.is_valid():
			var s: String = each.call(i)
			if s != "":
				return s
	return ""


func _card(raw: Dictionary) -> Dictionary:
	var base := Cards.from_stance("defensive", "melee", "Test")
	for k in raw:
		base[k] = raw[k]
	return Cards.sanitize(defs, base)


## The card on the player, in use (through the commands, as the screen does).
func _use(w: World, card: Dictionary) -> String:
	var why := Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": card})
	if why != "":
		return why
	return Commands.apply(w, defs, {"type": "card_use", "slot": Cards.cards(w.pc_entity()).size() - 1})


func _events(w: World, kind: String, who := -1) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and (who < 0 or (not ev.who.is_empty() and int(ev.who[0]) == who)))


func _casts(w: World, who: int) -> Array:
	return _events(w, "cast", who).map(func(ev): return [String(ev.data.get("spell", "")), int(ev.data.get("target", -1)), int(ev.t)])


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _log(w: World) -> String:
	return JSON.stringify(w.events)


# --- 1. presets -------------------------------------------------------------------------------------

## A fight: the player in `stance` with `kit` against three raiders. With `card`, the player fights
## by that card. The whole event log and the player's end, as text.
func _preset_fight(p_seed: int, kit: Array, stance: Array, card, put_by := false) -> String:
	var a := _wild(p_seed)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, kit, [], String(stance[0]), String(stance[1]))
	var foes := []
	for i in 3:
		foes.append(_foe(w, at + Vector2i(6 + i % 2, i - 1)))
	if card is Dictionary:
		var why := _use(w, card)
		if why != "":
			return "card: " + why
	if put_by:
		Commands.apply(w, defs, {"type": "card_use", "slot": -1})
		pc.stance = {"intent": String(stance[0]), "method": String(stance[1])}
	for f in foes:
		Combat.engage(w, defs, f, pc)
	_rounds(w, 90)
	return "%s|%s|%s|%d|%d" % [_log(w), pc.pos, pc.stance, pc.hp, int(pc.attributes.strength)]


const PRESETS := [
	[["aggressive", "melee"], ["axe"]],
	[["defensive", "melee"], ["spear", "shield"]],
	[["defensive", "ranged"], ["longbow", "axe"]],
	[["aggressive", "ranged"], ["sling", "club"]],
	[["flee", "melee"], ["club"]],
]

func presets_fight_as_the_stance() -> String:
	var n := 0
	for p in PRESETS:
		var st: Array = p[0]
		var card := Cards.from_stance(String(st[0]), String(st[1]), "Preset")
		var d := Cards.derive(card)
		if String(d.intent) != String(st[0]) or String(d.method) != String(st[1]):
			return "%s written out as a card stands for %s" % [st, d]
		for sd in [7501, 7502]:
			var plain := _preset_fight(sd, p[1], st, null)
			var as_card := _preset_fight(sd, p[1], st, card)
			if plain.begins_with("card:") or as_card.begins_with("card:"):
				return as_card
			if plain != as_card:
				return "%s (seed %d): the card fought differently from the stance (%d vs %d characters of log)" % [st, sd, plain.length(), as_card.length()]
			n += 1
	print("  %d fights: each preset written out as a card fought event for event as the stance alone" % n)
	return ""


func cards_put_by_change_nothing() -> String:
	var card := _card({"open": [{"use": "bulwark", "g": 0}], "react": [{"when": "me_hurt", "do": "flee"}], "close": "charge",
			"near": {"use": "ranged"}, "else": "wait"})
	for p in PRESETS.slice(0, 3):
		var plain := _preset_fight(7503, p[1], p[0], null)
		var put := _preset_fight(7503, p[1], p[0], card, true)
		if plain != put:
			return "%s: cards kept but put by changed the fight" % [p[0]]
	print("  a card kept but put by: the fight is the stance's, event for event")
	return ""


# --- 2. each slot ---------------------------------------------------------------------------------

func the_opener() -> String:
	var a := _wild(7510)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["spear"], ["bulwark", "ward"], "defensive", "melee")
	var why := _use(w, _card({"open": [{"use": "bulwark"}, {"use": "ward"}], "close": "stand", "else": "melee"}))
	if why != "":
		return why
	var f = _foe(w, at + Vector2i(8, 0))
	Combat.engage(w, defs, f, pc)
	_rounds(w, 3)
	var c := _casts(w, pc.id)
	print("  casts: %s; aura %s, warded %s" % [c, Magic.aura_of(pc), Magic.warded(w, pc)])
	if c.size() < 2 or c[0][0] != "bulwark" or c[1][0] != "ward" or int(c[1][1]) != pc.id:
		return "the opener casts Bulwark, then Ward on themselves (%s)" % [c]
	if int(c[1][2]) - int(c[0][2]) < int(defs.config.combat.round_seconds):
		return "one cast a round"
	if c.size() > 2:
		return "the opener is cast once a fight (%s)" % [c]
	return _problems(w)


## An ally under half their HP four tiles off, a raider on them; the player knows Mend.
func _hurt_ally(p_seed: int, react: Array, gap := 4, extra := {}) -> Array:
	var a := _wild(p_seed)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["spear"], ["mend", "ward"], "defensive", "melee")
	var ally = _person(w, "Ally", at + Vector2i(0, gap), ["club"], "defensive", "melee")
	ally.hp_max = 40
	ally.hp = 15   # under half, and above the three in ten where they'd give ground
	ally.attributes["strength"] = PAD
	var raw := {"react": react, "close": "stand", "else": "wait"}
	for k in extra:
		raw[k] = extra[k]
	var why := _use(w, _card(raw))
	var f = _foe(w, ally.pos + Vector2i(1, 0), "defensive")
	f.hp_max = 400
	f.hp = 400
	var g = _foe(w, at + Vector2i(-9, 0), "defensive")
	Combat.engage(w, defs, f, ally)
	Combat.engage(w, defs, g, pc)
	return [w, pc, ally, why]


func a_reaction_goes_to_heal() -> String:
	var h := _hurt_ally(7511, [{"when": "ally_hurt", "do": "mend"}])
	var w: World = h[0]
	var pc = h[1]
	var ally = h[2]
	if h[3] != "":
		return h[3]
	var start: Vector2i = pc.pos
	var st := {"cast_at": -1}
	_rounds(w, 30, [], func(i):
		if st.cast_at < 0 and _casts(w, pc.id).any(func(c): return c[0] == "mend" and int(c[1]) == ally.id):
			st.cast_at = i
		return "")
	print("  from %s to %s beside the ally at %s; mended them at round %d" % [start, pc.pos, ally.pos, st.cast_at])
	if st.cast_at < 0:
		return "the player should go to the hurt ally and mend them"
	if Combat.dist(start, ally.pos) <= 1:
		return "(the set-up: the ally should start out of reach)"
	return _problems(w)


func only_in_reach_stays_put() -> String:
	var h := _hurt_ally(7512, [{"when": "ally_hurt", "do": "mend", "reach": 1}])
	var w: World = h[0]
	var pc = h[1]
	var ally = h[2]
	if h[3] != "":
		return h[3]
	var start: Vector2i = pc.pos
	_rounds(w, 12)
	if _casts(w, pc.id).any(func(c): return c[0] == "mend"):
		return "an only-in-reach heal isn't cast at someone out of reach"
	if pc.pos != start:
		return "only in reach, the player holds (stand ground, wait): moved %s -> %s" % [start, pc.pos]
	# brought within reach, it acts
	ally.pos = pc.pos + Vector2i(1, 0)
	var f = w.entities[int(ally.combat.get("engaged_by", [-1])[0])] if not ally.combat.get("engaged_by", []).is_empty() else null
	if f != null:
		f.pos = ally.pos + Vector2i(1, 0)
	_rounds(w, 3)
	if not _casts(w, pc.id).any(func(c): return c[0] == "mend" and int(c[1]) == ally.id):
		return "within reach, the heal is cast"
	print("  stayed at %s while the ally was 4 off; mended them once beside" % [start])
	return _problems(w)


func reactions_top_first() -> String:
	var both := func(react: Array, warded := false) -> Array:
		var h := _hurt_ally(7513, react, 1)
		var w: World = h[0]
		var pc = h[1]
		pc.hp = 20   # under a third: "I'm badly hurt"
		if warded:
			pc.ai["ward"] = {"spell": "ward", "until": w.time + 3600, "by": pc.id}
		_rounds(w, 2)
		return _casts(w, pc.id)
	var a: Array = both.call([{"when": "ally_hurt", "do": "mend", "reach": 1}, {"when": "me_hurt", "do": "ward", "reach": 1}])
	var b: Array = both.call([{"when": "me_hurt", "do": "ward", "reach": 1}, {"when": "ally_hurt", "do": "mend", "reach": 1}])
	var c: Array = both.call([{"when": "me_hurt", "do": "ward", "reach": 1}, {"when": "ally_hurt", "do": "mend", "reach": 1}], true)
	print("  ally first: %s; me first: %s; me first but warded already: %s" % [a, b, c])
	if a.is_empty() or a[0][0] != "mend":
		return "with the ally's reaction on top, the ally is mended first (%s)" % [a]
	if b.is_empty() or b[0][0] != "ward":
		return "with mine on top, I'm warded first (%s)" % [b]
	if c.is_empty() or c[0][0] != "mend":
		return "a reaction that can't act gives way to the next (%s)" % [c]
	return ""


func the_rest_guard() -> String:
	var mend_at := func(rest: float) -> bool:
		var h := _hurt_ally(7514, [{"when": "ally_hurt", "do": "mend", "reach": 1, "g": 50}], 1)
		var w: World = h[0]
		var pc = h[1]
		pc.needs["rest"] = rest
		_rounds(w, 3, ["rest"])
		return _casts(w, pc.id).any(func(c): return c[0] == "mend")
	var low: bool = mend_at.call(60.0)
	var high: bool = mend_at.call(95.0)
	if low or not high:
		return "Mend (rest 30) guarded at 50: not cast at rest 60 (%s), cast at 95 (%s)" % [low, high]
	# a distance slot's bolt: guarded, the round falls to the Otherwise (the bow)
	var shots := func(warmth: float) -> Dictionary:
		var a := _wild(7515)
		var w: World = a[0]
		var at: Vector2i = a[1]
		var pc = _player(w, at, ["longbow"], ["firebolt"], "defensive", "magic")
		pc.needs["warmth"] = warmth
		_use(w, _card({"close": "stand", "near": {"use": "firebolt", "g": 50}, "else": "ranged"}))
		var f = _foe(w, at + Vector2i(4, 0), "defensive")
		Combat.engage(w, defs, f, pc)
		_rounds(w, 6, ["warmth"], func(_i):
			pc.needs["warmth"] = maxf(0.0, minf(float(pc.needs.warmth), warmth))   # (held: the day would warm them back up)
			return "")
		var by := {}
		for ev in _events(w, "attacked", pc.id):
			by[String(ev.data.get("method", ""))] = int(by.get(String(ev.data.get("method", "")), 0)) + 1
		return by
	var cold: Dictionary = shots.call(60.0)
	var warm: Dictionary = shots.call(100.0)
	print("  Mend guarded at 50: rest 60 %s, rest 95 %s; firebolt guarded at 50: warmth 60 %s, warmth 100 %s" % [low, high, cold, warm])
	if cold.has("magic") or not cold.has("ranged"):
		return "a guarded firebolt (warmth 60, 15 a bolt, guard 50) gives way to the bow (%s)" % [cold]
	if not warm.has("magic"):
		return "unguarded by the need, the firebolt is thrown (%s)" % [warm]
	return ""


func beside_near_far() -> String:
	var a := _wild(7516, 12)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow", "axe"], ["firebolt"], "defensive", "magic")
	var why := _use(w, _card({"close": "stand", "beside": {"use": "melee"}, "near": {"use": "firebolt"}, "far": {"use": "ranged"}, "else": "wait"}))
	if why != "":
		return why
	var f = _foe(w, at + Vector2i(9, 0))
	f.hp_max = 600
	f.hp = 600
	Combat.engage(w, defs, f, pc)
	var seen := {}   # band -> {method: n}
	var st := {"n": 0, "d": Combat.dist(pc.pos, f.pos)}
	var band_of := func(d: int) -> String: return "beside" if d <= 1 else ("near" if d <= Cards.NEAR_BAND else "far")
	var bad := _rounds(w, 40, [], func(_i):
		# a blow is put down to a distance only when the round began and ended in the same one (the
		# foe may step in after the blow, within the round)
		var evs := _events(w, "attacked", pc.id)
		var d := Combat.dist(pc.pos, f.pos)
		var band: String = band_of.call(d)
		if band == band_of.call(int(st.d)):
			for k in range(st.n, evs.size()):
				var m := String(evs[k].data.get("method", ""))
				if not seen.has(band):
					seen[band] = {}
				seen[band][m] = int(seen[band].get(m, 0)) + 1
		st.n = evs.size()
		st.d = d
		return "")
	print("  blows by distance: %s" % [seen])
	if bad != "":
		return bad
	for want in [["far", "ranged"], ["near", "magic"], ["beside", "melee"]]:
		if not seen.get(want[0], {}).has(want[1]):
			return "%s: the %s slot's blow (%s)" % [want[0], want[1], seen]
		if seen[want[0]].size() > 1:
			return "%s: only the %s slot's blow (%s)" % [want[0], want[1], seen]
	return _problems(w)


func charge_stand_keep_flee() -> String:
	var run := func(close: String, intent: String) -> Dictionary:
		var a := _wild(7517, 12)
		var w: World = a[0]
		var at: Vector2i = a[1]
		var pc = _player(w, at, ["longbow", "axe"], [], "defensive", "melee")
		_use(w, _card({"close": close, "else": "melee"}))
		var f = _foe(w, at + Vector2i(7, 0), intent)
		Combat.engage(w, defs, f, pc)
		var start_d := Combat.dist(pc.pos, f.pos)
		var least := {"d": start_d, "pc_moved": false}
		_rounds(w, 40, [], func(_i):
			least.d = mini(least.d, Combat.dist(pc.pos, f.pos))
			if pc.pos != at:
				least.pc_moved = true
			return "")
		return {"start": start_d, "least": least.d, "moved": least.pc_moved, "gave": not _events(w, "gave_ground", pc.id).is_empty(),
				"blows": _events(w, "attacked", pc.id).size(), "fled": not _events(w, "fled", pc.id).is_empty(), "end": Combat.dist(pc.pos, f.pos)}
	var charge: Dictionary = run.call("charge", "defensive")
	var stand: Dictionary = run.call("stand", "defensive")
	var keep: Dictionary = run.call("keep", "aggressive")
	var flee: Dictionary = run.call("flee", "aggressive")
	print("  charge %s\n  stand %s\n  keep %s\n  flee %s" % [charge, stand, keep, flee])
	if not charge.moved or charge.blows == 0:
		return "Charge closes on a foe that holds, and strikes"
	if stand.moved or stand.blows > 0:
		return "Stand ground holds against a foe that holds (moved %s, blows %d)" % [stand.moved, stand.blows]
	if not keep.gave:
		return "Keep distance gives ground as a foe comes close"
	if flee.blows > 0 or not flee.moved:
		return "Flee runs, striking nothing"
	return ""


func otherwise_wait_and_guard() -> String:
	# wait: nothing set beside, near or far: no shot while the foe comes; at arm's length, hand to hand
	var a := _wild(7518, 12)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow", "axe"], [], "defensive", "ranged")
	_use(w, _card({"close": "stand", "else": "wait"}))
	var f = _foe(w, at + Vector2i(6, 0))
	Combat.engage(w, defs, f, pc)
	var first := {"d": -1, "m": ""}
	_rounds(w, 20, [], func(_i):
		var evs := _events(w, "attacked", pc.id)
		if first.d < 0 and not evs.is_empty():
			first.d = Combat.dist(pc.pos, f.pos)
			first.m = String(evs[0].data.get("method", ""))
		return "")
	print("  wait: the first blow at %d tiles, %s" % [first.d, first.m])
	if first.d != 1 or first.m != "melee":
		return "Wait shoots nothing; a foe at arm's length is fought hand to hand (first blow at %d, %s)" % [first.d, first.m]
	# guard: to the most hurt of the side
	var h := _hurt_ally(7519, [], 5, {"else": "guard"})
	var w2: World = h[0]
	var pc2 = h[1]
	var ally = h[2]
	var g0 := Combat.dist(pc2.pos, ally.pos)
	var gd := {"least": g0}
	_rounds(w2, 20, [], func(_i):
		gd.least = mini(gd.least, Combat.dist(pc2.pos, ally.pos))
		return "")
	print("  guard: %d tiles from the hurt ally at first, came within %d (the player at %s, the ally at %s)" % [g0, gd.least, pc2.pos, ally.pos])
	if gd.least > 1:
		return "Guard goes to the most hurt of the side (%s, ally %s)" % [pc2.pos, ally.pos]
	return _problems(w2)


# --- 6. the formation ---------------------------------------------------------------------------------

## The homestead's household in the wild in a shield wall led by Hale; the player an archer
## in front of it; raiders to the north (check_form067's set-up).
func _household(p_seed: int) -> Array:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	Formations.forget()
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 9)
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates: Array = Places.members(w, home).filter(func(m): return m != pc and m.kind == "person")
	mates.sort_custom(func(x, y): return x.id < y.id)
	var lead = mates[0]
	var other = mates[1]
	Trouble.place_entity(w, home).ai["head"] = lead.id
	lead.pos = at
	other.pos = at + Vector2i(1, 0)
	pc.pos = at + Vector2i(0, -2)
	for e in [lead, other]:
		_give(w, e, ["spear", "shield"])
		e.stance = {"intent": "defensive", "method": "melee"}
		e.ai["traits"] = PLAIN.duplicate()
		e.action = null
	_give(w, pc, ["bow", "axe"])
	pc.stance = {"intent": "defensive", "method": "ranged"}
	pc.action = null
	for e in [lead, other, pc]:
		_tough(e)
	lead.ai["formation"] = "shield_wall"
	Formations.forget()
	var foes := []
	for i in 2:
		var r = _foe(w, at + Vector2i(i - 1, -10))
		foes.append(r)
		Combat.engage(w, defs, r, lead)
	return [w, pc, lead, foes]


func the_card_over_the_formation() -> String:
	var plain := _household(7520)
	var w: World = plain[0]
	var pc = plain[1]
	var start: Vector2i = pc.pos
	var st := {"place": Vector2i(-1, -1), "reached": -1}
	_rounds(w, 25, [], func(i):
		st.place = Formations.place_of(w, defs, pc)
		if st.reached < 0 and st.place.x >= 0 and pc.pos == st.place:
			st.reached = i
		return "")
	if st.reached < 0:
		return "(the set-up: on a preset the player takes their place in the wall: %s, place %s)" % [pc.pos, st.place]
	var carded := _household(7520)
	var w2: World = carded[0]
	var pc2 = carded[1]
	var why := _use(w2, _card({"close": "charge", "else": "melee"}))
	if why != "":
		return why
	var st2 := {"in_place": 0, "least": 99}
	_rounds(w2, 25, [], func(_i):
		var place := Formations.place_of(w2, defs, pc2)
		if place.x >= 0 and pc2.pos == place:
			st2.in_place += 1
		for f in carded[3]:
			if f.alive:
				st2.least = mini(st2.least, Combat.dist(pc2.pos, f.pos))
		return "")
	print("  preset: from %s into the wall's place %s at round %d; card (charge): in place %d rounds, came within %d of a raider" % [start, st.place, st.reached, st2.in_place, st2.least])
	if st2.least > 1:
		return "the card's Charge takes the player to the raiders, formation or not"
	return _problems(w2)


# --- 7. save and load ---------------------------------------------------------------------------------

func a_card_survives_save_and_load() -> String:
	var a := _wild(7521)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow", "axe"], ["firebolt", "bulwark"], "defensive", "magic")
	var c1 := _card({"name": "Battle mage", "open": [{"use": "bulwark", "g": 25}], "react": [{"when": "me_hurt", "do": "keep_away"}],
			"close": "stand", "beside": {"use": "melee"}, "near": {"use": "firebolt", "g": 50}, "far": {"use": "ranged"}, "else": "ranged"})
	var c2 := _card({"name": "Runner", "close": "flee", "else": "wait"})
	for c in [c1, c2]:
		var why := Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": c})
		if why != "":
			return why
	Commands.apply(w, defs, {"type": "card_use", "slot": 0})
	var f = _foe(w, at + Vector2i(8, 0))
	Combat.engage(w, defs, f, pc)
	_rounds(w, 4)
	var d := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	w2.checks = true
	var pc2 = w2.pc_entity()
	var back: Array = Cards.cards(pc2).map(func(c): return Cards.sanitize(defs, c))
	if JSON.stringify(back) != JSON.stringify([c1, c2]):
		return "the cards come back as they were kept:\n%s\n%s" % [back, [c1, c2]]
	if Cards.of(w2, pc2).is_empty() or String(Cards.of(w2, pc2).name) != "Battle mage":
		return "the card in use comes back in use"
	for wx in [w, w2]:
		_rounds(wx, 20)
	var j1 := Codec.to_dict(w, defs, "t")
	var j2 := Codec.to_dict(w2, defs, "t")
	j1.erase("saved_at_utc")
	j2.erase("saved_at_utc")
	if Codec.to_json(j1) != Codec.to_json(j2):
		return "the loaded fight goes on exactly as the one that wasn't saved"
	print("  two cards and the one in use through a save; the fight after it the same to the byte")
	return _problems(w2)


# --- 8. commands, the Arena ---------------------------------------------------------------------------

func the_commands() -> String:
	var w := Duel.world(defs, 7522)
	var pc := w.pc_entity()
	var junk := {"name": "  a name far too long for any card at all  ", "open": [{"use": "firebolt"}, {"use": "ward", "g": 999}, {"use": "bulwark"}],
			"react": [{"when": "nonsense", "do": "mend"}, {"when": "ally_hurt", "do": "mend", "reach": 7}], "close": "dance",
			"beside": {"use": "ward"}, "near": "firebolt", "far": {"use": "ranged", "g": -4}, "else": "sing"}
	if Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": junk}) != "":
		return "a junk card is kept clean, not refused"
	var c: Dictionary = Cards.cards(pc)[0]
	var want := {"name": "a name far too long for", "open": [{"use": "", "g": 0}, {"use": "ward", "g": 100}],
			"react": [{"when": "", "do": "", "reach": 0, "g": 0}, {"when": "ally_hurt", "do": "mend", "reach": 1, "g": 0}, {"when": "", "do": "", "reach": 0, "g": 0}],
			"close": "stand", "beside": {"use": "", "g": 0}, "near": {"use": "firebolt", "g": 0}, "far": {"use": "ranged", "g": 0}, "else": "ranged"}
	if JSON.stringify(c) != JSON.stringify(want):
		return "kept clean:\n%s\nnot\n%s" % [c, want]
	for i in Cards.MOST - 1:
		if Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": {"name": "C%d" % i}}) != "":
			return "up to %d cards" % Cards.MOST
	if Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": {}}) == "":
		return "no more than %d cards" % Cards.MOST
	if Commands.apply(w, defs, {"type": "card_use", "slot": 9}) == "":
		return "no such card"
	Commands.apply(w, defs, {"type": "card_save", "slot": 1, "card": {"name": "Charger", "close": "charge", "else": "melee"}})
	Commands.apply(w, defs, {"type": "card_use", "slot": 1})
	if int(pc.ai.get("card", -1)) != 1 or String(pc.stance.intent) != "aggressive" or String(pc.stance.method) != "melee":
		return "a card in use sets the stance it stands for (%s, %s)" % [pc.ai.get("card"), pc.stance]
	Commands.apply(w, defs, {"type": "card_remove", "slot": 0})
	if int(pc.ai.get("card", -1)) != 0:
		return "removing a card before the one in use keeps that one in use"
	Commands.apply(w, defs, {"type": "stance", "intent": "defensive"})
	if pc.ai.has("card"):
		return "an intent chosen on the bar puts the card by"
	Commands.apply(w, defs, {"type": "card_use", "slot": 0})
	Commands.apply(w, defs, {"type": "flee"})
	if pc.ai.has("card") or String(pc.stance.intent) != "flee":
		return "Flee puts the card by"
	print("  kept clean, at most %d, in use sets the stance, a bar tap and Flee put it by" % Cards.MOST)
	return ""


## Switching card or method in the fight changes the weapon by choice: "Wren draws the axe.", not
## "Clear again, ..." (the chain's words, for a fallback coming back).
func a_choice_in_the_fight_is_said_plainly() -> String:
	var a := _wild(7524)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow", "axe"], [], "defensive", "ranged")
	Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": {"name": "Axe", "close": "stand", "else": "melee"}})
	var f = _foe(w, at + Vector2i(7, 0), "defensive")
	Combat.engage(w, defs, f, pc)
	_rounds(w, 2)
	var n := _events(w, "took_up", pc.id).size()
	Commands.apply(w, defs, {"type": "card_use", "slot": 0})
	_rounds(w, 2)
	var after: Array = _events(w, "took_up", pc.id).slice(n)
	if after.is_empty() or String(after[0].data.method) != "melee" or String(after[0].data.why) != "":
		return "a card chosen mid-fight: the axe taken up plainly (%s)" % [after.map(func(ev): return ev.data)]
	n = _events(w, "took_up", pc.id).size()
	Commands.apply(w, defs, {"type": "stance", "intent": "defensive", "method": "ranged"})
	_rounds(w, 2)
	after = _events(w, "took_up", pc.id).slice(n)
	if after.is_empty() or String(after[0].data.method) != "ranged" or String(after[0].data.why) != "":
		return "a method tapped mid-fight: the bow taken up plainly (%s)" % [after.map(func(ev): return ev.data)]
	print("  a card, then a method, chosen mid-fight: each weapon taken up with no reason given")
	return _problems(w)


func the_arena() -> String:
	var real := World.new()
	real.found(defs, 7523, "2026-01-01T00:00:00Z")
	Formations.forget()
	var pc := real.pc_entity()
	_give(real, pc, ["longbow", "axe"])
	Commands.apply(real, defs, {"type": "card_save", "slot": -1, "card": {"name": "Archer", "close": "keep", "far": {"use": "ranged"}, "else": "melee"}})
	Commands.apply(real, defs, {"type": "card_save", "slot": -1, "card": {"name": "Brawler", "close": "charge", "else": "melee"}})
	Commands.apply(real, defs, {"type": "card_use", "slot": 0})
	var base := {"ground": "field", "foe": "band", "side": [pc.id], "bout": 1}
	var w := Arena.build(real, defs, base)
	var apc = w.pc_entity()
	if Cards.of(w, apc).is_empty() or String(Cards.of(w, apc).name) != "Archer":
		return "the match's copy of the player fights by the card in use at home (%s)" % [apc.ai.get("card")]
	var s2 := base.duplicate()
	s2["stances"] = {pc.id: {"card": 1, "intent": "aggressive", "method": "melee"}}
	w = Arena.build(real, defs, s2)
	apc = w.pc_entity()
	if String(Cards.of(w, apc).get("name", "")) != "Brawler" or String(apc.stance.intent) != "aggressive":
		return "a card chosen for the match is the copy's (%s, %s)" % [apc.ai.get("card"), apc.stance]
	var s3 := base.duplicate()
	s3["stances"] = {pc.id: {"intent": "protect", "method": "melee"}}
	w = Arena.build(real, defs, s3)
	apc = w.pc_entity()
	if not Cards.of(w, apc).is_empty() or String(apc.stance.intent) != "protect":
		return "a preset chosen for the match puts the card by on the copy"
	# switched in the match (the fight bar's card button)
	if Commands.apply(w, defs, {"type": "card_use", "slot": 1}) != "" or String(Cards.of(w, apc).get("name", "")) != "Brawler":
		return "a card is switched in the middle of a match"
	if int(real.pc_entity().ai.get("card", -1)) != 0:
		return "the match leaves the real player's card as it was"
	print("  the copy fights by the card in use, or the one chosen for the match; a preset puts it by; switched mid-match")
	return ""


# --- 0.79 (the designer's Healer card: "I want to cast Steadfast, then do nothing until people need
# healing, then heal them, and if someone closes to melee range I want to stone fist them. I'm not
# doing either of those things": the Protect + Magic preset's wards and bolts ran under the card) ---

func a_healer_card() -> String:
	var a := _wild(7531, 12)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["knife"], ["steadfast", "mend", "ward", "firebolt", "stone_fist"], "defensive", "melee")
	var ally = _person(w, "Ally", at + Vector2i(0, 4), ["club"], "defensive", "melee")
	ally.hp_max = 40
	ally.hp = 40
	ally.attributes["strength"] = PAD
	var raw := {"open": [{"use": "steadfast", "g": 0}, {"use": "", "g": 0}],
		"react": [{"when": "ally_hurt", "do": "mend", "reach": 0, "g": 0}],
		"beside": {"use": "stone_fist", "g": 0}, "near": {"use": "", "g": 0}, "far": {"use": "", "g": 0},
		"close": "stand", "else": "guard"}
	var why := _use(w, _card(raw))
	if why != "":
		return "the card: " + why
	var f = _foe(w, ally.pos + Vector2i(1, 0), "defensive")
	f.hp_max = 400
	f.hp = 400
	var g = _foe(w, at + Vector2i(-6, 0), "aggressive")
	g.hp_max = 400
	g.hp = 400
	Combat.engage(w, defs, f, ally)
	Combat.engage(w, defs, g, pc)
	var st := {"hurt_at": -1}
	_rounds(w, 30, [], func(i):
		if i == 8:
			ally.hp = 15   # the ally is hurt part way in: from now on a mend is wanted
			st.hurt_at = w.time
		return "")
	var casts := _casts(w, pc.id)
	var names := casts.map(func(c): return c[0])
	print("  the player cast: %s" % [names])
	if names.is_empty() or names[0] != "steadfast":
		return "the opener, Steadfast, first (%s)" % [names]
	if names.has("ward"):
		return "no Ward: it isn't on the card (%s)" % [names]
	if names.has("firebolt"):
		return "no Firebolt: nothing set near or far, and the Otherwise guards (%s)" % [names]
	var mended := casts.filter(func(c): return c[0] == "mend" and int(c[1]) == ally.id)
	if mended.is_empty():
		return "the hurt ally mended (%s)" % [names]
	if int(mended[0][2]) < int(st.hurt_at):
		return "no mend before anyone is hurt"
	if not names.has("stone_fist"):
		return "a foe at arm's length gets the Stone fist (%s)" % [names]
	return _problems(w)
