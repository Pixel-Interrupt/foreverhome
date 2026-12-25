extends SceneTree
## 0.62.1: in the fight with your household (CLAUDE.md "0.62.1: in the fight with your household").
## The player's day-235 export: at 23:19 the Redbank band of eight stood at the homestead's store
## and the household fought them for fourteen minutes, Tamsin (Defensive, a sling) shooting all
## the while, a few tiles from the player; the player, awake, on Defensive, stood there and did
## nothing until the last of the band, running, came within two tiles at 23:33. `Combat.watch` had
## the player engage, on a stance that doesn't close, only a foe within REACH_OUT (2) already in a
## fight (the 2026-11-12 rule against shooting every wolf that wandered past); a villager of the
## same stance stood to and struck whatever came within reach. Now the fight of the player's side
## within sight (`Combat.side_fight`) is the player's, as a villager's: on Defensive they stand to
## and shoot what is in reach, on Protect and Aggressive they go in as before, on Flee nothing is
## done for them; a beast minding its own business is still left alone. `join_fight` (the Fight
## toggle) puts them in it at once, on the foe their stance picks.
## tests/test_fight0621.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fight0621.gd -- [--playtest /abs/export_fight0621.json] [--only name] [--trace]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-28T00:00:00Z"
const PLAIN := ["steady", "curious"]
const RUNS := 3
const FIRST_ROUNDS := 100   # game seconds: the player acts within the first rounds of the side's fight
const MINUTES := 6

var defs: Defs
var playtest := ""
var trace := false
var C = null   # Combat, looked up at run time (the checks run on an older tree too, for a before)


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	C = load("res://sim/systems/combat.gd")
	playtest = String(args.get("playtest", ""))
	trace = args.has("trace")
	var names := ["defensive_ranged_shoots_with_the_household", "protect_ranged_likewise", "defensive_magic_likewise",
			"protect_magic_likewise", "the_raid_on_the_players_export", "a_wolf_passing_by_is_left_alone",
			"a_wolf_on_a_housemate_is_the_sides_fight", "join_fight_takes_the_stances_foe", "flee_is_left_to_the_player",
			"over_when_the_sides_fight_is", "a_save_mid_fight_goes_on_exactly"]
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


## The free tile nearest `p` within `r` (ties: row by row), or (-1, -1).
func _near_free(w: World, p: Vector2i, r: int) -> Vector2i:
	for d in r + 1:
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) == d and _free(w, p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return Vector2i(-1, -1)


func _give(w: World, e, item: String) -> void:
	if Inventory.count(e.inventory, item) == 0:
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)


## The player's stance and kit: a longbow (as Yara had), and firebolt for Magic.
func _arm_player(w: World, pc, intent: String, method: String) -> void:
	pc.action = null
	pc.combat = {}
	pc.stance = {"intent": intent, "method": method}
	_give(w, pc, "longbow")
	if method == "magic":
		if not pc.spells.has("firebolt"):
			pc.spells.append("firebolt")
		pc.skills["magic"] = maxf(3.0, float(pc.skills.get("magic", 0.0)))
	for n in defs.ids("needs"):
		pc.needs[n] = 100.0


## A band of `spots.size()` at `spots`, out for the home's store, hostile (the raid at the store),
## Defensive with spear or club (the Redbank band's stance in the export).
func _band(w: World, spots: Array, store) -> Array:
	var home_id := Places.home_id(w, w.pc_entity())
	var band := []
	for i in spots.size():
		var e = Duel.person(w, defs, "Raider%d" % i, spots[0], ["spear" if i % 2 == 0 else "club"], "defensive", "melee")
		e.ai["traits"] = PLAIN.duplicate()
		band.append(e)
	if not Groups.found_band(w, defs, band):
		return []
	w._home_cache.clear()
	w.touch_bonds()
	for i in band.size():
		var e = band[i]
		e.tier = 1
		e.pos = Vector2i(-9, -9)
	for i in band.size():
		var e = band[i]
		var at := _near_free(w, spots[i], 3)
		if at.x < 0:
			return []
		e.pos = at
		Raids.start(w, defs, e, {"place": home_id, "store": store}, true)
		e.action = null
		e.hostile = true
	return band


## A housemate awake at `at`, in a stance, with a weapon.
func _stand(w: World, h, at: Vector2i, intent: String, method: String, item: String) -> void:
	h.pos = _near_free(w, at, 3)
	h.tier = 1
	h.action = null
	h.combat = {}
	h.stance = {"intent": intent, "method": method}
	_give(w, h, item)
	for n in defs.ids("needs"):
		h.needs[n] = 90.0


## The day-235 raid on a fresh world: night at home; the player at the gate four tiles out from the
## store; the band of eight about four tiles further on (within the store's reach: hostile);
## housemates awake beside the player, a Defensive shooter (Tamsin, a sling) and an Aggressive
## fighter (Orrin, a pike). {w, pc, band, house}.
func _scene(w: World, intent: String, method: String, with_band := true) -> Dictionary:
	w.time = (w.time / Clock.DAY) * Clock.DAY + Clock.DAY + 23 * Clock.HOUR + 19 * 60
	var pc = w.pc_entity()
	var home_id := Places.home_id(w, pc)
	var home := Places.area(w, home_id)
	var store = Places.fullest_store(w, defs, home)
	if store == null:
		store = Places.stores(w, defs, home)[0]
	var sp := Vector2i(int(store.pos[0]), int(store.pos[1]))
	var best := -1
	var dir := Vector2i.ZERO
	var gate := Vector2i(-1, -1)
	var mid := Vector2i(-1, -1)
	for st: Vector2i in Combat.STEPS:
		var g := _near_free(w, sp + st * 3, 2)
		if g.x < 0:
			continue
		var c := _near_free(w, g + st * 4, 2)
		if c.x < 0 or Combat.dist(c, sp) > Raids.HOSTILE_WITHIN - 2:
			continue
		var room := 0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				room += 1 if _free(w, c + Vector2i(dx, dy)) else 0
		if room > best:
			best = room
			dir = st
			gate = g
			mid = c
	if dir == Vector2i.ZERO:
		return {}
	pc.pos = gate
	_arm_player(w, pc, intent, method)
	var side := Vector2i(-dir.y, dir.x)
	var spots := []
	for k in [0, 1, -1, 2, -2]:
		spots.append(mid + side * k)
	for k in [0, 1, -1]:
		spots.append(mid + dir + side * k)
	var house := []
	for m in Places.members(w, home_id):
		if m.id != w.pc and m.alive:
			house.append(m)
	if house.size() < 2:
		return {}
	_stand(w, house[0], gate + side * 2, "defensive", "ranged", "sling")
	_stand(w, house[1], gate - side * 2 + dir, "aggressive", "melee", "pike")
	for i in range(2, house.size()):   # the rest asleep in their beds
		var m = house[i]
		if m.bed != null:
			m.pos = m.bed
		m.combat = {}
		m.action = {"type": "sleep", "since": w.time - 2 * Clock.HOUR, "forced": false}
	var band := _band(w, spots, store) if with_band else []
	if band.is_empty() and with_band:
		return {}
	return {"w": w, "pc": pc, "band": band, "house": [house[0], house[1]]}


## The same on the player's export: Yara where she stood (48,137), the household where the fight
## left them with their own stances and kit, the band of eight where they fell.
func _export_scene(w: World, intent: String, method: String) -> Dictionary:
	var pc = w.pc_entity()
	var home_id := Places.home_id(w, pc)
	var home := Places.area(w, home_id)
	var store = Places.fullest_store(w, defs, home)
	if store == null:
		store = Places.stores(w, defs, home)[0]
	w.time = (w.time / Clock.DAY) * Clock.DAY + 23 * Clock.HOUR + 19 * 60 + (Clock.DAY if w.time % Clock.DAY > 23 * Clock.HOUR + 19 * 60 else 0)
	pc.pos = _near_free(w, Vector2i(48, 137), 2)
	_arm_player(w, pc, intent, method)
	var house := []
	for m in Places.members(w, home_id):
		if m.id == w.pc or not m.alive:
			continue
		m.tier = 1
		m.action = null
		m.combat = {}
		for n in defs.ids("needs"):
			m.needs[n] = 90.0
		house.append(m)
	var spots := [Vector2i(52, 136), Vector2i(52, 135), Vector2i(52, 137), Vector2i(56, 139), Vector2i(52, 139), Vector2i(57, 142),
			Vector2i(49, 140), Vector2i(53, 137)]
	var band := _band(w, spots, store)
	if band.is_empty():
		return {}
	return {"w": w, "pc": pc, "band": band, "house": house}


## Runs `seconds` in steps of ten, the player's needs kept met. Returns the game seconds from the
## start to the player's first act on the band (a blow, a shot, a bolt or a ward: `attacked`/`cast`),
## or -1; with the household's blows on the band and the player's.
func _run(w: World, s: Dictionary, seconds: int) -> Dictionary:
	var pc = s.pc
	var t0 := w.time
	var since := w.events.size()
	var band := {}
	for e in s.band:
		band[e.id] = true
	var out := {"first": -1, "pc": 0, "house": 0, "first_house": -1}
	for i in seconds / 10:
		var n0 := w.events.size()
		Sim.run(w, defs, 10)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		for j in range(n0, w.events.size()):
			var ev = w.events[j]
			if ev.kind != "attacked" and ev.kind != "cast":
				continue
			var a := int(ev.who[0])
			var on_band: bool = ev.kind == "cast" or band.has(int(ev.data.get("target", -1)))
			if a == pc.id and on_band:
				out.pc += 1
				if out.first < 0:
					out.first = w.time - t0
			elif a != pc.id and on_band and ev.kind == "attacked" and not band.has(a):
				out.house += 1
				if out.first_house < 0:
					out.first_house = w.time - t0
		if trace and i % 3 == 0:
			var line := PackedStringArray()
			for e in [pc] + s.house + s.band:
				if not e.alive:
					continue
				var t := int(e.combat.get("target", -1))
				line.append("%s@%s %s t%s%s" % [e.name, e.pos, e.stance.get("intent", "?").substr(0, 3), w.entities[t].name if t >= 0 and w.entities.has(t) else "-",
						" hold" if e.combat.get("hold", false) else (" idle" if e.combat.is_empty() else "")])
			print("  %02d:%02d:%02d  %s" % [(w.time % Clock.DAY) / 3600, (w.time % 3600) / 60, w.time % 60, " | ".join(line)])
	return out


## One stance, RUNS draws on a fresh world: the player acts on the band within the first rounds of
## the household's fight, every run.
func _stance_case(intent: String, method: String) -> String:
	var lines := []
	for r in RUNS:
		var w := _world(7)
		var s := _scene(w, intent, method)
		if s.is_empty():
			return "no raid scene"
		w.rng.seed = 3000 + r
		var t := _run(w, s, MINUTES * 60)
		var d := 999
		for e in s.band:
			d = mini(d, Combat.dist(e.pos, s.pc.pos)) if e.alive else d
		print("  %s·%s run %d: the household's first blow at %ds (%d blows), the player's first act at %ds (%d acts)" % [
				intent, method, r, t.first_house, t.house, t.first, t.pc])
		if t.first < 0 or t.first > FIRST_ROUNDS + maxi(0, t.first_house):
			lines.append("run %d: the player's first act at %ds (the household's at %ds)" % [r, t.first, t.first_house])
		var p := _problems(w)
		if p != "":
			return p
	return "; ".join(lines)


# --- the scenarios ----------------------------------------------------------------------------

func defensive_ranged_shoots_with_the_household() -> String:
	return _stance_case("defensive", "ranged")


func protect_ranged_likewise() -> String:
	return _stance_case("protect", "ranged")


func defensive_magic_likewise() -> String:
	return _stance_case("defensive", "magic")


func protect_magic_likewise() -> String:
	return _stance_case("protect", "magic")


## The raid on the player's own world, Yara Defensive·ranged with her longbow (and Protect, and
## Defensive·magic): she acts within the first rounds of the household's fight.
func the_raid_on_the_players_export() -> String:
	if playtest == "":
		print("  (no world given: --playtest)")
		return ""
	var lines := []
	for st in [["defensive", "ranged"], ["protect", "ranged"], ["defensive", "magic"]]:
		for r in 2:
			var w = _export_world()
			if w == null:
				return "can't read " + playtest
			var s := _export_scene(w, st[0], st[1])
			if s.is_empty():
				return "no raid scene on the export"
			w.rng.seed = 4000 + r
			var t := _run(w, s, MINUTES * 60)
			print("  export %s·%s run %d: the household's first blow at %ds (%d blows), Yara's first act at %ds (%d acts)" % [
					st[0], st[1], r, t.first_house, t.house, t.first, t.pc])
			if t.first < 0 or t.first > FIRST_ROUNDS + maxi(0, t.first_house):
				lines.append("%s·%s run %d: Yara's first act at %ds (the household's at %ds)" % [st[0], st[1], r, t.first, t.first_house])
	return "; ".join(lines)


## A wolf minding its own business four tiles from the player at home, the house asleep: the
## player on Defensive with a bow lets it be (the 2026-11-12 rule), for three minutes.
func a_wolf_passing_by_is_left_alone() -> String:
	var w := _world(7)
	var s := _scene(w, "defensive", "ranged", false)
	if s.is_empty():
		return "no scene"
	for h in s.house:
		if h.bed != null:
			h.pos = h.bed
		h.action = {"type": "sleep", "since": w.time - 2 * Clock.HOUR, "forced": false}
	var pc = s.pc
	var at := _near_free(w, pc.pos + Vector2i(4, 0), 3)
	var wolf = Animals.spawn_at(w, defs, "wolf", at)
	if wolf == null:
		return "no wolf"
	wolf.ai["gave_up_until"] = w.time + Clock.HOUR   # (not hunting: passing by)
	if not C.side_fight(w, pc).is_empty():
		return "a wolf going for nobody is no fight of the side's"
	var since := w.events.size()
	for i in 18:
		Sim.run(w, defs, 10)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		if not wolf.alive or wolf.combat.has("target"):
			print("  (the wolf went for someone: %s)" % wolf.combat)
			return ""
		wolf.pos = _near_free(w, pc.pos + Vector2i(4, 0), 3)   # (it stays by: within the bow's reach)
	for ev in _events(w, "attacked", since):
		if int(ev.who[0]) == pc.id:
			return "the player shot at a wolf minding its own business"
	if int(pc.combat.get("target", -1)) == wolf.id:
		return "the player went for a wolf minding its own business"
	return _problems(w)


## A wolf on a housemate within sight is the side's fight (the player stands to, Defensive).
func a_wolf_on_a_housemate_is_the_sides_fight() -> String:
	var w := _world(7)
	var s := _scene(w, "defensive", "ranged", false)
	if s.is_empty():
		return "no scene"
	var pc = s.pc
	var h = s.house[0]
	# out in the woods (a wolf gives up on someone in the yard: Combat.safe_from_animals)
	var at := Duel.wild_tile(w, pc.pos, 14, 5)
	pc.pos = at
	h.pos = at + Vector2i(4, 0)
	s.house[1].pos = _near_free(w, at + Vector2i(-8, 0), 3)
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(5, 0))
	Combat.engage(w, defs, wolf, h)
	if not C.side_fight(w, pc).has(wolf):
		return "a wolf on a housemate within sight is the side's fight"
	Combat.watch(w, defs, pc, Combat.threats(w))   # (the player's look, once a minute)
	# 0.83.2: Defensive goes to the help of one of theirs set upon within 6 tiles (Combat.aid_target):
	# the housemate 4 off, so the player takes on the wolf (`aid`) rather than only standing to
	if pc.combat.is_empty() or int(pc.combat.get("target", -1)) != wolf.id or not pc.combat.has("aid"):
		return "the Defensive player goes to the housemate's help against the wolf (%s)" % pc.combat
	# the wolf runs: it is going for nobody now, and the player's part is over at their next round
	Combat.leave_combat(w, wolf)
	wolf.combat = {"next": w.time, "move": 0, "flight": true}
	if not C.side_fight(w, pc).is_empty():
		return "a wolf running from the fight is no fight of the side's"
	Combat.leave_combat(w, h)
	pc.combat["next"] = w.time
	Combat.tick(w, defs, pc)
	if not pc.combat.is_empty():
		return "the wolf gone off, the player's part is over (%s)" % pc.combat
	return _problems(w)


## Join: the Fight toggle with the household fighting near; the target is the stance's choice
## (Aggressive: the most dangerous; Defensive: the nearest), and it fails with no fight in sight.
func join_fight_takes_the_stances_foe() -> String:
	var w := _world(7)
	var s := _scene(w, "defensive", "ranged")
	if s.is_empty():
		return "no scene"
	var pc = s.pc
	if Commands.apply(w, defs, {"type": "join_fight"}) == "":
		return "nobody fights yet: nothing to join"
	if not pc.combat.is_empty():
		return "a refused join leaves the player out"
	Combat.engage(w, defs, s.house[0], s.band[0])
	var why := Commands.apply(w, defs, {"type": "join_fight"})
	if why != "":
		return "join: " + why
	var t = w.entities.get(int(pc.combat.get("target", -1)))
	if t == null or not s.band.has(t):
		return "joined, the player goes for one of the band (%s)" % pc.combat
	var nearest = null
	for e in s.band:
		if C.side_fight(w, pc).has(e) and (nearest == null or Combat.dist(e.pos, pc.pos) < Combat.dist(nearest.pos, pc.pos)):
			nearest = e
	if Combat.dist(t.pos, pc.pos) != Combat.dist(nearest.pos, pc.pos):
		return "Defensive takes the nearest in the fight (%s at %d, nearest %d)" % [t.name, Combat.dist(t.pos, pc.pos), Combat.dist(nearest.pos, pc.pos)]
	# the actor: a villager's join works the same (Commands.apply reads `who`)
	var other = s.house[1]
	var why2 := Commands.apply(w, defs, {"type": "join_fight", "who": other.id})
	if why2 != "" or other.combat.is_empty():
		return "a villager joins the same way (%s, %s)" % [why2, other.combat]
	return _problems(w)


## On Flee nothing is done for the player: the pad is theirs (no standing to, no blows).
func flee_is_left_to_the_player() -> String:
	var w := _world(7)
	var s := _scene(w, "flee", "ranged")
	if s.is_empty():
		return "no scene"
	var t := _run(w, s, 3 * 60)
	if t.house == 0:
		return "the household fights (no blow in three minutes)"
	if t.pc > 0:
		return "the player on Flee struck %d times" % t.pc
	if s.pc.combat.get("hold", false):
		return "the player on Flee doesn't stand to"
	return _problems(w)


## Standing to with the household: once the band is gone (dead, or out of sight) the player's
## fight is over, and Defensive goes back to watching.
func over_when_the_sides_fight_is() -> String:
	var w := _world(7)
	var s := _scene(w, "defensive", "ranged")
	if s.is_empty():
		return "no scene"
	_run(w, s, 2 * 60)
	if s.pc.combat.is_empty():
		return "the player stands to with the household"
	for e in s.band:
		Combat.leave_combat(w, e)
		e.hostile = false
		e.pos = _near_free(w, s.pc.pos + Vector2i(30, 0), 6)
	for h in s.house:
		Combat.leave_combat(w, h)
	for i in 6:
		Sim.run(w, defs, 10)
	if not s.pc.combat.is_empty():
		return "the side's fight over, the player's is too (%s)" % s.pc.combat
	return _problems(w)


## A save mid-fight (the player standing to: `watching`) goes on exactly.
func a_save_mid_fight_goes_on_exactly() -> String:
	var w := _world(7)
	var s := _scene(w, "defensive", "ranged")
	if s.is_empty():
		return "no scene"
	_run(w, s, 90)
	var r: Dictionary = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	var n := w.events.size()
	for i in 24:
		Sim.run(w, defs, 10)
		Sim.run(w2, defs, 10)
	var a := _events(w, "attacked", n).map(func(ev): return [ev.t, ev.who, ev.data.target, ev.data.damage])
	var b := _events(w2, "attacked", n).map(func(ev): return [ev.t, ev.who, ev.data.target, ev.data.damage])
	if a != b:
		return "the fight after a reload differs (%d blows against %d)" % [a.size(), b.size()]
	return _problems(w2)
