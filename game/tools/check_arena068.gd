extends SceneTree
## 0.68: the Arena playtest's second round (sim/systems/team.gd's side on the attack,
## sim/systems/arena.gd), headless.
##  - a band coming to attack into archers doesn't stand in their reach one at a time: it gathers out
##    of reach, then goes in together, at the run (in the Arena and in a real world alike: the same
##    rule for a band anywhere); a timid band stands off out of reach, then goes in; with nobody
##    shooting at it nothing changes
##  - the band is made to meet the side: bows and shields against archers, none against a side that
##    fights hand to hand; never all alike in their kit
##  - each person's stance for the match from the setup, on the copy only (the real person's own
##    untouched); a way they can't fight is refused
##  - the card counts what a ward really stopped, and healing and warding received
##  - a side down to a third against three times as many gives up
##  - on the player's world (world17), the phone's match: the band's first blow comes in minutes,
##    not ten, and it came on together
##   godot --headless --path game --script res://tools/check_arena068.gd -- [--playtest /abs/world17.json] [--only name]
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Team := preload("res://sim/systems/team.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-30T00:00:00Z"
const PLAIN := ["steady", "curious"]

var defs: Defs
var playtest := ""
var failed := 0


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var names := ["a_band_into_archers_comes_on_together", "a_raiding_band_does_the_same", "a_timid_band_stands_off_then_comes",
			"with_nobody_shooting_nothing_changes", "the_band_is_made_to_meet_the_side", "each_ones_stance_for_the_match",
			"the_card_counts_what_wards_stopped", "a_beaten_side_gives_up", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	for n in names:
		if only != "" and n != only:
			continue
		var why = call(n)
		var ok: bool = why == ""
		print(("PASS " if ok else "FAIL ") + n + ("" if ok else ": " + String(why)))
		if not ok:
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

## A fresh world: the player and the homestead's people, each with a longbow and a spear, every
## one Defensive with the bow (a holding line of archers).
func _archers(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	for e in Arena.fighters(w, defs):
		for it in ["longbow", "spear"]:
			if Inventory.count(e.inventory, it) == 0:
				Inventory.add(e.inventory, it, 1)
				w.ledger_change(it, 1)
		e.stance = {"intent": "defensive", "method": "ranged"}
	return w


func _all_ranged(real) -> Dictionary:
	var st := {}
	for e in Arena.fighters(real, defs):
		st[e.id] = {"intent": "defensive", "method": "ranged"}
	return st


func _side(a, which: String) -> Array:
	return a.arena.sides[which].map(func(id): return a.entities[int(id)])


## Fights `a` a round at a time to its end (or `most` seconds), watching the band: per round, each
## of theirs who fights hand to hand, standing, not in reach of anyone, inside the reach of a
## shooter of yours, and holding there (`hold`, not on the way in); and when each first came to arm's
## length of one of yours. {stood: the longest run of rounds anyone stood so, stood_total, arrived:
## [seconds], first_blow (seconds, -1 none), why}.
func _watch(a, most := Arena.BOUT_MOST) -> Dictionary:
	var start := int(a.arena.start)
	var run := {}
	var longest := 0
	var worst := ""
	var total := 0
	var arrived := {}
	var first := -1
	var why := ""
	var foe_ids := {}
	for id in a.arena.sides.foe:
		foe_ids[int(id)] = true
	var seen: int = a.events.size()
	var phases := {}
	for r in most / 10:
		Sim.run(a, defs, 10)
		for f in _side(a, "foe"):
			if f.alive and String(f.combat.get("assault", "")) != "":
				phases[String(f.combat.assault)] = true
		var you := _side(a, "you").filter(func(e): return e.alive and e.pos != null)
		for f in _side(a, "foe"):
			if not f.alive or f.pos == null or not Arena.standing(a, f):
				continue
			var m := Combat.effective_method(a, defs, f)
			if Combat.is_shot(Combat.weapon_of(defs, f, m)):
				continue
			var near := 99
			for y in you:
				near = mini(near, Combat.dist(y.pos, f.pos))
			if near <= 2 and not arrived.has(f.id):
				arrived[f.id] = int(a.time) - start
			var in_fire := false
			for y in you:
				var ym := Combat.effective_method(a, defs, y)
				if Combat.is_shot(Combat.weapon_of(defs, y, ym)) and Combat.dist(y.pos, f.pos) <= Combat.reach(defs, y, ym):
					in_fire = true
			if in_fire and near > 1 and f.combat.get("hold", false) and not Team.low(defs, f):   # (the hurt giving ground hold where they can't step back)
				run[f.id] = int(run.get(f.id, 0)) + 1
				total += 1
				if int(run[f.id]) > longest:
					longest = int(run[f.id])
					worst = "%s at %s, %d s: %s %s/%s" % [f.name, f.pos, int(a.time) - start, JSON.stringify(f.combat).left(300), f.stance.intent, f.stance.method]
			else:
				run[f.id] = 0
		if first < 0:
			for i in range(seen, a.events.size()):
				var ev: Dictionary = a.events[i]
				if String(ev.kind) == "attacked" and foe_ids.has(int(ev.who[0])) and int(ev.data.get("damage", 0)) > 0:
					first = int(ev.t) - start
					break
		seen = a.events.size()
		why = Arena.over(a, defs)
		if why != "":
			break
	var times: Array = arrived.values()
	times.sort()
	return {"phases": phases.keys(), "worst": worst, "stood": longest, "stood_total": total, "arrived": times, "first_blow": first, "why": why}


# --- the side on the attack -----------------------------------------------------------------------

func a_band_into_archers_comes_on_together() -> String:
	var real := _archers()
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var spreads := []
	for bout in [1, 2, 3, 4]:
		var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": bout, "stances": _all_ranged(real), "even": {"band": 1.5}})
		var o := _watch(a)
		if int(o.stood) > 2:
			return "bout %d: one of the band stood in the archers' reach, holding, %d rounds running (%d in all): %s" % [bout, int(o.stood), int(o.stood_total), o.worst]
		var gathered: bool = not o.phases.is_empty()
		var t: Array = o.arrived
		if t.size() >= 3:
			var k := int(ceil(t.size() * 2.0 / 3.0)) - 1
			spreads.append(int(t[k]) - int(t[0]))
		print("  bout %d: %s, first blow of theirs at %d s, at arm's length %s, stood in reach at most %d rounds, the band %s" % [bout, o.why, int(o.first_blow), str(t), int(o.stood), o.phases])
		if not gathered and t.size() < 1:
			return "bout %d: the band never gathered nor came on" % bout
	if spreads.is_empty():
		print("  (the band's bows decided it before its spears came up: nothing to time)")
		return ""
	spreads.sort()
	if int(spreads[spreads.size() / 2]) > 90:
		return "two thirds of the band came to arm's length over more than a minute and a half (%s s): not together" % [spreads]
	return ""


## The same rule out in the world: a band of four hostile strangers out to raid, four archers holding.
func a_raiding_band_does_the_same() -> String:
	var w := Duel.world(defs, 11)
	for kind in defs.ids("animals"):
		pass
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 7)
	if at.x < 0:
		return "no open ground"
	var band := []
	var holders := []
	for i in 4:
		var r = Duel.person(w, defs, "Raider %d" % i, at + Vector2i(-6, i - 2), ["iron_spear"], "aggressive", "melee")
		r.ai["traits"] = PLAIN.duplicate()
		r.hostile = true
		r.ai["raid"] = {"stage": "going", "place": "", "store": -1, "spot": [at.x, at.y], "since": w.time}
		band.append(r)
		var h = Duel.person(w, defs, "Archer %d" % i, at + Vector2i(3, i - 2), ["bow", "spear"], "defensive", "ranged", {}, 4.0)
		h.ai["traits"] = PLAIN.duplicate()
		holders.append(h)
	for i in 4:
		Combat.engage(w, defs, band[i], holders[i])
		Combat.engage(w, defs, holders[i], band[i])
	var said := false
	var went := {}
	var stood := 0
	var near_at := {}
	for r in 60:
		Sim.run(w, defs, 10)
		for e in band + holders:
			if e.kind == "person" and e.alive:
				for n in defs.ids("needs"):
					e.needs[n] = 100.0
		if OS.get_cmdline_user_args().has("--verbose") and r % 6 == 5:
			print("   %d s: %s | %s" % [(r + 1) * 10, " ".join(band.map(func(b): return "%s%s%s" % [b.pos, String(b.combat.get("assault", "")), "!" if b.combat.get("panic", false) else ""])),
					" ".join(holders.map(func(h): return "%s%s" % [h.pos, "" if h.alive else "x"]))])
		for b in band:
			if not b.alive or b.pos == null:
				continue
			if String(b.combat.get("assault", "")) != "":
				said = true
			if String(b.combat.get("assault", "")) == "go" and not went.has(b.id):
				went[b.id] = r * 10
			var near := 99
			for h in holders:
				if h.alive:
					near = mini(near, Combat.dist(h.pos, b.pos))
			if near <= 1 and not near_at.has(b.id):
				near_at[b.id] = r * 10
			if near > 1 and near <= 8 and b.combat.get("hold", false) and not b.combat.get("panic", false):
				stood += 1
	if not said:
		return "the raiders never took up the side's plan (assault)"
	var t: Array = near_at.values()
	t.sort()
	print("  raiders at arm's length at %s s; rounds stood holding in reach %d; %s" % [t, stood, ", ".join(band.map(func(b): return "%s %s %s %s" % [b.name, "alive" if b.alive else "dead", b.pos, String(b.combat.get("assault", "-"))]))])
	var g: Array = went.values()
	g.sort()
	print("  went in at %s s" % [g])
	if g.size() < 2 or int(g[-1]) - int(g[0]) > 20:
		return "the raiders didn't go in together (%s)" % [g]
	if stood > 2:
		return "raiders stood holding in the archers' reach %d rounds" % stood
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func a_timid_band_stands_off_then_comes() -> String:
	var real := _archers(9)
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 7, "stances": _all_ranged(real)})
	for f in _side(a, "foe"):
		f.ai["traits"] = ["timid", "steady"]   # the leader (any of them) timid: the side waits
	var off := false
	var went := false
	var off_at := -1
	for r in 60:
		Sim.run(a, defs, 10)
		for f in _side(a, "foe"):
			var ph := String(f.combat.get("assault", ""))
			if ph == "off" and not off:
				off = true
				off_at = int(a.time) - int(a.arena.start)
			if ph == "go" and off:
				went = true
		if went or Arena.over(a, defs) != "":
			break
	if not off:
		return "a timid band never stood off"
	if not went:
		return "a timid band stood off for good"
	print("  stood off from %d s, went in by %d s" % [off_at, int(a.time) - int(a.arena.start)])
	return ""


func with_nobody_shooting_nothing_changes() -> String:
	var w := Duel.world(defs, 11)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 7)
	var band := []
	var holders := []
	for i in 3:
		var r = Duel.person(w, defs, "Raider %d" % i, at + Vector2i(-5, i - 1), ["spear"], "aggressive", "melee")
		r.hostile = true
		r.ai["traits"] = PLAIN.duplicate()
		band.append(r)
		var h = Duel.person(w, defs, "Holder %d" % i, at + Vector2i(3, i - 1), ["spear"], "defensive", "melee")
		h.ai["traits"] = PLAIN.duplicate()
		holders.append(h)
	for i in 3:
		Combat.engage(w, defs, band[i], holders[i])
	for r in 30:
		Sim.run(w, defs, 10)
		for b in band:
			if b.combat.has("assault") or b.combat.has("as"):
				return "a band facing no shots took up the plan (%s)" % [b.combat]
	return ""


# --- the band made to meet the side --------------------------------------------------------------

func the_band_is_made_to_meet_the_side() -> String:
	var real := _archers()
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 1, "stances": _all_ranged(real), "even": {"band": 1.5}})   # (a band of five or six: a pair has no room for a mix)
	var mt: Dictionary = a.arena.matching
	var foes := _side(a, "foe")
	var bows := foes.filter(func(f): return Inventory.count(f.inventory, "bow") > 0 and String(f.stance.method) == "ranged").size()
	var shields := foes.filter(func(f): return Inventory.count(f.inventory, "shield") > 0).size()
	if bows < 1 or shields < 1 or int(mt.get("shooters", 0)) != bows or int(mt.get("shields", 0)) != shields:
		return "against archers: %d bows, %d shields (%s)" % [bows, shields, mt]
	var arms := {}
	for f in foes:
		arms[int(Combat.armour_of(defs, f, a))] = true
	if arms.size() < 2:
		return "every one of the band alike in armour (%s)" % [arms.keys()]
	print("  against %d archers: %d of them, %d bows, %d shields, armour %s, ratio %.2f" % [all.size(), foes.size(), bows, shields, arms.keys(), float(mt.ratio)])
	# a side that fights hand to hand: no bows, no shields
	var melee := {}
	for e in Arena.fighters(real, defs):
		melee[e.id] = {"intent": "aggressive", "method": "melee"}
	var b := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 1, "stances": melee, "even": {"band": 1.5}})
	if int(b.arena.matching.get("shooters", 0)) != 0 or _side(b, "foe").any(func(f): return Inventory.count(f.inventory, "bow") > 0):
		return "against a side hand to hand, bows all the same (%s)" % [b.arena.matching]
	return ""


# --- the setup's stances ---------------------------------------------------------------------------

func each_ones_stance_for_the_match() -> String:
	var real := _archers()
	var people: Array = Arena.fighters(real, defs)
	if people.size() < 2:
		return "no one to choose for"
	var them = people[1]
	var own: Dictionary = them.stance.duplicate()
	var pc = real.pc_entity()
	var st := {them.id: {"intent": "protect", "method": "melee"}, pc.id: {"intent": "aggressive", "method": "ranged"}}
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": people.map(func(e): return e.id), "bout": 1, "stances": st})
	var copy = null
	for id in a.arena.sides.you:
		if int(a.arena.real.get(int(id), -1)) == them.id:
			copy = a.entities[int(id)]
	if copy == null or String(copy.stance.intent) != "protect" or String(copy.stance.method) != "melee":
		return "the copy fights as chosen (%s)" % [copy.stance if copy != null else "none"]
	if them.stance != own:
		return "the real person's own stance was changed (%s)" % [them.stance]
	if String(a.pc_entity().stance.intent) != "aggressive" or String(a.pc_entity().stance.method) != "ranged":
		return "the player's copy fights as chosen (%s)" % [a.pc_entity().stance]
	# a way they can't fight: no bolt known, so magic isn't taken
	var c2 = a.entities[int(a.arena.sides.you[1])]
	if Magic.bolt_weapon(defs, c2).is_empty():
		if Arena.set_stance(defs, c2, {"intent": "defensive", "method": "magic"}) or String(c2.stance.method) == "magic":
			return "magic taken by someone with no bolt"
		if Arena.usable(defs, c2, "magic"):
			return "magic offered to someone with no bolt"
	return ""


# --- the card --------------------------------------------------------------------------------------

func the_card_counts_what_wards_stopped() -> String:
	var real := _archers()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "bout": 5, "side": Arena.fighters(real, defs).map(func(e): return e.id)})
	var you := _side(a, "you")
	var healer = you[0]
	var hurt = you[1]
	for sp in ["mend", "ward"]:
		if not healer.spells.has(sp):
			healer.spells.append(sp)
	healer.skills["magic"] = maxf(float(healer.skills.get("magic", 0.0)), 5.0)
	hurt.hp = 1
	if Magic.cast(a, defs, healer, "mend", hurt) != "":
		return "mend refused"
	var healed := int(hurt.hp) - 1
	Magic.cast(a, defs, healer, "ward", hurt)
	var foe = _side(a, "foe")[0]
	var ward := Magic.ward_armour(a, defs, hurt)
	var arm := int(Combat.armour_of(defs, hurt, a))
	# a blow the armour turns all but one of: the ward stops that one, not its whole worth
	var small := arm + 1
	Combat._strike(a, defs, foe, hurt, small, "melee", Combat.weapon_of(defs, foe, "melee"), false)
	# and a blow well past it: the ward's whole worth
	Combat._strike(a, defs, foe, hurt, arm + ward + 3, "melee", Combat.weapon_of(defs, foe, "melee"), false)
	var s := Arena.summary(a, defs)
	var ph: Dictionary = s.people.filter(func(p): return int(p.id) == healer.id)[0]
	var pt: Dictionary = s.people.filter(func(p): return int(p.id) == hurt.id)[0]
	var want := mini(ward, 1) + ward
	if int(ph.warded) != want:
		return "the wards stopped %d (1 of a small blow, %d of a big one); counted %d" % [want, ward, int(ph.warded)]
	if int(pt.ward_got) != want or int(pt.heal_got) != healed or int(ph.healed) != healed or healed <= 0:
		return "received: healed %d (counted %d), warded %d (counted %d)" % [healed, int(pt.heal_got), want, int(pt.ward_got)]
	print("  %s healed %d and her wards stopped %d; %s got both" % [healer.name, healed, want, hurt.name])
	return ""


# --- giving up -------------------------------------------------------------------------------------

func a_beaten_side_gives_up() -> String:
	var real := _archers()
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	if all.size() < 3:
		return "too few to try"
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 2, "even": {"band": 1.5}})
	var you := _side(a, "you")
	var foes := _side(a, "foe")
	if Arena.over(a, defs) != "":
		return "over at the start"
	# yours down to one (the player standing), theirs all up
	for e in you:
		if e.id != a.pc:
			e.alive = false
	if foes.size() < 3:
		return "a band of %d: too few to try" % foes.size()
	var why := Arena.over(a, defs)
	if why != "":
		return "gave up at once, before the side had been beaten a while (%s)" % why
	a.time += Arena.YIELD_WAIT
	why = Arena.over(a, defs)
	if you.size() >= 3 and foes.size() >= 3 and why != "yielded":
		return "one of %d standing against %d: %s" % [you.size(), foes.size(), why]
	var sm := Arena.summary(a, defs)
	if String(sm.winner) != "foe":
		return "a side that gave up lost (%s, %s)" % [sm.why, sm.winner]
	# and theirs: all but a few of them down
	var b := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 3, "even": {"band": 1.5}})
	var bf := _side(b, "foe")
	for i in bf.size():
		if i * 3 >= bf.size():
			bf[i].alive = false
	Arena.over(b, defs)
	b.time += Arena.YIELD_WAIT
	var why2 := Arena.over(b, defs)
	if bf.size() >= 3 and _side(b, "you").size() >= 3 * bf.filter(func(e): return e.alive).size() and why2 != "they_yielded":
		return "theirs down to %d of %d: %s" % [bf.filter(func(e): return e.alive).size(), bf.size(), why2]
	return ""


# --- the player's world ----------------------------------------------------------------------------

## world17 (the phone's own, its matches in build/logs/phone/arena-20261130-*): the whole household,
## the player Defensive in a shield wall, the band of the phone's third match. Before: its first
## blow at 10:15 with the band coming on a few at a time; now within minutes, together.
func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world: skipped)")
		return ""
	var real = Store.read_world_file(playtest, defs).world
	if real == null:
		return "the world didn't load"
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var pc = real.pc_entity()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all, "bout": 3, "formation": "shield_wall",
			"stances": {pc.id: {"intent": "defensive", "method": String(pc.stance.get("method", "magic"))}}})
	var o := _watch(a)
	print("  world17, the phone's match 3 held Defensive: %s, first blow of theirs at %d s, at arm's length %s, stood in reach at most %d rounds" % [o.why, int(o.first_blow), str(o.arrived), int(o.stood)])
	if int(o.first_blow) < 0 or int(o.first_blow) > 6 * 60:
		return "the band's first blow at %d s" % int(o.first_blow)
	var t: Array = o.arrived
	if t.size() >= 3 and int(t[int(ceil(t.size() * 2.0 / 3.0)) - 1]) - int(t[0]) > 90:
		return "the band came up one at a time (%s)" % [t]
	if int(o.stood) > 2:
		return "one of the band stood in reach holding %d rounds: %s" % [int(o.stood), o.worst]
	return ""
