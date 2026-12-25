extends SceneTree
## 0.72.2: a band fights as a band (playtest: "last fight was weird, half the band didn't
## participate"). The player led the household out against a refused band at its camp and shot one
## of them: eight of the band's people beside him were called "oath-breakers" and stood by for the
## rest of the fight (a coin flip on their regard for a leader they had met that morning, then an
## hour kept out of it); the eight who came were turned to Protect and, nobody being flagged hostile,
## took the household's archers for friends: they guarded and covered them, while those archers shot
## them down; the band's Defensive leader held its frame at the camp; and three of those who had stood
## by were picked off one at a time after the band scattered, each read as an unprovoked assault.
##
## Scenarios (tests/test_fight0721.py runs it; PASS/FAIL each, then "ALL PASS" or "FAILED n"):
##  - the_camp_fights_as_one: a band of nine at its camp, refused, the player's household (two bows,
##    a firebolt, a spear) led out against it seven tiles off, the player shoots one. Everyone of the
##    band within reach and fit to fight comes at once; nobody is an oath-breaker (not those beyond
##    reach, not the badly hurt one, not anyone there); nobody of the band covers one of the household;
##    eight in ten of those who come close on the household by two tiles or strike (or fall, or break,
##    first), and the band lands blows (seven tiles in, under two bows and a firebolt, it is often broken
##    before it gets there: the household isn't made weaker for this); the band's nerve still breaks under its losses.
##  - two_sides_by_whom_they_go_for: a band and a household, nobody flagged hostile: once either goes
##    for one of the other, they are two sides (the band had guarded and covered the household's
##    archers as friends), for either side alike.
##  - a_committed_band_never_waits_in_a_wall: a refused band's leader chooses an attacking formation
##    (never a shield wall) when its people fight the place's.
##  - a_scattered_band_is_still_a_foe: once the band is beaten or scattered by day, going for one of
##    those still about is no unprovoked assault.
##  - a_housemate_comes_a_friend_by_regard: a housemate always comes to the side of one of theirs (the
##    designer: "Housemates should always come, no reason for it to be a 50% roll"), even thinking
##    nothing of them, with no broken word; a friend from another village still comes by the honour
##    roll on regard, and a refusal is still a broken word.
##
##   godot --headless --path game --script res://tools/check_fight0721.gd -- [names...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Social := preload("res://sim/systems/social.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")

const RUNS := 3
const FIGHT_MINUTES := 15
const AWAY := 20        # tiles from the one struck: beyond ally_joins_within (12)
const CLOSED_BY := 2    # tiles nearer the player's side than where they stood: they went at them

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_camp_fights_as_one", "two_sides_by_whom_they_go_for", "a_committed_band_never_waits_in_a_wall",
			"a_scattered_band_is_still_a_foe", "a_housemate_comes_a_friend_by_regard"]:
		if not OS.get_cmdline_user_args().is_empty() and not name in OS.get_cmdline_user_args():
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})   # (0.97: these fights were written round the player as the head who founded home)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	return w


func _keep_well(w: World, people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		if w.events[i].kind == kind:
			out.append(w.events[i])
	return out


func _give(w: World, e, item: String) -> void:
	if Inventory.count(e.inventory, item) == 0:
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)


func _free(w: World, p: Vector2i) -> bool:
	if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
		return false
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.pos == p and o.tier == 1:
			return false
	return true


## The free tile nearest `p` within `r`, or (-1, -1).
func _near_free(w: World, p: Vector2i, r: int) -> Vector2i:
	for d in r + 1:
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) == d and _free(w, p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## A free tile `d` tiles from `from` (Chebyshev), on any side, or (-1, -1).
func _ring_free(w: World, from: Vector2i, d: int) -> Vector2i:
	for k in 8 * d:
		var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
		var v: Vector2i = from + dirs[k % 8] * d + Vector2i(k / 8 * (1 if k % 2 == 0 else -1), 0)
		if Combat.dist(v, from) == d and _free(w, v):
			return v
	return Vector2i(-1, -1)


## The homestead comfortable, a greedy band of `n` camped, its demand come and refused (struck by
## night, so the day is the sally's); [on] or [why not].
func _refused_band(w: World, n: int) -> Array:
	var st = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(st.storage, "coin", 300)
	w.ledger_change("coin", 300)
	Inventory.add(st.storage, "dried_meat", 90)
	w.ledger_change("dried_meat", 90)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {"n": n}):
		return ["the greedy band should have come"]
	var pc := w.pc_entity()
	for i in 40:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc])
		if pc.ai.has("petition") and not String(pc.ai.petition.get("kind", "")) in ["greedy", "revenge", "pursuers"]:
			pc.ai.erase("petition")   # 0.99: another's ask first (a settler, a friend's lesson): not this check's
			continue
		if pc.ai.has("petition"):
			break
	if not pc.ai.has("petition"):
		return ["the band's demand should come"]
	if Commands.apply(w, defs, {"type": "petition", "choice": "refuse"}) != "":
		return ["refusing should work"]
	var on := {}
	for o in Story.state(w, "homestead").get("on", []):
		if o.has("g"):
			on = o
	if on.is_empty():
		return ["a band of people"]
	on["by"] = "night"
	on["strike"] = load("res://sim/systems/strike.gd").next_night(defs, w.time)
	return [on]


## The band's stances as the playtest's band had them: Defensive with spear or club, two Aggressive,
## one Protect (the hedge mage's, as Clemence was); their weapons given.
const BAND_STANCES := [["defensive", "melee"], ["defensive", "melee"], ["aggressive", "melee"], ["defensive", "melee"],
		["protect", "melee"], ["defensive", "melee"], ["aggressive", "melee"], ["defensive", "melee"], ["defensive", "melee"]]

func _set_band(w: World, band: Array) -> void:
	for i in band.size():
		var e = band[i]
		e.stance = {"intent": BAND_STANCES[i % BAND_STANCES.size()][0], "method": BAND_STANCES[i % BAND_STANCES.size()][1]}
		_give(w, e, "spear" if i % 2 == 0 else "club")
		e.tier = 1
		e.action = null
		e.combat = {}
		e.hp = e.hp_max
		e.wounds = 0
		e.ai["no_fight_until"] = 0
		var year := Clock.year_seconds(defs.config.calendar)
		if w.time - int(e.born) < 20 * year:
			e.born = w.time - 24 * year   # (grown: a band drawn with a youngster at its head fights without them)


## The household as the playtest's: the player Aggressive with a longbow and firebolt, Hale Protect
## with a longbow, Tamsin Defensive with a spear (holding her ground: the band must come to her). Armed,
## awake, well.
func _set_house(w: World) -> Array:
	var pc := w.pc_entity()
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	_give(w, pc, "longbow")
	Magic.learn(w, defs, pc, "firebolt")
	pc.skills["ranged"] = maxf(6.0, float(pc.skills.get("ranged", 0.0)))
	pc.skills["magic"] = maxf(6.0, float(pc.skills.get("magic", 0.0)))
	var house := []
	var kit := {"Hale": [["protect", "ranged"], "longbow"], "Tamsin": [["defensive", "melee"], "spear"]}
	for m in Places.members(w, "homestead"):
		if m == pc or not m.alive:
			continue
		var k: Array = kit.get(m.name, [["defensive", "ranged"], "longbow"])
		m.stance = {"intent": k[0][0], "method": k[0][1]}
		_give(w, m, String(k[1]))
		m.skills["ranged"] = maxf(4.0, float(m.skills.get("ranged", 0.0)))
		m.tier = 1
		m.action = null
		m.combat = {}
		m.hp = m.hp_max
		m.wounds = 0
		house.append(m)
	_keep_well(w, [pc] + house)
	return house


# --- the camp, sallied against --------------------------------------------------------------

func the_camp_fights_as_one() -> String:
	var why := []
	var reach := 0
	var came := 0
	var joined_struck := 0
	var joined_closed := 0
	var stood := []
	var joined := 0
	var band_blows := 0
	var broke := 0
	var fell := 0
	var oaths := 0
	var runs_with_blows := 0
	for r in RUNS:
		var w := _world(7 + r)
		var got := _refused_band(w, 9)
		if got.size() == 1 and got[0] is String:
			return got[0]
		var on: Dictionary = got[0]
		var band: Array = Story._alive_members(w, on)
		if band.size() < 9:
			return "a band of nine (%d)" % band.size()
		_set_band(w, band)
		var house := _set_house(w)
		var pc := w.pc_entity()
		if Commands.apply(w, defs, {"type": "lead_out"}) != "":
			return "leading out should work"
		# The camp: the band's people about its fire, two of them twenty tiles off (out gathering),
		# one of those at the camp badly hurt. The player and the household seven tiles from it.
		var lead = w.entities.get(int(on.get("lead", -1)))
		var others := band.filter(func(b): return b != lead)
		var first = others[0]                       # the one the player shoots (not the leader)
		var camp: Vector2i = first.pos
		var away := [others[-1], others[-2]]
		var hurt = others[1]
		for b in band:
			b.pos = Vector2i(-9, -9)
		first.pos = _near_free(w, camp, 2)
		camp = first.pos
		for b in band:
			if b == first or away.has(b):
				continue
			b.pos = _near_free(w, camp, 3)
		for b in away:
			b.pos = _ring_free(w, camp, AWAY)
			if b.pos.x < 0:
				return "no room twenty tiles off"
		hurt.hp = 1   # (Sally.badly_hurt: under half)
		pc.pos = _ring_free(w, camp, 7)
		if pc.pos.x < 0:
			return "no room for the player"
		for h in house:
			h.pos = _near_free(w, pc.pos, 2)
		_keep_well(w, band)
		var since := w.events.size()
		if Commands.apply(w, defs, {"type": "attack", "target": first.id}) != "":
			return "the player's attack should be taken"
		var within := int(defs.config.combat.ally_joins_within)
		var at_once := {}
		var at := {}
		for b in band:
			at[b.id] = Combat.dist(b.pos, first.pos)
			if b == first:
				continue
			var near: bool = Combat.dist(b.pos, first.pos) <= within
			if near and b != hurt and Combat.fit_to_fight(w, defs, b):
				reach += 1
				if b.combat.has("target"):
					came += 1
					at_once[b.id] = true
				else:
					why.append("run %d: %s, %d tiles from %s and fit, should come at once" % [r, b.name, at[b.id], first.name])
			elif b.combat.has("target"):
				why.append("run %d: %s (%s) shouldn't be called" % [r, b.name, "badly hurt" if b == hurt else ("%d tiles off" % at[b.id] if not near else "unfit to fight")])
		# how near each who came got to the player's side (closing: they went at them)
		var foes_now := [pc] + house
		var start_d := {}
		var least_d := {}
		for id in at_once:
			var b = w.entities[id]
			start_d[id] = foes_now.map(func(h): return Combat.dist(h.pos, b.pos)).min()
			least_d[id] = start_d[id]
		for i in FIGHT_MINUTES * 6:
			Sim.run(w, defs, 10)
			for id in at_once:
				var b = w.entities[id]
				if b.alive and b.pos != null and not (b.combat.get("panic", false) or b.combat.get("flight", false)):
					var alive_foes := foes_now.filter(func(h): return h.alive and h.pos != null)
					if not alive_foes.is_empty():
						least_d[id] = mini(int(least_d[id]), alive_foes.map(func(h): return Combat.dist(h.pos, b.pos)).min())
			pc.hp = pc.hp_max
			pc.wounds = 0
			_keep_well(w, [pc])
		var ids := {}
		for b in band:
			ids[b.id] = b
		var n_oaths := 0
		for ev in _events(w, "obligation_broken", since):
			if ids.has(int(ev.who[0])):
				var b = ids[int(ev.who[0])]
				n_oaths += 1
				why.append("run %d: %s called an oath-breaker (%s; %d tiles from %s at the first blow%s)" % [r, b.name, ev.data.type, at[b.id], first.name,
						", badly hurt" if b == hurt else ""])
		oaths += n_oaths
		for ev in _events(w, "covered", since):
			if ids.has(int(ev.who[0])) and not ids.has(int(ev.who[1])):
				why.append("run %d: %s of the band covered %s, of the household" % [r, ids[int(ev.who[0])].name, w.entities[int(ev.who[1])].name])
		var struck := {}
		var n_blows := 0
		for ev in _events(w, "attacked", since):
			if ids.has(int(ev.who[0])) and not ids.has(int(ev.data.target)):
				struck[int(ev.who[0])] = true
				n_blows += 1
		band_blows += n_blows
		if n_blows > 0:
			runs_with_blows += 1
		var js := 0
		var jc := 0
		for id in at_once:
			joined += 1
			if struck.has(id):
				joined_struck += 1
				js += 1
			var b = w.entities[id]
			var out_of_it: bool = not b.alive or _events(w, "morale_broke", since).any(func(ev): return int(ev.who[0]) == id)
			if struck.has(id) or out_of_it or int(least_d[id]) <= maxi(1, int(start_d[id]) - CLOSED_BY):
				joined_closed += 1
				jc += 1
			else:
				stood.append("run %d: %s came and stayed %d tiles off (from %d)" % [r, w.entities[id].name, least_d[id], start_d[id]])
		var nb := _events(w, "morale_broke", since).filter(func(ev): return ids.has(int(ev.who[0]))).size()
		broke += nb
		var nf := band.filter(func(b): return not b.alive).size()
		fell += nf
		print("  run %d: %d of %d in reach came at once, %d of them closed, %d struck; %d blows by %d of the band; oath-breakers %d; covered %d; band broke %d, fell %d; house %s" % [
				r, at_once.size(), reach, jc, js, n_blows, struck.size(), n_oaths,
				_events(w, "covered", since).filter(func(ev): return ids.has(int(ev.who[0]))).size(), nb, nf,
				house.map(func(h): return "%s %s" % [h.name, "dead" if not h.alive else "hp %d" % h.hp])])
		var bad := _problems(w)
		if bad != "":
			why.append(bad)
	print("  in all: %d of %d in reach came; of %d who came %d closed, %d struck; %d blows; %d oath-breakers; broke %d, fell %d" % [
			came, reach, joined, joined_closed, joined_struck, band_blows, oaths, broke, fell])
	if not why.is_empty():
		return "; ".join(why.slice(0, 4)) + (" (+%d more)" % (why.size() - 4) if why.size() > 4 else "")
	if joined_closed * 10 < joined * 8:
		return "of %d who came, %d closed: %s" % [joined, joined_closed, "; ".join(stood.slice(0, 4))]
	if runs_with_blows == 0:
		return "the band never struck a blow (%d runs)" % RUNS   # (before: none in any run, nor in the playtest's twelve minutes)
	if broke == 0:
		return "the band's nerve should still break under its losses (broke 0, fell %d)" % fell
	return ""


# --- two sides, by whom they go for --------------------------------------------------------------

## Two of a band and two of a household, nobody flagged hostile (a sally on a camp). Once the
## household goes for one of the band, the band's other is no friend of the household's (it covered
## them and guarded them before), and once the band goes for one of the household, neither is the
## household's other. Team's allies follow (a Protect fighter's charge, covering, waiting on a friend).
func two_sides_by_whom_they_go_for() -> String:
	var w := _world(31)
	var Team = load("res://sim/systems/team.gd")
	var house := Places.members(w, "homestead").filter(func(m): return m != w.pc_entity() and m.alive)
	if house.size() < 2:
		return "two housemates"
	var h1 = house[0]
	var h2 = house[1]
	var Duel = load("res://tools/duel_lib.gd")
	var at: Vector2i = _near_free(w, h1.pos, 3)
	var b1 = Duel.person(w, defs, "Bandit0", at, ["club"], "protect", "melee", {}, 4.0)
	var b2 = Duel.person(w, defs, "Bandit1", at, ["club"], "aggressive", "melee", {}, 4.0)
	if not Groups.found_band(w, defs, [b1, b2]):
		return "a band of two"
	w._home_cache.clear()
	w.touch_bonds()
	for e in [h1, h2, b1, b2]:
		e.tier = 1
		e.action = null
		e.combat = {}
		e.hostile = false
		e.pos = Vector2i(-9, -9)
	for e in [h1, h2, b1, b2]:
		e.pos = _near_free(w, at, 2)
	if not Combat.one_party(w, b1, b2) or Combat.one_party(w, b1, h1):
		return "the band is one party and the household isn't of it"
	if not Combat.same_side(w, b2, h2):
		return "nobody going for anyone, nobody flagged: one side, as before"
	# the household's Hale goes for one of the band
	h1.combat = {"target": b1.id}
	b1.combat = {"target": h1.id}
	b2.combat = {"next": w.time}
	h2.combat = {"next": w.time}
	if Combat.same_side(w, b2, h1):
		return "going for one of the band, the household's fighter is no friend of the band's other"
	if Team.allies(w, b2).has(h1):
		return "the band's other counts the household's fighter as an ally"
	if not Combat.same_side(w, b1, b2) or not Team.allies(w, b2).has(b1):
		return "the band's two are one side"
	# the band goes for the household
	b2.combat["target"] = h1.id
	if Combat.same_side(w, b2, h2) or Team.allies(w, b2).has(h2):
		return "going for one of the household, the band's fighter is no friend of the household's other"
	if not Combat.same_side(w, h1, h2) or not Team.allies(w, h2).has(h1):
		return "the household's two are one side"
	return ""


# --- the band's formation ---------------------------------------------------------------------

func a_committed_band_never_waits_in_a_wall() -> String:
	var w := _world(7)
	var got := _refused_band(w, 6)
	if got.size() == 1 and got[0] is String:
		return got[0]
	var on: Dictionary = got[0]
	var band: Array = Story._alive_members(w, on)
	for e in band:
		e.stance = {"intent": "defensive", "method": "melee"}   # (every one a guard: a shield wall, if it waits)
		_give(w, e, "spear")
		e.tier = 1
	var lead = w.entities.get(int(on.get("lead", -1)))
	if lead == null:
		return "a leader"
	var F = load("res://sim/systems/formations.gd")
	var k: String = F.choose(w, defs, lead, [w.pc_entity()], false)
	if k == "shield_wall" or k == "ring" or k == "skirmish":
		return "a refused band facing the place's people waits in a %s" % k
	return _problems(w)


# --- after the fight --------------------------------------------------------------------------

func a_scattered_band_is_still_a_foe() -> String:
	var w := _world(7)
	var got := _refused_band(w, 4)
	if got.size() == 1 and got[0] is String:
		return got[0]
	var on: Dictionary = got[0]
	var band: Array = Story._alive_members(w, on)
	var pc := w.pc_entity()
	Story.broken_by_day(w, defs, "homestead", on, "scattered")
	if String(on.get("stage", "")) != "leaving":
		return "the band should be leaving (%s)" % on.get("stage", "")
	var m = band[-1]
	m.tier = 1
	pc.pos = _near_free(w, m.pos, 2)
	_give(w, pc, "spear")
	if Combat.unprovoked(w, pc, m):
		return "going for one of a band that just fought the place is no unprovoked assault"
	var since := w.events.size()
	Combat.engage(w, defs, pc, m)
	if not _events(w, "assaulted", since).is_empty():
		return "recorded as an assault: %s" % [_events(w, "assaulted", since)]
	return _problems(w)


func a_housemate_comes_a_friend_by_regard() -> String:
	# Twelve attacks on one of the homestead: a housemate beside them who thinks nothing of them comes
	# every time, with no broken word; a friend from Brackenford, at regard 0, is the honour roll: some
	# come and some don't, and a refusal is a broken word.
	var mate_came := 0
	var mate_broke := 0
	var came := 0
	var broke := 0
	for r in 12:
		var w := _world(30 + r)
		var pc := w.pc_entity()
		var house := Places.members(w, "homestead").filter(func(m): return m != pc and m.alive)
		var away := Places.members(w, "brackenford").filter(func(m): return m.alive)
		var a = house[0]
		var mate = house[1]
		var friend = away[0]
		var at: Vector2i = _ring_free(w, pc.pos, 25)
		a.pos = at
		mate.pos = _near_free(w, at, 3)
		friend.pos = _near_free(w, at + Vector2i(0, 2), 3)
		var x = load("res://tools/duel_lib.gd").person(w, defs, "Stranger", _near_free(w, at, 2), ["club"], "aggressive", "melee")
		x.tier = 1
		for h in [a, mate, friend]:
			h.tier = 1
			h.action = null
			h.combat = {}
			h.stance = {"intent": "defensive", "method": "melee"}
			_give(w, h, "spear")
		if not Social.bonds_between(w, friend.id, a.id).any(func(b): return b.type == "friend"):
			Social.form(w, "friend", friend.id, a.id, {}, true)
		w.touch_bonds()
		Social.shift(w, friend.id, a.id, -Social.opinion(w, friend.id, a.id))   # (regard 0: a coin flip)
		Social.shift(w, mate.id, a.id, -Social.opinion(w, mate.id, a.id))       # (a housemate who thinks nothing of them)
		var since := w.events.size()
		Combat.engage(w, defs, x, a)
		var broken := _events(w, "obligation_broken", since)
		if mate.combat.has("target"):
			mate_came += 1
		mate_broke += broken.filter(func(ev): return int(ev.who[0]) == mate.id).size()
		if friend.combat.has("target"):
			came += 1
		broke += broken.filter(func(ev): return int(ev.who[0]) == friend.id).size()
	print("  12 attacks: a housemate at regard 0 came %d, broke their word %d; a friend from elsewhere at regard 0 came %d, broke their word %d" % [mate_came, mate_broke, came, broke])
	if mate_came != 12 or mate_broke != 0:
		return "a housemate always comes to one of theirs (came %d of 12, broke their word %d)" % [mate_came, mate_broke]
	if came == 0 or broke == 0 or came + broke != 12:
		return "a friend's call should still be a roll on regard (came %d, broke %d of 12)" % [came, broke]
	return ""
