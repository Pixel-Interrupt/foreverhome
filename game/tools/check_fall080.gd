extends SceneTree
## 0.80: a collapse in a fight drops you on the spot; the default stance stops casting short of it.
## The designer's day-409 fight: wards and unweaves (15 rest each) and firebolts took rest through
## tired and exhausted to a collapse, `collapsed` was recorded, and the player went on casting and
## made a kill before the fight ended. Asked: "drop on the spot. we have the ability to configure
## cards to stop casting before you hit the rest limit. Just make sure the default cards work that
## way too."
##  1. a collapsed player takes no further turn in the fight (no blow, cast, step), stays asleep
##     (not woken by the fight, nor by a foe newly taking them on), foes still strike them, a friend
##     of theirs covers them, and their own hand commands are refused.
##  2. the same for a villager (parity), and the fight ends for them once nothing is at them; a
##     villager merely asleep is still woken by a blow, as ever.
##  3. the default stance (no card) stops casting short of the forced-sleep stage: Protect · Magic's
##     ward and unweave, a bolt; it falls back to the bow; a villager stops higher still.
##  4. a card of the player's own keeps its own guard (here none): left as set.
##  5. the warning's words (Cards.cast_warning, FightLog.warning_words).
## tests/test_fall080.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fall080.gd [-- --only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Cards := preload("res://sim/systems/cards.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Rouse := preload("res://sim/systems/rouse.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Team := preload("res://sim/systems/team.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const FightLog := preload("res://view/fight_log.gd")
const Duel := preload("res://tools/duel_lib.gd")

const PLAIN := ["steady", "curious"]
const PAD := 200
## What a turn shows of someone: the kinds of event that are their own doing in a fight.
const DEEDS := ["attacked", "cast", "took_up", "gave_ground", "fled", "charged", "covered", "unwove", "ally_joined", "held_back", "morale_broke", "rallied"]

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
	for name in ["a_collapsed_player_takes_no_turn", "a_collapsed_villager_takes_no_turn", "a_sleeper_is_still_woken_by_a_blow",
			"the_default_wards_stop_short", "the_default_bolt_stops_short_then_the_bow", "a_villager_stops_higher",
			"a_card_keeps_its_own_guard", "the_warning"]:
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


func _fill(e, keep := []) -> void:
	for n in defs.ids("needs"):
		if not n in keep:
			e.needs[n] = 100.0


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
	pc.skills["magic"] = 30.0
	_tough(pc)
	_fill(pc)
	return pc


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
	_tough(e)
	_fill(e)
	return e


## A round (10 s) at a time; everyone's needs kept full but each one's `keep` ({id: [needs]}), `each(i)`
## after every round (a word back stops it).
func _rounds(w: World, rounds: int, keep := {}, each := Callable()) -> String:
	for i in rounds:
		Sim.run(w, defs, int(defs.config.combat.round_seconds))
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.alive:
				_fill(o, keep.get(o.id, []))
		if each.is_valid():
			var s: String = each.call(i)
			if s != "":
				return s
	return ""


func _events(w: World, kind: String, who := -1, since := -1) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and int(ev.t) >= since and (who < 0 or (not ev.who.is_empty() and int(ev.who[0]) == who)))


## Their own doings in the fight at or after `since` (DEEDS with them first).
func _deeds(w: World, who: int, since: int) -> Array:
	return w.events.filter(func(ev): return int(ev.t) >= since and String(ev.kind) in DEEDS and not ev.who.is_empty() and int(ev.who[0]) == who) \
			.map(func(ev): return "%s@%d" % [String(ev.kind), int(ev.t)])


## Blows at `who` at or after `since`.
func _struck(w: World, who: int, since: int) -> Array:
	return w.events.filter(func(ev): return int(ev.t) >= since and String(ev.kind) == "attacked" and int(ev.data.get("target", -1)) == who)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _card(raw: Dictionary) -> Dictionary:
	var base := Cards.from_stance("defensive", "melee", "Test")
	for k in raw:
		base[k] = raw[k]
	return Cards.sanitize(defs, base)


func _use(w: World, card: Dictionary) -> String:
	var why := Commands.apply(w, defs, {"type": "card_save", "slot": -1, "card": card})
	if why != "":
		return why
	return Commands.apply(w, defs, {"type": "card_use", "slot": Cards.cards(w.pc_entity()).size() - 1})


# --- 1. the player --------------------------------------------------------------------------------

## The player, Protect · Magic as on day 409 (ward, unweave, firebolt; a longbow), their rest nearly
## gone, three raiders on them and a friend (Protect, a spear) beside them. The fight runs until the
## collapse, then on.
func a_collapsed_player_takes_no_turn() -> String:
	var a := _wild(8001)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow"], ["ward", "unweave", "firebolt"], "protect", "magic")
	var friend = _person(w, "Hale", at + Vector2i(-1, 0), ["spear"], "protect", "melee")
	var foes := []
	for i in 3:
		foes.append(_person(w, "Raider", at + Vector2i(3, i - 1), ["club"], "aggressive", "melee", true))
	pc.needs["rest"] = 0.05
	for f in foes:
		Combat.engage(w, defs, f, pc)
	Combat.engage(w, defs, friend, foes[0])
	var keep := {pc.id: ["rest"]}
	var got := {"fell": -1, "where": null}   # (a lambda's locals are copies: a dictionary carries it out)
	_rounds(w, 40, keep, func(_i):
		if int(got.fell) < 0 and not _events(w, "collapsed", pc.id).is_empty():
			got.fell = int(_events(w, "collapsed", pc.id)[0].t)
			got.where = pc.pos
			return "fell"
		return "")
	var fell: int = got.fell
	var where = got.where
	if fell < 0:
		return "the player never collapsed (rest %.1f)" % float(pc.needs.rest)
	var deeds_before := _deeds(w, pc.id, 0)
	# A fresh foe takes them on while they lie there: no `woke {fight}`.
	var late = _person(w, "Raider", at + Vector2i(4, 2), ["club"], "aggressive", "melee", true)
	Combat.engage(w, defs, late, pc)
	var refused_cast := Commands.apply(w, defs, {"type": "cast", "spell": "firebolt", "target": foes[0].id})
	var refused_attack := Commands.apply(w, defs, {"type": "attack", "target": foes[0].id})
	var guard := {"over": 0, "n": 0}   # (the friend's charge each round: covered is said once a fight, so the guard is what shows it)
	_rounds(w, 24, keep, func(_i):
		if friend.alive and not friend.combat.is_empty():
			guard.n = int(guard.n) + 1
			if int(friend.combat.get("guard", -1)) == pc.id:
				guard.over = int(guard.over) + 1
		return "")
	var after := _deeds(w, pc.id, fell)
	var struck := _struck(w, pc.id, fell + 1)
	var said := _events(w, "covered", friend.id).filter(func(ev): return int(ev.data.get("for", -1)) == pc.id)
	var covered := [] if said.is_empty() or int(guard.n) == 0 or int(guard.over) * 2 < int(guard.n) else said
	var down_v := Team.exposure(w, defs, pc, [])
	print("  the friend stood over them %d of %d rounds after the collapse; their exposure lying there %.2f (DOWN_EXPOSED %.1f)" % [int(guard.over), int(guard.n), down_v, Team.DOWN_EXPOSED])
	var woke := _events(w, "woke", pc.id)
	print("  collapsed at %d (rest %.1f); before it: %d deeds; after: %s; struck %d times lying there; covered %d; woke %s; asleep %s; in the fight %s" % [
			fell, float(pc.needs.rest), deeds_before.size(), after, struck.size(), covered.size(), woke.map(func(ev): return ev.data), pc.action, not pc.combat.is_empty()])
	if deeds_before.is_empty():
		return "the player should have fought before the collapse"
	if not after.is_empty():
		return "a collapsed player acted in the fight: %s" % [after]
	if pc.pos != where:
		return "a collapsed player moved: %s -> %s" % [where, pc.pos]
	if pc.action == null or String(pc.action.type) != "sleep" or not bool(pc.action.get("forced", false)):
		return "the collapse should hold through the fight: %s" % [pc.action]
	if not woke.is_empty():
		return "the fight woke the collapsed player: %s" % [woke.map(func(ev): return ev.data)]
	if struck.is_empty():
		return "foes should still strike someone lying collapsed"
	if covered.is_empty():
		return "a friend in Protect should cover the collapsed player (stood over them %d of %d rounds)" % [int(guard.over), int(guard.n)]
	if down_v < Team.DOWN_EXPOSED:
		return "lying collapsed should count as exposed (%.2f)" % down_v
	if refused_cast == "" or refused_attack == "":
		return "a collapsed player's own cast and attack should be refused (%s / %s)" % [refused_cast, refused_attack]
	if pc.combat.is_empty():
		return "with foes on them, the collapsed player is still in the fight (a target)"
	return _problems(w)


# --- 2. a villager --------------------------------------------------------------------------------

## A villager fighting two raiders, their rest nearly gone; the player well away, out of it. Then the
## raiders are taken away: the villager's part of the fight ends, still asleep.
func a_collapsed_villager_takes_no_turn() -> String:
	var a := _wild(8002)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = w.pc_entity()
	pc.combat = {}
	var v = _person(w, "Tamsin", at, ["spear"], "aggressive", "melee")
	var foes := [_person(w, "Raider", at + Vector2i(1, 0), ["club"], "aggressive", "melee", true),
			_person(w, "Raider", at + Vector2i(2, 1), ["club"], "aggressive", "melee", true)]
	v.needs["rest"] = 0.05
	for f in foes:
		Combat.engage(w, defs, f, v)
	Combat.engage(w, defs, v, foes[0])
	var keep := {v.id: ["rest"]}
	var got := {"fell": -1, "where": null}
	_rounds(w, 40, keep, func(_i):
		if int(got.fell) < 0 and not _events(w, "collapsed", v.id).is_empty():
			got.fell = int(_events(w, "collapsed", v.id)[0].t)
			got.where = v.pos
			return "fell"
		return "")
	var fell: int = got.fell
	var where = got.where
	if fell < 0:
		return "the villager never collapsed (rest %.1f)" % float(v.needs.rest)
	var before := _deeds(w, v.id, 0)
	_rounds(w, 18, keep)
	var after := _deeds(w, v.id, fell)
	var struck := _struck(w, v.id, fell + 1)
	var woke := _events(w, "woke", v.id)
	print("  collapsed at %d; before: %d deeds; after: %s; struck %d times; woke %s; asleep %s" % [fell, before.size(), after, struck.size(), woke.size(), v.action])
	if before.is_empty():
		return "the villager should have fought before the collapse"
	if not after.is_empty():
		return "a collapsed villager acted: %s" % [after]
	if v.pos != where:
		return "a collapsed villager moved: %s -> %s" % [where, v.pos]
	if struck.is_empty():
		return "the raiders should still strike the villager lying there"
	if not woke.is_empty() or v.action == null or String(v.action.type) != "sleep":
		return "the fight woke the collapsed villager: %s" % [v.action]
	if v.combat.is_empty():
		return "with raiders on them, the villager is still in the fight"
	if Rouse.wake(w, defs, v, pc) or Rouse.refusal(w, pc, v) == "":
		return "a collapsed villager can't be shaken awake yet"
	# The raiders gone: the fight is over for them, the sleep goes on.
	for f in foes:
		f.combat = {}
		f.pos = at + Vector2i(30, 30)
		f.hostile = false
	_rounds(w, 3, keep)
	if not v.combat.is_empty():
		return "nothing at them, nobody near: the villager's part of the fight should end (%s)" % [v.combat]
	if v.action == null or String(v.action.type) != "sleep":
		return "the collapse goes on after the fight: %s" % [v.action]
	return _problems(w)


## Unchanged: someone asleep (not collapsed) set upon wakes at the blow, `woke {reason: fight}`.
func a_sleeper_is_still_woken_by_a_blow() -> String:
	var a := _wild(8003)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var v = _person(w, "Tamsin", at, ["spear"], "defensive", "melee")
	var f = _person(w, "Raider", at + Vector2i(1, 0), ["club"], "aggressive", "melee", true)
	v.needs["rest"] = 50.0
	Sleep.start(w, v, false)
	Combat.engage(w, defs, f, v)
	var woke := _events(w, "woke", v.id)
	if woke.is_empty() or String(woke[0].data.get("reason", "")) != "fight" or v.action != null:
		return "a sleeper set upon wakes for the fight (%s, %s)" % [woke.map(func(ev): return ev.data), v.action]
	# and a collapse that has slept off the worst can be woken again
	var u = _person(w, "Orrin", at + Vector2i(0, 2), ["spear"], "defensive", "melee")
	Sleep.start(w, u, true)
	u.needs["rest"] = Sleep.COLLAPSE_RECOVERY + 5.0
	if Sleep.out_cold(defs, u):
		return "a collapse slept off to %.0f rest is no longer out cold" % float(u.needs.rest)
	u.needs["rest"] = 10.0
	if not Sleep.out_cold(defs, u):
		return "a collapse under %.0f rest is out cold" % Sleep.COLLAPSE_RECOVERY
	print("  a sleeper set upon wakes (reason fight); a collapse is out cold until rest %.0f" % Sleep.COLLAPSE_RECOVERY)
	return ""


# --- 3. the default stance stops short ------------------------------------------------------------

## Protect · Magic (no card), ward and unweave known (15 rest each), a casting raider to unweave and
## friends under attack to ward: from rest 70, casting stops before rest would go under the default
## guard, and the player never collapses.
func the_default_wards_stop_short() -> String:
	var a := _wild(8004)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["spear"], ["ward", "unweave"], "protect", "magic")
	var friends := [_person(w, "Hale", at + Vector2i(1, 1), ["spear"], "defensive", "melee"),
			_person(w, "Bree", at + Vector2i(-1, 1), ["spear"], "defensive", "melee")]
	var foes := []
	for i in 3:
		var f = _person(w, "Raider", at + Vector2i(2 + i % 2, i - 1), ["club"], "aggressive", "melee", true)
		foes.append(f)
	var mage = _person(w, "Hedge-witch", at + Vector2i(4, 0), [], "aggressive", "magic", true)
	Magic.learn(w, defs, mage, "firebolt")
	mage.skills["magic"] = 30.0
	foes.append(mage)
	for i in foes.size():
		Combat.engage(w, defs, foes[i], friends[i % 2] if i < 3 else pc)
	pc.needs["rest"] = 70.0
	var low := [100.0]
	_rounds(w, 60, {pc.id: ["rest"]}, func(_i):
		low[0] = minf(low[0], float(pc.needs.rest))
		for x in friends:   # (warded or not, the friends are kept up: the wards are the point)
			x.hp = x.hp_max
		return "")
	var casts := _events(w, "cast", pc.id).map(func(ev): return [String(ev.data.get("spell", "")), float(ev.data.get("drain", 0.0))])
	var rest_casts := casts.filter(func(c): return c[0] in ["ward", "unweave"])
	print("  Protect · Magic from rest 70: %d ward/unweave casts, rest at its lowest %.1f (guard %.0f); collapsed %d" % [rest_casts.size(), low[0], Magic.DEFAULT_GUARD, _events(w, "collapsed", pc.id).size()])
	if rest_casts.size() < 2:
		return "the stance should have warded and unwoven while rest allowed: %s" % [casts]
	if low[0] < Magic.DEFAULT_GUARD - 1.0:
		return "the default stance cast rest down to %.1f, under its guard %.0f" % [low[0], Magic.DEFAULT_GUARD]
	if not _events(w, "collapsed", pc.id).is_empty():
		return "the default stance cast the player into a collapse"
	# and the rule itself: a ward is paid only while rest stays at the guard
	pc.needs["rest"] = Magic.DEFAULT_GUARD + 15.0
	var ok_at: bool = Magic.spared(defs, pc, "ward")
	pc.needs["rest"] = Magic.DEFAULT_GUARD + 14.0
	var no_at: bool = Magic.spared(defs, pc, "ward")
	if not ok_at or no_at:
		return "Magic.spared: a ward (15) at rest %.0f yes (%s), at %.0f no (%s)" % [Magic.DEFAULT_GUARD + 15.0, ok_at, Magic.DEFAULT_GUARD + 14.0, no_at]
	return _problems(w)


## Defensive · Magic, firebolt (15 warmth) and a longbow, warmth held where the bolts leave it: the
## bolts stop with warmth at the guard or above, and the bow takes over.
func the_default_bolt_stops_short_then_the_bow() -> String:
	var a := _wild(8005)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow"], ["firebolt"], "defensive", "magic")
	var f = _person(w, "Raider", at + Vector2i(4, 0), ["club"], "defensive", "melee", true)
	f.hp_max = 900
	f.hp = 900
	Combat.engage(w, defs, f, pc)
	pc.needs["warmth"] = 70.0
	var held := [70.0]
	_rounds(w, 24, {pc.id: ["warmth"]}, func(_i):
		f.pos = at + Vector2i(4, 0)   # (1.5: shot at, they'd charge: kept off, a mark to shoot at)
		held[0] = minf(held[0], float(pc.needs.warmth))
		pc.needs["warmth"] = held[0]   # (held: the day would warm them back up)
		return "")
	var by := {}
	var last_bolt := -1
	var first_bow := -1
	# 0.82: an arrow while the bolt is still gathering (its cooldown from the last) is the stance's
	# fallback by design, not the bolt given up: the first arrow counted is the first after that
	var gather := Magic.cooldown(defs, "firebolt") * int(defs.config.combat.round_seconds)
	for ev in _events(w, "attacked", pc.id):
		if bool(ev.data.get("burn", false)):
			continue   # (0.82: a modifier's burn, the bolt's after-effect)
		var m := String(ev.data.get("method", ""))
		by[m] = int(by.get(m, 0)) + 1
		if m == "magic":
			last_bolt = int(ev.t)
		elif m == "ranged" and first_bow < 0 and (last_bolt < 0 or int(ev.t) - last_bolt >= gather):
			first_bow = int(ev.t)
	print("  Defensive · Magic from warmth 70: %s; warmth at its lowest %.2f (guard %.0f)" % [by, held[0], Magic.DEFAULT_GUARD])
	if not by.has("magic"):
		return "with warmth to spare the stance throws its bolt (%s)" % [by]
	if held[0] < Magic.DEFAULT_GUARD - 1e-6:
		return "the default bolt took warmth to %.2f, under the guard %.0f" % [held[0], Magic.DEFAULT_GUARD]
	if not by.has("ranged") or first_bow < last_bolt:
		return "spent for the bolt, the stance falls back to the bow (%s, last bolt %d, first arrow %d)" % [by, last_bolt, first_bow]
	return _problems(w)


## A villager on Protect · Magic stops where a neighbour always has: above the weak stage.
func a_villager_stops_higher() -> String:
	var a := _wild(8006)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var v = _person(w, "Maud", at, ["spear"], "protect", "magic")
	Magic.learn(w, defs, v, "ward")
	v.skills["magic"] = 30.0
	var friends := [_person(w, "Hale", at + Vector2i(1, 1), ["spear"], "defensive", "melee"),
			_person(w, "Bree", at + Vector2i(-1, 1), ["spear"], "defensive", "melee")]
	var foes := [_person(w, "Raider", at + Vector2i(2, 0), ["club"], "aggressive", "melee", true),
			_person(w, "Raider", at + Vector2i(2, 2), ["club"], "aggressive", "melee", true)]
	for i in 2:
		Combat.engage(w, defs, foes[i], friends[i])
	Combat.engage(w, defs, v, foes[0])
	v.needs["rest"] = 80.0
	var low := [100.0]
	_rounds(w, 40, {v.id: ["rest"]}, func(_i):
		low[0] = minf(low[0], float(v.needs.rest))
		return "")
	var weak := Magic.weak_floor(defs.get_def("needs", "rest"))
	var wards := _events(w, "cast", v.id).size()
	print("  a villager on Protect · Magic from rest 80: %d casts, rest at its lowest %.1f (weak stage at %.0f)" % [wards, low[0], weak])
	if wards < 1:
		return "the villager should ward while rest allows"
	if low[0] <= weak:
		return "a villager's default casts stop above the weak stage (%.1f <= %.0f)" % [low[0], weak]
	return _problems(w)


# --- 4. a card of their own ---------------------------------------------------------------------

## A card with a firebolt in its near slot and no guard (0): left as set, it throws on past the
## default's guard, down to the deadly line's margin (Magic.survivable), and the card itself is
## unchanged.
func a_card_keeps_its_own_guard() -> String:
	var a := _wild(8007)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["longbow"], ["firebolt"], "defensive", "magic")
	var card := _card({"close": "stand", "near": {"use": "firebolt", "g": 0}, "else": "ranged"})
	var why := _use(w, card)
	if why != "":
		return why
	var kept: Dictionary = Cards.cards(pc)[0].duplicate(true)
	var f = _person(w, "Raider", at + Vector2i(4, 0), ["club"], "defensive", "melee", true)
	f.hp_max = 900
	f.hp = 900
	Combat.engage(w, defs, f, pc)
	pc.needs["warmth"] = 70.0
	var held := [70.0]
	_rounds(w, 24, {pc.id: ["warmth"]}, func(_i):
		f.pos = at + Vector2i(4, 0)   # (1.5: shot at, they'd charge: kept off, a mark to shoot at)
		held[0] = minf(held[0], float(pc.needs.warmth))
		pc.needs["warmth"] = held[0]
		return "")
	print("  a card's firebolt, guard 0, from warmth 70: warmth at its lowest %.2f (the default would stop at %.0f)" % [held[0], Magic.DEFAULT_GUARD])
	if held[0] >= Magic.DEFAULT_GUARD:
		return "a card set to no guard should cast past the default's (warmth %.2f)" % held[0]
	if held[0] <= 0.0:
		return "nothing casts into the deadly stage (warmth %.2f)" % held[0]
	if Cards.cards(pc)[0] != kept or int(pc.ai.get("card", -1)) != 0:
		return "the player's card was changed: %s -> %s" % [kept, Cards.cards(pc)[0]]
	return _problems(w)


# --- 5. the warning -----------------------------------------------------------------------------

func the_warning() -> String:
	var a := _wild(8008)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc = _player(w, at, ["spear"], ["ward", "unweave", "firebolt"], "protect", "magic")
	var f = _person(w, "Raider", at + Vector2i(3, 0), ["club"], "aggressive", "melee", true)
	Combat.engage(w, defs, f, pc)
	var said := func() -> Array: return FightLog.warning_words(defs, Cards.cast_warning(w, defs, pc))
	var rows := []
	# full: nothing to say
	rows.append(["full", said.call(), ""])
	# a ward from 50 leaves 35: exhausted
	pc.needs["rest"] = 50.0
	rows.append(["rest 50, Protect · Magic", said.call(), "One more Ward and you'll be exhausted."])
	# exhausted, and the default stance stops: too spent to cast
	pc.needs["rest"] = 35.0
	rows.append(["rest 35, Protect · Magic", said.call(), "Exhausted: too spent to cast."])
	# a card with a ward reaction and no guard still casts at 35: casting more could drop you
	_fill(pc)
	var why := _use(w, _card({"react": [{"when": "ally_unwarded", "do": "ward", "g": 0}], "near": {"use": "firebolt", "g": 0}, "else": "melee"}))
	if why != "":
		return why
	pc.needs["rest"] = 35.0
	rows.append(["rest 35, a card's unguarded ward", said.call(), "Exhausted. Casting more could drop you."])
	_fill(pc)
	pc.needs["warmth"] = 35.0
	rows.append(["warmth 35, a card's unguarded firebolt", said.call(), "Hypothermic. Casting more could kill you."])
	pc.needs["warmth"] = 50.0
	rows.append(["warmth 50, a card's unguarded firebolt", said.call(), "One more Firebolt and you'll be hypothermic."])
	# no spells in the stance: nothing to say however low
	Commands.apply(w, defs, {"type": "stance", "intent": "defensive", "method": "melee"})
	pc.ai["unweave_off"] = 1
	pc.needs["rest"] = 20.0
	rows.append(["rest 20, Defensive · Melee, unweave off", said.call(), ""])
	# collapsed in the fight
	Sleep.start(w, pc, true)
	rows.append(["collapsed", said.call(), "You've collapsed. You can't act until you wake."])
	for r in rows:
		print("  %s: \"%s\" (%d)" % [r[0], r[1][0], int(r[1][1])])
		if String(r[1][0]) != String(r[2]):
			return "%s: said \"%s\", want \"%s\"" % [r[0], r[1][0], r[2]]
	return ""
