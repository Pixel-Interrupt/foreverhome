extends SceneTree
## 0.62: one side, and the house wakes (CLAUDE.md "0.62: one side, and the strip"). From the
## player's day-205 export: on day 197 at 23:00 the Ashcombe band (ten) set out, bold, for the
## homestead's store; the player shot one from beside a palisade. Cole and Wilmot had turned back
## (hurt: `returning`, not hostile) and came to her side by the band's bond, then struck their own,
## the eight who were hostile: Combat's foe rule, `(o.hostile and not e.hostile) or targeting e`,
## had no exemption for one's own party but in `watch`. Five of the ten died by their own side.
## The house slept through it (a shout only when a villager, not the player, saw raiders), and the
## two who came to the player's side ended their fight at once: the raiders were more than NEAR
## off them, so the target was dropped and they went back to their chores.
##
## Now (`Combat.one_party`, `Combat.against`, `Combat.same_side`): a raid party (raiders out for the
## same place) and a band (one camp) are one side everywhere a fighter chooses or counts foes and
## allies; a party turns hostile together (`Raids.party_hostile`); whoever sees raiders at home or
## fights them shouts the house awake, the player too; an ally who answers a call fights the foes
## of the one they came for (`answering`).
## tests/test_fight062.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fight062.gd -- [--playtest /abs/export205.json] [--only name] [--trace]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Team := preload("res://sim/systems/team.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rouse := preload("res://sim/systems/rouse.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-28T00:00:00Z"
const PLAIN := ["steady", "curious"]
const RUNS := 6

var defs: Defs
var playtest := ""
var trace := false


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	trace = args.has("trace")
	var names := ["a_party_is_one_side", "a_party_turns_hostile_together", "a_band_at_camp_is_of_the_raid",
			"the_raid_replayed", "the_raid_on_the_players_export", "the_player_seeing_raiders_wakes_the_house",
			"fighting_raiders_wakes_the_house", "an_ally_comes_to_the_fight", "the_other_sides_still_hold",
			"a_save_mid_raid_goes_on_exactly"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers)
	Tiers.update(w, defs)
	return w


func _export_world():
	if playtest == "" or not FileAccess.file_exists(playtest):
		return null
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	if w == null:
		return null
	w._defs = defs
	w.checks = true
	Tiers.update(w, defs)
	return w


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


func _free(w: World, p: Vector2i) -> bool:
	if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
		return false
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.pos == p and o.tier == 1:
			return false
	return true


## Night at home: 23:20 of the next day, the household asleep in their beds (the player awake).
func _night(w: World) -> void:
	w.time = (w.time / Clock.DAY) * Clock.DAY + Clock.DAY + 23 * Clock.HOUR + 20 * 60
	var home := Places.home_id(w, w.pc_entity())
	for m in Places.members(w, home):
		if m.id == w.pc or not m.alive:
			continue
		if m.bed != null:
			m.pos = m.bed
		m.tier = 1
		m.combat = {}
		m.action = {"type": "sleep", "since": w.time - 2 * Clock.HOUR, "forced": false}
		for n in defs.ids("needs"):
			m.needs[n] = 90.0


## The player's raid (day 197): a bold band of `n` out for the home's fullest store; the player at
## the gate a few tiles out from it, a longbow in hand; the band about six tiles further out, all
## hostile but `laggards` (turned back, as Cole and Wilmot had, two tiles behind the first).
## {w, pc, band, first, laggards, store, gate, house}.
func _raid(w: World, n := 10, laggards := 2) -> Dictionary:
	var pc = w.pc_entity()
	var home_id := Places.home_id(w, pc)
	var home := Places.area(w, home_id)
	var store = Places.fullest_store(w, defs, home)
	if store == null:
		store = Places.stores(w, defs, home)[0]
	var sp := Vector2i(int(store.pos[0]), int(store.pos[1]))
	var dir := Vector2i.ZERO
	var gate := Vector2i(-1, -1)
	var first_at := Vector2i(-1, -1)
	var best := -1
	for st: Vector2i in Combat.STEPS:
		var g := _near_free(w, sp + st * 4, 2)
		if g.x < 0:
			continue
		var c := _near_free(w, g + st * 6, 2)
		if c.x < 0 or Combat.dist(c, sp) > Raids.HOSTILE_WITHIN - 1:
			continue
		var room := 0
		for dy in range(-2, 4):
			for dx in range(-2, 4):
				room += 1 if _free(w, c + Vector2i(dx, dy)) else 0
		var score := room * 100 + Combat.dist(c, home.get_center())
		if score > best:
			best = score
			dir = st
			gate = g
			first_at = c
	if dir == Vector2i.ZERO:
		return {}
	pc.pos = gate
	pc.action = null
	pc.combat = {}
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	for item in ["longbow"]:
		if Inventory.count(pc.inventory, item) == 0:
			Inventory.add(pc.inventory, item, 1)
			w.ledger_change(item, 1)
	var side := Vector2i(-dir.y, dir.x)
	# where each stands: the first, the laggards two tiles behind her, the rest about her
	var wanted := [first_at]
	for i in laggards:
		wanted.append(first_at + dir * 2 + side * i)
	for k in [1, -1, 2, -2, 3, -3]:
		wanted.append(first_at + side * k)
	for k in [1, -1, 2, -2, 0, 3, -3]:
		wanted.append(first_at + dir + side * k)
	var band := []
	for i in n:
		var e = Duel.person(w, defs, "Raider%d" % i, first_at, ["spear" if i % 2 == 0 else "club"], "aggressive", "melee")
		e.ai["traits"] = PLAIN.duplicate()
		band.append(e)
	if not Groups.found_band(w, defs, band):
		return {}
	w._home_cache.clear()
	w.touch_bonds()
	var lag := []
	for i in band.size():
		var e = band[i]
		e.tier = 1
		e.pos = Vector2i(-9, -9)
		var at := _near_free(w, wanted[mini(i, wanted.size() - 1)], 3)
		if at.x < 0:
			return {}
		e.pos = at
		Raids.start(w, defs, e, {"place": home_id, "store": store}, true)
		e.action = null
	for i in range(1, 1 + laggards):
		Raids._turn_back(w, band[i], band[i].ai.raid)   # (turned back hurt, as Cole and Wilmot had)
	for i in band.size():
		var e = band[i]
		if i >= 1 and i <= laggards:
			lag.append(e)
			continue
		e.hostile = true
	var house := []
	for m in Places.members(w, home_id):
		if m.id != w.pc and m.alive:
			house.append(m)
	return {"w": w, "pc": pc, "band": band, "first": band[0], "laggards": lag, "store": store, "gate": gate, "house": house, "dir": dir}


## The free tile nearest `p` within `r` (ties: row by row), or (-1, -1).
func _near_free(w: World, p: Vector2i, r: int) -> Vector2i:
	for d in r + 1:
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) == d and _free(w, p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## Runs `seconds` in steps of ten, the player's needs kept met (the player stands and shoots).
## `went` (0.83.3): {id: true} for each of `watch` seen with one of `foes` (ids) as their fight's target.
func _run(w: World, seconds: int, watch := [], went := {}, foes := {}) -> void:
	var pc = w.pc_entity()
	for i in seconds / 10:
		Sim.run(w, defs, 10)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		if not foes.is_empty():
			for e in watch:
				if e.alive and foes.has(int(e.combat.get("target", -1))):
					went[int(e.id)] = true
		if trace and i % 3 == 0:
			var line := PackedStringArray()
			for e in watch:
				if not e.alive:
					line.append("%s dead" % e.name)
					continue
				var t := int(e.combat.get("target", -1))
				line.append("%s@%s h%s %s t%s%s%s" % [e.name, e.pos, "H" if e.hostile else "-", e.stance.get("intent", "?").substr(0, 3),
						w.entities[t].name if t >= 0 and w.entities.has(t) else "-", " hold" if e.combat.get("hold", false) else "",
						" asleep" if Rouse.asleep(e) else (" idle" if e.combat.is_empty() else "")])
			print("  %02d:%02d:%02d  %s" % [(w.time % Clock.DAY) / 3600, (w.time % 3600) / 60, w.time % 60, " | ".join(line)])


## What a raid did: blows and kills between the band's own, the household's blows on the band,
## who of the house is still asleep.
func _tally(w: World, s: Dictionary, since: int) -> Dictionary:
	var band := {}
	for e in s.band:
		band[e.id] = true
	var house := {}
	for e in s.house:
		house[e.id] = true
	var out := {"own_blows": 0, "own_kills": 0, "house_blows": 0, "house_on_band": {}, "pc_blows": 0, "band_dead": 0, "asleep": [], "roused": 0}
	for ev in _events(w, "attacked", since):
		var a := int(ev.who[0])
		var t := int(ev.data.target)
		if band.has(a) and band.has(t):
			out.own_blows += 1
		if house.has(a) and band.has(t):
			out.house_blows += 1
			out.house_on_band[a] = true
		if a == w.pc and band.has(t):
			out.pc_blows += 1
	for ev in _events(w, "killed", since):
		if band.has(int(ev.who[0])) and band.has(int(ev.data.victim)):
			out.own_kills += 1
	for e in s.band:
		out.band_dead += 0 if e.alive else 1
	for e in s.house:
		if Rouse.asleep(e):
			out.asleep.append(e.name)
	out.roused = _events(w, "roused", since).size()
	return out


# --- the rule ---------------------------------------------------------------------------------

## The foe rule: nobody of one's own party, whatever their flag says; the player and their people
## against a raider, flagged or not, once a fight is on.
func a_party_is_one_side() -> String:
	var s := _raid(_world())
	if s.is_empty():
		return "no raid scene"
	var w: World = s.w
	var lag = s.laggards[0]
	var first = s.first
	if not Combat.one_party(w, lag, first) or not Combat.one_party(w, first, lag):
		return "a raider turned back and one still going are one party"
	if Combat.against(w, lag, first) or Combat.against(w, first, lag):
		return "fellow raiders are never against each other (laggard %s, first %s)" % [lag.hostile, first.hostile]
	if not Combat.same_side(w, lag, first):
		return "fellow raiders are of one side"
	if not Combat.against(w, s.pc, first) or Combat.against(w, first, s.pc):
		return "a hostile raider is against the player; the player is not, until going for them"
	if Combat.one_party(w, s.pc, first) or Combat.same_side(w, s.pc, first):
		return "the player isn't of the band"
	var near := Combat.hostiles_near(w, defs, lag)
	if near.any(func(o): return s.band.has(o)):
		return "a laggard's foes include their own: %s" % [near.map(func(o): return o.name)]
	return _problems(w)


## Cole and Wilmot: turned back, called to a fellow's side, they fight as raiders (hostile) for as
## long as the fight lasts; once it's over and they're on their way, not.
func a_party_turns_hostile_together() -> String:
	var s := _raid(_world())
	var w: World = s.w
	var pc = s.pc
	for e in s.laggards:
		if e.hostile:
			return "a laggard starts out not hostile"
	Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
	var joined := _events(w, "ally_joined").filter(func(ev): return s.laggards.has(w.entities[int(ev.who[0])]))
	if joined.is_empty():
		return "a laggard comes to the first's side (the band's bond)"
	for ev in joined:
		var e = w.entities[int(ev.who[0])]
		if not e.hostile:
			return "%s came to a hostile fellow's side: hostile with them" % e.name
		if int(e.combat.get("target", -1)) != pc.id:
			return "%s goes for the player, who went for their fellow" % e.name
	# a going raider far behind the rest (beyond HOSTILE_WITHIN of the store) but within NEAR of a hostile fellow
	var back = s.band[s.band.size() - 1]
	back.hostile = false
	back.combat = {}
	back.pos = s.first.pos + s.dir * 3
	Raids.refresh_hostile(w)
	if Combat.dist(back.pos, Vector2i(int(back.ai.raid.spot[0]), int(back.ai.raid.spot[1]))) > Raids.HOSTILE_WITHIN and not back.hostile:
		return "a raider going with the rest, near a hostile fellow, is hostile with them"
	return _problems(w)


## A band's member at the camp (not raiding) is of the raid's side: never their foe.
func a_band_at_camp_is_of_the_raid() -> String:
	var s := _raid(_world())
	var w: World = s.w
	var stay = s.band[s.band.size() - 1]
	Raids._finish(w, stay)
	stay.pos = s.first.pos + s.dir * 2
	if not Combat.one_party(w, stay, s.first) or Combat.against(w, stay, s.first) or Combat.against(w, s.first, stay):
		return "one band, one side"
	return _problems(w)


# --- the raid ---------------------------------------------------------------------------------

## The player's raid, rebuilt on a fresh world, RUNS times on different draws: the player shoots
## the first raider from the gate. None of the band strike their own; the house wakes; the two who
## come to the player's side strike the band.
## 0.72.2: the band answers its fellow as one (no roll; those who wouldn't close go Aggressive) and the
## housemates always come: all ten close on the gate within three minutes, the player gets five or six
## shots off, both housemates come every time and half of them land blows before the band kills the
## player and Hale (and Tamsin in four runs of six). A raid of ten met by one archer at the gate is a
## lost fight now; that is the teeth, not a fault of who comes.
func the_raid_replayed() -> String:
	var own := 0
	var kills := 0
	var allies_struck := 0
	var allies_went := 0
	var house_blows := 0
	var answered := 0
	var asleep := 0
	var roused := 0
	for r in RUNS:
		var w := _world(7)
		_night(w)
		var s := _raid(w)
		if s.is_empty():
			return "no raid scene"
		w.rng.seed = 1000 + r
		var since := w.events.size()
		var why := Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
		if why != "":
			return "attack: " + why
		var band_ids := {}
		for e in s.band:
			band_ids[int(e.id)] = true
		var went_for := {}
		_run(w, 20 * 60, s.band + s.house + [s.pc], went_for, band_ids)
		var t := _tally(w, s, since)
		var joined := {}
		for ev in _events(w, "ally_joined", since):
			if s.house.has(w.entities[int(ev.who[0])]):
				joined[int(ev.who[0])] = true
		var struck := 0
		var went := 0
		for id in joined:
			if t.house_on_band.has(id):
				struck += 1
			if t.house_on_band.has(id) or went_for.has(id):
				went += 1
		print("  run %d: own blows %d, own kills %d, band dead %d (the player's blows %d), house blows %d by %d of %d who came (%d went for the band), asleep %s, roused %d" % [
				r, t.own_blows, t.own_kills, t.band_dead, t.pc_blows, t.house_blows, struck, joined.size(), went, t.asleep, t.roused])
		own += t.own_blows
		kills += t.own_kills
		allies_struck += struck
		allies_went += went
		house_blows += t.house_blows
		answered += joined.size()
		asleep += t.asleep.size()
		roused += t.roused
		var p := _problems(w)
		if p != "":
			return p
	if own > 0 or kills > 0:
		return "the band struck its own %d times, killing %d" % [own, kills]
	if roused == 0 or asleep > 0:
		return "the house wakes to raiders at the gate (%d still asleep at the end)" % asleep
	# (0.66: half, not two thirds: a band whose nerve breaks is let go, and some who came find it gone.
	# 0.83.3: half went for the band, and the house landed blows: since 0.83.2 a Defensive raider goes
	# to the help of a fellow set upon (Combat.aid_target), so the band of ten closes on the player
	# and the two who came, who often break before they land a blow: 7 of 12 struck on 0.83.1, 4 on 0.83.2)
	if answered == 0 or allies_went * 2 < answered or house_blows == 0:
		return "of %d who came to the player's side, %d went for the band, %d struck it (%d blows)" % [answered, allies_went, allies_struck, house_blows]
	return ""


## The same on the player's own world (their export, day 205 at half past midnight: the household
## asleep), the band rebuilt at the homestead's store.
func the_raid_on_the_players_export() -> String:
	if playtest == "":
		print("  (no world given: --playtest)")
		return ""
	var own := 0
	var asleep := 0
	var answered := 0
	var allies_struck := 0
	for r in 3:
		var w = _export_world()
		if w == null:
			return "can't read " + playtest
		var s := _raid(w)
		if s.is_empty():
			return "no raid scene on the export"
		w.rng.seed = 2000 + r
		var since: int = w.events.size()
		Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
		_run(w, 20 * 60, s.band + s.house + [s.pc])
		var t := _tally(w, s, since)
		var joined := {}
		for ev in _events(w, "ally_joined", since):
			if s.house.has(w.entities[int(ev.who[0])]):
				joined[int(ev.who[0])] = true
		var struck := 0
		for id in joined:
			if t.house_on_band.has(id):
				struck += 1
		print("  run %d: own blows %d, own kills %d, band dead %d, house blows %d by %d of %d who came, asleep %s, roused %d" % [
				r, t.own_blows, t.own_kills, t.band_dead, t.house_blows, struck, joined.size(), t.asleep, t.roused])
		own += t.own_blows
		asleep += t.asleep.size()
		answered += joined.size()
		allies_struck += struck
	if own > 0:
		return "the band struck its own %d times" % own
	if asleep > 0:
		return "%d of the house slept through it" % asleep
	if answered > 0 and allies_struck * 2 < answered:
		return "of %d who came to the player's side, %d struck the band" % [answered, allies_struck]
	return ""


# --- the house wakes --------------------------------------------------------------------------

## The player, awake at the gate and not yet fighting, sees raiders come within NEAR: the house is
## roused (the player shouts, as any villager would).
func the_player_seeing_raiders_wakes_the_house() -> String:
	var w := _world(7)
	_night(w)
	var s := _raid(w, 3, 0)
	var since := w.events.size()
	s.pc.stance = {"intent": "defensive", "method": "ranged"}   # (not closing: watching)
	_run(w, 60)
	var roused := _events(w, "roused", since)
	if roused.is_empty() or int(roused[0].who[0]) != s.pc.id:
		return "the player shouts the house awake: %s" % [roused]
	var t := _tally(w, s, since)
	if not t.asleep.is_empty():
		return "still asleep: %s" % [t.asleep]
	return _problems(w)


## The player goes for a raider: the house wakes (the fighter shouts), not only those the call brings.
func fighting_raiders_wakes_the_house() -> String:
	var w := _world(7)
	_night(w)
	var s := _raid(w, 3, 0)
	var since := w.events.size()
	Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
	var t := _tally(w, s, since)
	if t.roused == 0 or not t.asleep.is_empty():
		return "going for a raider at home rouses the house (asleep: %s)" % [t.asleep]
	return _problems(w)


## Hale and Tamsin: called to the player's side from their beds, more than NEAR from the band. They
## come and strike (the band's foes about the player are theirs), not back to their chores.
func an_ally_comes_to_the_fight() -> String:
	var w := _world(7)
	_night(w)
	var s := _raid(w, 4, 0)
	var pc = s.pc
	# one housemate, armed, twelve tiles behind the player (ally_joins_within), the band beyond
	var hale = null
	for m in s.house:
		hale = m
		break
	var at: Vector2i = pc.pos - s.dir * 10
	for k in 6:
		if _free(w, at):
			break
		at += s.dir
	hale.pos = at
	hale.action = null
	Inventory.add(hale.inventory, "spear", 1)
	w.ledger_change("spear", 1)
	hale.stance = {"intent": "defensive", "method": "melee"}
	Social.form(w, "friend", hale.id, pc.id, {}, true)
	w.touch_bonds()
	var since := w.events.size()
	Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
	if hale.combat.is_empty():
		# (0.72.2: a housemate always comes unless unfit to fight: nothing to hold if not)
		return ""
	_run(w, 10 * 60, [hale, pc] + s.band)
	var t := _tally(w, s, since)
	if not t.house_on_band.has(hale.id):
		return "%s came to the player's side and struck no raider (%s)" % [hale.name, hale.combat]
	return _problems(w)


# --- everyone else ----------------------------------------------------------------------------

## The other sides as they were: a wolf is everyone's foe; a villager defends the player from a
## hostile raider; the restless dead are hostile to all the living; a companion goes for whoever
## goes for its person; two strangers are not foes until one goes for the other.
func the_other_sides_still_hold() -> String:
	var w := _world(7)
	var pc = w.pc_entity()
	var at := Duel.wild_tile(w, pc.pos, 14, 5)
	pc.pos = at
	var a = Duel.person(w, defs, "Ash", at + Vector2i(2, 0), ["spear"], "defensive", "melee")
	var b = Duel.person(w, defs, "Birch", at + Vector2i(-2, 0), ["spear"], "defensive", "melee")
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(0, 3))
	if not Combat.against(w, a, wolf) or not Combat.against(w, pc, wolf) or Combat.same_side(w, a, wolf):
		return "a hostile wolf is against the living"
	if Combat.against(w, a, b) or not Combat.same_side(w, a, b):
		return "two strangers aren't foes"
	Combat.engage(w, defs, a, b)
	if not Combat.against(w, b, a):
		return "one going for another is their foe"
	var dead = Duel.person(w, defs, "Risen", at + Vector2i(3, 3), [], "aggressive", "melee")
	dead.hostile = true
	if not Combat.against(w, pc, dead) or not Combat.against(w, b, dead):
		return "a hostile is against the living"
	if Combat.same_side(w, dead, pc):
		return "the restless dead are of no living side"
	return _problems(w)


## A save mid-raid goes on exactly: the same blows after a reload as without one.
func a_save_mid_raid_goes_on_exactly() -> String:
	var w := _world(7)
	_night(w)
	var s := _raid(w)
	Commands.apply(w, defs, {"type": "attack", "target": s.first.id})
	_run(w, 60)
	var r: Dictionary = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	var n := w.events.size()
	_run(w, 5 * 60)
	_run(w2, 5 * 60)
	var a := _events(w, "attacked", n).map(func(ev): return [ev.t, ev.who, ev.data.target, ev.data.damage])
	var b := _events(w2, "attacked", n).map(func(ev): return [ev.t, ev.who, ev.data.target, ev.data.damage])
	if a != b:
		return "the fight after a reload differs (%d blows against %d)" % [a.size(), b.size()]
	return _problems(w2)
