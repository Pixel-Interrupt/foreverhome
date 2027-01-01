extends SceneTree
## A band's loose marching order and orders to those sent to help (0.80: sim/systems/march.gd,
## sim/systems/defend.gd's "orders to those sent"). Bands on the move (an NPC's band on its road, the
## player's on the pad, a band's raiders coming in) keep each to a tile of their own where there is
## room, those who fight hand to hand nearer the front than shooters, and still go into the fight's
## formation when it starts. Fighters sent to help a place take Follow me / Defend / Go home from the
## player and from an NPC head (who takes them out on a sally); Go home ends their stay without a
## broken word. A world saved mid-march goes on exactly.
##   godot --headless --path game --script res://tools/check_march080.gd -- [--only name]
## tests/test_march080.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Social := preload("res://sim/systems/social.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Defend := preload("res://sim/systems/defend.gd")
const Link := preload("res://sim/systems/pacts.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Formations := preload("res://sim/systems/formations.gd")
const March := preload("res://sim/systems/march.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const PLAIN := ["steady", "curious"]

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["an_npc_band_marches_in_loose_order", "the_players_band_on_the_pad", "into_formation_when_the_fight_starts",
			"waiting_they_spread_out", "raiders_keep_their_places_on_the_road", "a_save_mid_march_goes_on_exactly",
			"sent_aid_takes_the_players_orders", "sent_aid_follows_an_npc_head", "the_words"]:
		if only != "" and name != only:
			continue
		March.forget()
		Formations.forget()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _fed(w: World) -> void:
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive:
			for n in defs.ids("needs"):
				o.needs[n] = 100.0
			o.health = 100.0


func _problems(w: World, known := []) -> String:
	var p := []
	for x in Invariants.check(w, defs):
		p.append(x)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	p = p.filter(func(x): return not known.has(x))
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


## Pairs of `people` (alive, placed) on one tile now.
func _shared(people: Array) -> int:
	var seen := {}
	var n := 0
	for p in people:
		if p.alive and p.pos != null:
			n += int(seen.get(p.pos, 0))
			seen[p.pos] = int(seen.get(p.pos, 0)) + 1
	return n


## How far ahead of `head` (along `f`) `e` stands: + in front, - behind.
func _ahead(head, e, f: Vector2i) -> float:
	var d: Vector2i = e.pos - head.pos
	return float(d.x * f.x + d.y * f.y) / Vector2(f).length()


## A band in the wild: a leader and three of each kind of fighter. [w, leader, melee, ranged, to].
func _band_out(p_seed: int) -> Array:
	var w := Duel.world(defs, p_seed)
	var at := Duel.wild_tile(w, w.pc_entity().pos, 14, 5)
	var lead = Duel.person(w, defs, "Leader", at, ["spear"], "defensive", "melee")
	var melee := []
	var ranged := []
	for i in 3:
		melee.append(Duel.person(w, defs, "Spear%d" % i, at + Vector2i(i - 1, 1), ["spear"], "defensive", "melee"))
	for i in 3:
		ranged.append(Duel.person(w, defs, "Sling%d" % i, at + Vector2i(i - 1, 2), ["sling"], "defensive", "ranged", {"dexterity": 13}, 3.0))
	for e in [lead] + melee + ranged:
		e.ai["traits"] = PLAIN.duplicate()
	var pc = w.pc_entity()
	var near: Vector2i = Places.free_beside(w, Rect2i(at + Vector2i(0, 6), Vector2i.ONE), at + Vector2i(0, 6))
	pc.pos = near   # (the band in the player's sight: the bubble)
	var to := Vector2i(-1, -1)
	for r in range(16, 24):   # somewhere open to walk to, within the bubble
		for dx in [r, -r]:
			var p: Vector2i = at + Vector2i(dx, 0)
			if Duel._open(w, p, 2) and not Pathing_find(w, at, p).is_empty():
				to = p
				break
		if to.x >= 0:
			break
	Sim.run(w, defs, 60)
	return [w, lead, melee, ranged, to]


func Pathing_find(w: World, a: Vector2i, b: Vector2i) -> Array:
	return load("res://sim/systems/pathing.gd").find(w.map, a, b)


# --- the march --------------------------------------------------------------------------------

func an_npc_band_marches_in_loose_order() -> String:
	var a := _band_out(8011)
	var w: World = a[0]
	var lead = a[1]
	var melee: Array = a[2]
	var ranged: Array = a[3]
	var to: Vector2i = a[4]
	if to.x < 0:
		return "nowhere open to walk to"
	var all: Array = [lead] + melee + ranged
	if Sally.start(w, defs, lead, {"k": "patrol", "x": to.x, "y": to.y, "p": ""}, melee + ranged) != "":
		return "the band should set out"
	var shared := 0
	var samples := 0
	var front := [0.0, 0.0]
	var back := [0.0, 0.0]
	var arrived := -1
	for m in 60:
		Sim.run(w, defs, 60)
		_fed(w)
		if m < 3:
			continue
		var f: Vector2i = March.heading(w, lead, melee + ranged)
		samples += 1
		shared += _shared(all)
		for e in melee:
			front[0] += _ahead(lead, e, f)
			front[1] += 1.0
		for e in ranged:
			back[0] += _ahead(lead, e, f)
			back[1] += 1.0
		if arrived < 0 and Combat.dist(lead.pos, to) <= 1 and (lead.action == null or lead.action.type != "walk"):
			arrived = m
		if arrived >= 0 and m >= arrived + 6:
			break
	if arrived < 0:
		return "the leader should reach the spot (at %s, going to %s)" % [lead.pos, to]
	var melee_at: float = front[0] / maxf(1.0, front[1])
	var ranged_at: float = back[0] / maxf(1.0, back[1])
	print("  (arrived minute %d; tiles shared %d pair-minutes in %d minutes; hand to hand %.2f, shooters %.2f tiles ahead of the leader on average)" % [arrived, shared, samples, melee_at, ranged_at])
	print("  (standing: leader %s, hand to hand %s, shooters %s)" % [lead.pos, melee.map(func(e): return e.pos), ranged.map(func(e): return e.pos)])
	if _shared(all) > 0:
		return "standing, nobody shares a tile (%s)" % [all.map(func(e): return e.pos)]
	if shared > samples / 4:
		return "on the march, hardly anyone shares a tile (%d pair-minutes in %d)" % [shared, samples]
	if melee_at <= ranged_at + 0.5:
		return "those who fight hand to hand march ahead of the shooters (%.2f against %.2f)" % [melee_at, ranged_at]
	for e in all:
		if Combat.dist(e.pos, lead.pos) > 4:
			return "%s keeps close (%d tiles off)" % [e.name, Combat.dist(e.pos, lead.pos)]
	return _problems(w)


func the_players_band_on_the_pad() -> String:
	var a := _band_out(8012)
	var w: World = a[0]
	var melee: Array = a[2]
	var ranged: Array = a[3]
	var pc = w.pc_entity()
	var lead = a[1]
	pc.pos = lead.pos
	lead.pos = Places.free_beside(w, Rect2i(lead.pos + Vector2i(0, 3), Vector2i.ONE), lead.pos + Vector2i(0, 3))
	var fs: Array = melee + ranged
	if Sally.start(w, defs, pc, {"k": "patrol", "x": pc.pos.x, "y": pc.pos.y, "p": ""}, fs) != "":
		return "the player's band should set out"
	# Walk the pad along whichever way is open for a dozen tiles (the designer led them out on it)
	var way := Vector2i.ZERO
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var ok := true
		for k in range(1, 13):
			if not Duel._open(w, pc.pos + d * k, 0):
				ok = false
				break
		if ok:
			way = d
			break
	if way == Vector2i.ZERO:
		return "no open way for the pad"
	var shared := 0
	var front := [0.0, 0]
	var back := [0.0, 0]
	for m in 12:
		_go(w, {"type": "walk_dir", "dx": way.x, "dy": way.y})
		Sim.run(w, defs, 60)
		_fed(w)
		if m >= 3:
			shared += _shared([pc] + fs)
			for e in melee:
				front[0] += _ahead(pc, e, way)
				front[1] += 1
			for e in ranged:
				back[0] += _ahead(pc, e, way)
				back[1] += 1
	pc.action = null   # (the thumb lifts)
	for m in 6:
		Sim.run(w, defs, 60)
		_fed(w)
	var melee_at: float = front[0] / maxf(1.0, float(front[1]))
	var ranged_at: float = back[0] / maxf(1.0, float(back[1]))
	print("  (on the pad: tiles shared %d pair-minutes; hand to hand %.2f, shooters %.2f tiles ahead of you; stopped: you %s, hand to hand %s, shooters %s)" % [
			shared, melee_at, ranged_at, pc.pos, melee.map(func(e): return e.pos), ranged.map(func(e): return e.pos)])
	if _shared([pc] + fs) > 0:
		return "stopped, nobody shares a tile with you or each other (%s)" % [([pc] + fs).map(func(e): return e.pos)]
	if melee_at <= ranged_at + 0.5:
		return "hand to hand ahead of the shooters (%.2f against %.2f)" % [melee_at, ranged_at]
	if shared > 4:
		return "on the pad, hardly anyone shares a tile (%d)" % shared
	return _problems(w)


func into_formation_when_the_fight_starts() -> String:
	var a := _band_out(8013)
	var w: World = a[0]
	var lead = a[1]
	var melee: Array = a[2]
	var ranged: Array = a[3]
	var to: Vector2i = a[4]
	if to.x < 0:
		return "nowhere open to walk to"
	for e in [lead] + melee + ranged:
		e.hp_max = 40
		e.hp = 40
	lead.ai["formation"] = "shield_wall"
	Sally.start(w, defs, lead, {"k": "patrol", "x": to.x, "y": to.y, "p": ""}, melee + ranged)
	var walked := 0
	for m in 40:   # (on the march: a few tiles walked in the column first)
		Sim.run(w, defs, 60)
		_fed(w)
		if lead.action != null and String(lead.action.type) == "walk":
			walked += 1
		if walked >= 5:
			break
	if walked < 5:
		return "the band should be on the march"
	var f: Vector2i = March.heading(w, lead, melee + ranged)
	var marched: Array = (melee + ranged).map(func(e): return e.pos)
	var foes := []
	var at: Vector2i = lead.pos + f * 9
	for i in 3:
		var p: Vector2i = Places.free_beside(w, Rect2i(at + Vector2i(i - 1, 0), Vector2i.ONE), at)
		var r = Duel.person(w, defs, "Raider%d" % i, p, ["club"], "aggressive", "melee")
		r.hostile = true
		r.hp_max = 40
		r.hp = 40
		foes.append(r)
	for r in foes:
		Combat.engage(w, defs, r, lead)
	Formations.forget()
	var placed := -1
	for i in 40:
		Sim.run(w, defs, int(defs.config.combat.round_seconds))
		_fed(w)
		if Formations.formation_of(w, defs, lead) != "shield_wall":
			return "the leader's formation stands"
		var at_place := 0
		var counted := 0
		for e in melee + ranged:
			if not e.alive:
				continue
			counted += 1
			var p: Vector2i = Formations.place_of(w, defs, e)
			if p.x >= 0 and p == e.pos:
				at_place += 1
		if counted > 0 and at_place * 2 >= counted:
			placed = i
			break
	print("  (marching: %s; in the shield wall's places from round %d: leader %s, hand to hand %s, shooters %s)" % [marched, placed, lead.pos, melee.map(func(e): return e.pos), ranged.map(func(e): return e.pos)])
	if placed < 0:
		return "once the fight starts, they go to the formation's places (%s / %s)" % [(melee + ranged).map(func(e): return e.pos), (melee + ranged).map(func(e): return Formations.place_of(w, defs, e))]
	return ""


func waiting_they_spread_out() -> String:
	var a := _band_out(8014)
	var w: World = a[0]
	var melee: Array = a[2]
	var ranged: Array = a[3]
	var pc = w.pc_entity()
	var lead = a[1]
	pc.pos = lead.pos
	lead.pos = Places.free_beside(w, Rect2i(lead.pos + Vector2i(0, 3), Vector2i.ONE), lead.pos + Vector2i(0, 3))
	var fs: Array = melee + ranged
	Sally.start(w, defs, pc, {"k": "patrol", "x": pc.pos.x, "y": pc.pos.y, "p": ""}, fs)
	var why := _go(w, {"type": "order", "o": "wait"})
	if why != "":
		return "Wait here: %s" % why
	var spot: Vector2i = Orders.spot(Orders.of(pc))
	pc.pos = Places.free_beside(w, Rect2i(spot + Vector2i(0, 8), Vector2i.ONE), spot + Vector2i(0, 8))   # (you walk off)
	for m in 10:
		Sim.run(w, defs, 60)
		_fed(w)
	print("  (waiting about %s: %s)" % [spot, fs.map(func(e): return e.pos)])
	if _shared(fs) > 0:
		return "waiting, each on a tile of their own (%s)" % [fs.map(func(e): return e.pos)]
	for e in fs:
		if Combat.dist(e.pos, spot) > Orders.WAIT_NEAR + 2:
			return "%s waits by the spot (%s, the spot %s)" % [e.name, e.pos, spot]
	return _problems(w)


func raiders_keep_their_places_on_the_road() -> String:
	var w := _world()
	var at: Vector2i = Places.area(w, "brackenford").get_center()
	var party := []
	for i in 4:
		var e = Duel.person(w, defs, "Raider%d" % i, at, ["club"] if i < 2 else ["sling"], "aggressive", "melee" if i < 2 else "ranged", {"strength": 14})
		e.ai["wandering"] = {"since": w.time, "from": "brackenford"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return "a band should be founded"
	var g = Groups.group_of(w, party[0])
	var store = Places.fullest_store(w, defs, Places.area(w, "homestead"))
	Inventory.add(store.storage, "dried_berries", 40)
	w.ledger_change("dried_berries", 40)
	for e in party:
		e.t2["fed"] = true
		e.pos = Places.free_beside(w, Rect2i(g.pos, Vector2i.ONE), e.pos) if e != party[0] else e.pos
		Raids.start(w, defs, e, {"place": "homestead", "store": store}, true)
	var store_at := Vector2i(int(store.pos[0]), int(store.pos[1]))
	var marched := 0
	var shared := 0
	var reached := false
	var t0 := w.time
	while w.time - t0 < 16 * Clock.HOUR:
		Sim.run(w, defs, 60)
		for e in party:
			if e.alive:
				for n in defs.ids("needs"):
					e.needs[n] = 100.0
		var going := party.filter(func(e): return e.alive and e.tier == 1 and e.ai.has("raid") and String(e.ai.raid.stage) == "going" \
				and not e.hostile and Combat.dist(e.pos, store_at) > Raids.HOSTILE_WITHIN + 2)
		if going.size() >= 2:
			marched += 1
			shared += _shared(going)
		if party.any(func(e): return e.alive and e.pos != null and e.tier == 1 and Combat.dist(e.pos, store_at) <= Raids.HOSTILE_WITHIN):
			reached = true
			break
	print("  (in the bubble on the road %d minutes, tiles shared %d pair-minutes; at the store: %s)" % [marched, shared, reached])
	if not reached:
		return "the raid should still reach the store (%s)" % [party.map(func(e): return [e.pos, e.tier, e.ai.get("raid", {}).get("stage", "")])]
	if marched > 0 and shared * 2 > marched:
		return "on the road the party keeps to a tile each (%d pair-minutes in %d)" % [shared, marched]
	return ""


func a_save_mid_march_goes_on_exactly() -> String:
	var a := _band_out(8015)
	var w: World = a[0]
	var lead = a[1]
	var to: Vector2i = a[4]
	if to.x < 0:
		return "nowhere open to walk to"
	Sally.start(w, defs, lead, {"k": "patrol", "x": to.x, "y": to.y, "p": ""}, a[2] + a[3])
	for m in 5:
		Sim.run(w, defs, 60)
		_fed(w)
	var w2 := _reload(w)
	if w2 == null:
		return "the world should reload"
	for m in 8:
		Sim.run(w, defs, 60)
		_fed(w)
		Sim.run(w2, defs, 60)
		_fed(w2)
	if _json(w) != _json(w2):
		return "the reloaded world should go on exactly as the unsaved one"
	return ""


# --- those sent to help -------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	Sim.run(w, defs, 5 * 60)
	return w


func _run(w: World, hours: int, until := Callable()) -> bool:
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		_fed(w)
		if until.is_valid() and until.call():
			return true
	return false


func _band(w: World, place: String) -> Dictionary:
	for on in Story.state(w, place).get("on", []):
		if on.has("g") or on.has("told"):
			return on
	return {}


func _camp(w: World, place: String, n := 3) -> Dictionary:
	var st = Places.stores(w, defs, Places.area(w, place))[0]
	Inventory.add(st.storage, "coin", 200)
	w.ledger_change("coin", 200)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, place, "greedy", {"n": n}):
		return {}
	var on := _band(w, place)
	on["nature"] = PLAIN.duplicate()
	return on


func _later(w: World, place: String, on: Dictionary, hours: int) -> void:
	on["strike"] = (w.time / Clock.HOUR + hours) * Clock.HOUR
	for c in Defend.calls_for(w, place, int(on.id)):
		c["at"] = int(on.strike)


func _call(w: World, place: String, on: Dictionary, d: String) -> Dictionary:
	for c in Defend.calls_for(w, place, int(on.id)):
		if String(c.d) == d:
			return c
	return {}


func _lean(w: World, place: String, traits: Array, regard: float, of: String) -> void:
	var h = Trouble.decider(w, defs, place)
	var o = Trouble.decider(w, defs, of)
	h.ai["traits"] = traits.duplicate()
	if o != null and o != h:
		Social.shift(w, h.id, o.id, regard - Social.opinion(w, h.id, o.id))


func sent_aid_takes_the_players_orders() -> String:
	var w := _world()
	var pact := Link.make(w, defs, "alliance", "homestead", "brackenford", 0, false, "check")
	_lean(w, "brackenford", ["bold", "caring"], 70.0, "homestead")
	var on := _camp(w, "homestead")
	if on.is_empty() or not on.has("g"):
		return "a band seen at home"
	if not _run(w, 40, func(): return w.pc_entity().ai.has("petition")):
		return "the band's demand should come"
	var t0 := w.time
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "refusing should work"
	var c := _call(w, "homestead", on, "brackenford")
	if c.is_empty() or c.ids.is_empty():
		return "the ally answers and sends (%s)" % [c]
	_later(w, "homestead", on, 30)
	if not _run(w, 14, func(): return int(c.there) == 1):
		return "they should reach home (%s)" % [Trip.state(w.entities.get(int(c.tg)))]
	var g = w.entities[int(c.tg)]
	var gid: int = g.id
	var aid: Array = [Trip.leader(w, g)] + Orders.following(w, Trip.leader(w, g))
	var pc = w.pc_entity()
	if Defend.aid_word(w, g) != "defend":
		return "they arrive defending"
	if not Defend.aid_for(w, pc).has(g):
		return "the player, of the place, can order them"
	var outsider = Trouble.decider(w, defs, "brackenford")
	if Defend.aid_refusal(w, defs, outsider, gid, "home") == "":
		return "someone not of the place gives them no orders"
	# Follow me
	pc.pos = Places.free_beside(w, Rect2i(aid[0].pos, Vector2i.ONE), aid[0].pos)
	var why := _go(w, {"type": "order", "o": "follow", "band": gid})
	if why != "":
		return "Follow me: %s" % why
	if Defend.aid_word(w, g) != "follow" or Defend.aid_commander(w, g) != pc:
		return "they follow the player now"
	if _go(w, {"type": "order", "o": "follow", "band": gid}) == "":
		return "the same order twice is refused"
	Formations.forget()
	for e in aid:
		if Formations.leader_of(w, defs, e) != pc:
			return "%s's side is led by the player now (%s)" % [e.name, Formations.leader_of(w, defs, e)]
	# Walk the player off a way: they come along, each to a tile of their own
	var way := Vector2i.ZERO
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if Duel._open(w, pc.pos + d * 10, 0) and not Pathing_find(w, pc.pos, pc.pos + d * 10).is_empty():
			way = d
			break
	if way == Vector2i.ZERO:
		return "nowhere to walk to"
	var dest: Vector2i = pc.pos + way * 10
	_go(w, {"type": "walk_to", "x": dest.x, "y": dest.y})
	for m in 60:   # (as long as the way round takes, and then a few minutes for whoever is behind)
		Sim.run(w, defs, 60)
		_fed(w)
		if m >= 30 and pc.action == null and aid.all(func(e): return Combat.dist(e.pos, pc.pos) <= 4):
			break
	var far := aid.filter(func(e): return Combat.dist(e.pos, pc.pos) > 4)
	print("  (following you: you %s, them %s)" % [pc.pos, aid.map(func(e): return e.pos)])
	if not far.is_empty():
		return "they keep with you (%s)" % [far.map(func(e): return [e.name, e.pos])]
	if _shared([pc] + aid) > 0:
		return "each on a tile of their own (%s)" % [aid.map(func(e): return e.pos)]
	# A fight of yours is theirs
	var m0 = null
	for id in on.members:
		var m = w.entities.get(int(id))
		if m != null and m.alive:
			m0 = m
			break
	if m0 == null:
		return "a band member to fight"
	m0.pos = Places.free_beside(w, Rect2i(pc.pos + way * 2, Vector2i.ONE), pc.pos)
	m0.hostile = true
	Combat.engage(w, defs, pc, m0)
	var joined := aid.filter(func(e): return not e.combat.is_empty())
	print("  (you fight %s: %d of them join you)" % [m0.name, joined.size()])
	if joined.is_empty():
		return "those following you join your fight"
	for e in [pc] + aid + [m0]:
		Combat.leave_combat(w, e)
	m0.hostile = false
	m0.pos = Places.free_beside(w, Rect2i(Places.area(w, "homestead").position - Vector2i(20, 20), Vector2i.ONE), m0.pos)
	# Defend
	why = _go(w, {"type": "order", "o": "defend", "band": gid})
	if why != "":
		return "Defend: %s" % why
	for m in 40:
		Sim.run(w, defs, 60)
		_fed(w)
	var spot := Vector2i(int(Trip.state(g).x), int(Trip.state(g).y))
	# (1.6, defenders_wait_alive: by the stores, or lending a hand about the village, no further than that goes)
	if Defend.aid_word(w, g) != "defend" or (Combat.dist(aid[0].pos, spot) > Trip.ARRIVE.defend + 2 \
			and not Places.area(w, "homestead").grow(int(load("res://sim/systems/seek.gd").WORK_NEAR)).has_point(aid[0].pos)):
		return "back to the stores (%s, the spot %s)" % [aid[0].pos, spot]
	# Go home, before the band strikes: a word kept, a little regard lost
	var was: Array = aid.map(func(e): return Social.opinion(w, e.id, pc.id))
	pc.pos = Places.free_beside(w, Rect2i(aid[0].pos, Vector2i.ONE), aid[0].pos)
	why = _go(w, {"type": "order", "o": "home", "band": gid})
	if why != "":
		return "Go home: %s" % why
	if not Defend.calls_for(w, "homestead", int(on.id)).filter(func(x): return String(x.d) == "brackenford").is_empty():
		return "their call is closed"
	if Trip.is_trip(g) and g.alive:
		return "their band goes home"
	if not _events(w, "defend_failed", t0).is_empty():
		return "Go home breaks nobody's word (%s)" % [_events(w, "defend_failed", t0)]
	if _events(w, "defend_kept", t0).is_empty():
		return "they came: their word kept"
	var over := _events(w, "trip_over", t0).filter(func(ev): return String(ev.data.get("k", "")) == "defend")
	if over.is_empty() or String(over[-1].data.outcome) != "released":
		return "the trip's end says they were sent home (%s)" % [over]
	if int(pact.get("broken", 0)) > 0 or not _events(w, "word_broken", t0).is_empty():
		return "the pact counts no broken word"
	for i in aid.size():
		var now: float = Social.opinion(w, aid[i].id, pc.id)
		if not is_equal_approx(now, clampf(float(was[i]) + Defend.SENT_BACK, -100.0, 100.0)):
			return "sent home before the band struck, %s thinks a little less of you (%.1f -> %.1f)" % [aid[i].name, was[i], now]
	for e in aid:
		if e.ai.has("sally") or e.ai.has("follow") or Groups.group_of(w, e) == g:
			return "%s is free to go home (%s)" % [e.name, e.ai.keys()]
	return _problems(w)


## The player sends fighters to Brackenford (an ally); Brackenford's head takes them out against the
## band and back; then sends them home after the band has struck.
func sent_aid_follows_an_npc_head() -> String:
	var w := _world()
	Link.make(w, defs, "alliance", "brackenford", "homestead", 0, false, "check")
	var head = Trouble.decider(w, defs, "brackenford")
	head.ai["traits"] = ["bold", "steady"]
	var on := _camp(w, "brackenford")
	if on.is_empty():
		return "a band at brackenford"
	var s := Story.state(w, "brackenford")
	var p := {}
	for it in s.next.duplicate():
		if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
			p = it.p
			s.next.erase(it)
	if p.is_empty():
		return "the band's demand should be on its way"
	p["place"] = "brackenford"
	Story.answered(w, defs, p, "refuse")
	_later(w, "brackenford", on, 40)
	var c := _call(w, "brackenford", on, "homestead")
	if c.is_empty():
		return "the player's home is called (%s)" % [Defend.calls(w)]
	var pc = w.pc_entity()
	if pc.ai.has("petition"):
		pc.ai.erase("petition")
	var picks: Array = Defend.sendable(w, defs, "homestead").slice(0, 2).map(func(e): return int(e.id))
	if picks.is_empty():
		return "someone at home to send"
	var why := _go(w, {"type": "defend", "call": int(c.id), "choice": "send", "ids": picks})
	if why != "":
		return "sending: %s" % why
	# The player goes to Brackenford too, so it's all in sight
	pc.pos = Places.free_beside(w, Rect2i(Places.area(w, "brackenford").get_center() + Vector2i(0, 6), Vector2i.ONE), Places.area(w, "brackenford").get_center())
	if not _run(w, 20, func(): return int(c.there) == 1):
		return "they should reach brackenford (%s)" % [Trip.state(w.entities.get(int(c.tg)))]
	_run(w, 1)
	var g = w.entities[int(c.tg)]
	var gid: int = g.id
	var t0 := w.time
	if Defend.aid_refusal(w, defs, pc, gid, "home") == "":
		return "the player isn't of brackenford: no orders from them"
	if head.combat.size() > 0 or not head.alive:
		return "the head is free to go out"
	head.pos = Places.free_beside(w, Rect2i(Trip.leader(w, g).pos, Vector2i.ONE), Trip.leader(w, g).pos)
	head.action = null
	var out_to: Vector2i = Places.free_beside(w, Rect2i(head.pos + Vector2i(0, 12), Vector2i.ONE), head.pos + Vector2i(0, 12))
	why = Sally.start(w, defs, head, {"k": "patrol", "x": out_to.x, "y": out_to.y, "p": "brackenford"}, [])   # (the head goes out: as against the band)
	if why != "":
		return "the head goes out: %s" % why
	if Defend.aid_commander(w, g) != head:
		return "going out, the head takes the aid with them (%s)" % [Trip.state(g)]
	if _events(w, "aid_order", t0).is_empty():
		return "the order is told"
	for m in 20:
		Sim.run(w, defs, 60)
		_fed(w)
	var aid: Array = [Trip.leader(w, g)] + Orders.following(w, Trip.leader(w, g))
	print("  (out with %s: they %s, the aid %s)" % [head.name, head.pos, aid.map(func(e): return e.pos)])
	if aid.any(func(e): return Combat.dist(e.pos, head.pos) > 4):
		return "the aid keeps with the head (%s at %s)" % [aid.map(func(e): return e.pos), head.pos]
	if _shared([head] + aid) > 0:
		return "out with the head, each on a tile of their own (%s)" % [aid.map(func(e): return e.pos)]
	Sally.end(w, defs, head, "recalled")
	if Defend.aid_commander(w, g) != null or Defend.aid_word(w, g) != "defend":
		return "back, they defend again (%s)" % [Trip.state(g)]
	# The band strikes; then the head sends them home: no broken word
	on["strike"] = w.time
	Defend.struck(w, defs, "brackenford", on)
	if String(c.get("res", "")) != "kept":
		return "they were there when it struck (%s)" % [c]
	var was: float = Social.opinion(w, aid[0].id, head.id)
	why = _go(w, {"type": "order", "o": "home", "band": gid, "who": head.id, "ai": true})
	if why != "":
		return "Go home from the head: %s" % why
	if Trip.is_trip(g) and g.alive:
		return "they go home"
	if not _events(w, "defend_failed", t0).is_empty():
		return "no word broken (%s)" % [_events(w, "defend_failed", t0)]
	if not is_equal_approx(Social.opinion(w, aid[0].id, head.id), was):
		return "sent home after the band struck, no regard lost (%.1f -> %.1f)" % [was, Social.opinion(w, aid[0].id, head.id)]
	return _problems(w)


func the_words() -> String:
	var w := _world()
	for o in Defend.AID_ORDERS:
		var t := EventText.told({"kind": "aid_order", "who": [w.pc, 99], "data": {"o": o, "n": 3, "p": "homestead", "d": "eastmere", "past": 0}, "t": w.time}, w, defs)
		if t == "" or t.contains("aid_order"):
			return "words for %s: %s" % [o, t]
		print("  %s" % t)
	var o2 := EventText.trip_outcome_words("released")
	if o2 == "released":
		return "words for a band sent home"
	var help: String = Help.text("pacts", defs) + Help.text("bands", defs) + Help.text("groups", defs)
	for want in ["Those sent to you", "On the march"]:
		if not help.contains(want):
			return "Help says how it works now (%s)" % want
	return ""
