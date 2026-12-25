extends SceneTree
## 0.79: raiders walk in (the designer, 2026-12-06: "something weird happened with my fight with
## Demelza, Zug, Fern, Milo. They just kind of appeared one by one in the homestead and got
## insta-popped each time. No notifications or anything, just a fight.").
## An hour away is a whole hour's road at once, so the step that crossed the bubble's edge set each
## raider down on the store at their own minute of the hour, and they were promoted there one by one
## (Raids.hour_away). Now an abstract step stops at the bubble's edge (Tiers.toward, Tiers.edge,
## Tiers.arrive), a band's raid travels as a party at the slowest one's pace (Raids.party_of), and
## the household is told once as they come in (Raids.came_in, event `raiders_near`, DANGER toast).
## tests/test_raid079.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-06T00:00:00Z"
const NEAR_STORE := 12   # the old jump set raiders down within this of the store

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["raiders_come_in_from_the_edge_together", "the_party_keeps_together_away", "warned_once_a_raid",
			"save_and_load_mid_approach", "a_step_that_never_comes_near_is_the_plain_road", "a_caller_comes_in_at_the_edge",
			"a_camp_moved_near_is_walked_into", "the_words"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 60)
	return w


## A band of four camped by Brackenford, set out at once for the homestead's fullest store, boldly.
## {w, g, raiders, store}
func _raid(p_seed := 7) -> Dictionary:
	var w := _world(p_seed)
	var at: Vector2i = Places.area(w, "brackenford").get_center()
	var party := []
	for i in 4:
		var e = Duel.person(w, defs, "Raider%d" % i, at, ["club"], "aggressive", "melee", {"strength": 14})
		e.ai["wandering"] = {"since": w.time, "from": "brackenford"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return {}
	var g = Groups.group_of(w, party[0])
	var store = Places.fullest_store(w, defs, Places.area(w, "homestead"))
	Inventory.add(store.storage, "dried_berries", 40)
	w.ledger_change("dried_berries", 40)
	for e in party:
		e.t2["fed"] = true
		e.pos = Places.free_beside(w, Rect2i(g.pos, Vector2i.ONE), e.pos) if e != party[0] else e.pos   # (a little apart at the camp)
		Raids.start(w, defs, e, {"place": "homestead", "store": store}, true)
	party.sort_custom(func(a, b): return a.id < b.id)
	return {"w": w, "g": g, "raiders": party, "store": store}


## Runs minute by minute until every raider has come into the bubble (or `hours` pass); for each,
## [minute promoted, distance from the store then, distance from the player then]. `away` gets the
## most two raiders were apart while every one of them was away, after the first hour.
func _approach(r: Dictionary, hours := 14, away := []) -> Dictionary:
	var w: World = r.w
	var pc = w.pc_entity()
	var store_at := Vector2i(int(r.store.pos[0]), int(r.store.pos[1]))
	var seen := {}
	var t0: int = w.time
	var spread := 0
	while w.time - t0 < hours * Clock.HOUR and seen.size() < r.raiders.size():
		Sim.run(w, defs, 60)
		var all_away := true
		for e in r.raiders:
			if not e.alive:
				seen[e.id] = seen.get(e.id, [-1, -1, -1])
				continue
			if e.tier == 1 and not seen.has(e.id):
				seen[e.id] = [int((w.time - t0) / 60), roundi((Vector2(e.pos) - Vector2(store_at)).length()), roundi((Vector2(e.pos) - Vector2(pc.pos)).length())]
			if e.tier == 1:
				all_away = false
		if all_away and w.time - t0 > Clock.HOUR:
			for a in r.raiders:
				for b in r.raiders:
					if a.alive and b.alive and a.pos != null and b.pos != null:
						spread = maxi(spread, maxi(absi(a.pos.x - b.pos.x), absi(a.pos.y - b.pos.y)))
	away.append(spread)
	return seen


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p: Array = Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append(ev.data)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 3)]


# --- scenarios -------------------------------------------------------------------------------------

## The designer's fight: four of a band out for the homestead's store. Before, each was promoted on
## or beside the store at their own minute of the hour; now all four come in at the bubble's edge
## within a couple of minutes of each other, and walk the rest.
func raiders_come_in_from_the_edge_together() -> String:
	var r := _raid()
	if r.is_empty():
		return "no band"
	var seen := _approach(r)
	if Args.parse().has("verbose"):
		print("  [minute in, tiles from the store, tiles from the player]: %s" % [seen])
	var r_b: float = float(defs.config.tiers.bubble_radius)
	var mins := []
	for e in r.raiders:
		if not seen.has(e.id):
			return "%s never came into the bubble: %s" % [e.name, seen]
		var s: Array = seen[e.id]
		if int(s[0]) < 0:
			continue
		mins.append(int(s[0]))
		if int(s[1]) <= NEAR_STORE:
			return "%s came in %d tiles from the store (appeared at it): %s" % [e.name, int(s[1]), seen]
		if float(s[2]) < r_b - 4.0:
			return "%s came in %d tiles from the player, not at the bubble's edge (%d): %s" % [e.name, int(s[2]), int(r_b), seen]
	if mins.size() < 2:
		return "too few came: %s" % [seen]
	if mins.max() - mins.min() > 2:
		return "they came in one by one (minutes %s), not together" % [mins]
	return _problems(r.w)


## Away, the party walks as one: after the first hour no two raiders are more than two tiles apart.
func the_party_keeps_together_away() -> String:
	var r := _raid()
	var away := []
	var seen := _approach(r, 14, away)
	if seen.is_empty():
		return "nobody came"
	if int(away[0]) > 2:
		return "the party was %d tiles apart on the road" % int(away[0])
	return ""


## One `raiders_near` for the raid, naming all four, as they come in; none from a raid elsewhere.
func warned_once_a_raid() -> String:
	var r := _raid()
	_approach(r)
	var told := _events(r.w, "raiders_near")
	if told.size() != 1:
		return "told %d times: %s" % [told.size(), told]
	var who: Array = told[0].who
	for e in r.raiders:
		if not who.has(e.id):
			return "the warning leaves out %s: %s" % [e.name, told[0]]
	Sim.run(r.w, defs, 2 * Clock.HOUR)
	if _events(r.w, "raiders_near").size() != 1:
		return "told again as the fight went on"
	return ""


## Saved with the party an hour's road out, and loaded, the party comes in exactly as the unsaved world's does.
func save_and_load_mid_approach() -> String:
	var r := _raid()
	var w: World = r.w
	var from: Vector2i = r.raiders[0].pos
	for i in 60:   # (to the party's first hour on the road: it is on its way when saved)
		Sim.run(w, defs, 60)
		if r.raiders[0].pos != from:
			break
	if r.raiders[0].pos == from:
		return "the party never set off"
	if r.raiders.any(func(e): return e.tier == 1):
		return "already in the bubble an hour out"
	var d := Codec.to_dict(w, defs, "check")
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	w2._defs = defs
	w2.checks = true
	var r2 := {"w": w2, "g": w2.entities[r.g.id], "store": null, "raiders": r.raiders.map(func(e): return w2.entities[e.id])}
	for s in w2.structures:
		if int(s.id) == int(r.store.id):
			r2.store = s
	var a := _approach(r)
	var b := _approach(r2)
	if JSON.stringify(a) != JSON.stringify(b):
		return "after a reload they came in otherwise: %s / %s" % [a, b]
	if _events(w, "raiders_near").size() != _events(w2, "raiders_near").size():
		return "the warning differs after a reload"
	return _problems(w2)


## Tiers.toward is Roads.toward's road tile for tile when it never comes within the bubble, or
## starts inside it; from outside, it stops at the first tile within bubble_radius.
func a_step_that_never_comes_near_is_the_plain_road() -> String:
	var w := _world()
	var Tiers = load("res://sim/systems/tiers.gd")
	var Roads = load("res://sim/systems/roads.gd")
	var pc = w.pc_entity()
	var r_b: float = float(defs.config.tiers.bubble_radius)
	var brack: Vector2i = Places.area(w, "brackenford").get_center()
	var east: Vector2i = Places.area(w, "eastmere").get_center()
	for tiles in [10, 60, 200]:
		if Tiers.toward(w, defs, brack, east, tiles) != Roads.toward(w.map, brack, east, tiles):
			return "away from the player the road changed (%d tiles)" % tiles
	var near := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	if Tiers.toward(w, defs, near, brack, 60) != Roads.toward(w.map, near, brack, 60):
		return "from inside the bubble the road changed"
	var got := brack
	for i in 10:   # (a step plans no further than Roads' stage: several hours from Brackenford)
		got = Tiers.toward(w, defs, got, pc.pos, 200)
		if Tiers.in_bubble(w, defs, got):
			break
	var d: float = (Vector2(got) - Vector2(pc.pos)).length()
	if d > r_b or d < r_b - 3.0:
		return "a step into the bubble ended %.1f tiles from the player (edge %d)" % [d, int(r_b)]
	if not Tiers.in_bubble(w, defs, got):
		return "the edge tile isn't in the bubble"
	return ""


## A friend calling on the player (Kindness.hour_away) and a tithe on its way come in at the edge:
## the same step (Raids._toward with defs), so one check of the hour for the caller.
func a_caller_comes_in_at_the_edge() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var r_b: float = float(defs.config.tiers.bubble_radius)
	var e = null
	for o in w.living_people():
		if o.tier == 2 and o.kind == "person" and o.pos != null and (Vector2(o.pos) - Vector2(pc.pos)).length() > r_b + 30:
			e = o
			break
	if e == null:
		return "nobody away"
	var Kindness = load("res://sim/systems/kindness.gd")
	e.ai["calling"] = {"from": w.time, "until": w.time + 12 * Clock.HOUR, "met": false}
	for i in 8:
		Kindness.hour_away(w, defs, e)
		if (Vector2(e.pos) - Vector2(pc.pos)).length() <= r_b:
			break
	var d: float = (Vector2(e.pos) - Vector2(pc.pos)).length()
	if d > r_b or d < r_b - 3.0:
		return "the caller stopped %.1f tiles from the player" % d
	return ""


## A band's camp moved within the player's reach (Groups.relocate: a band come to ask): its people
## away are set down at the bubble's edge on their way, not at the camp; promotion keeps them there.
func a_camp_moved_near_is_walked_into() -> String:
	var r := _raid()
	var w: World = r.w
	var g = r.g
	for e in r.raiders:
		e.ai.erase("raid")
		e.hostile = false
	var pc = w.pc_entity()
	var spot: Vector2i = Groups.camp_spot(w, defs, pc.pos, Vector2i(-1, -1), 12)
	if spot.x < 0 or (Vector2(spot) - Vector2(pc.pos)).length() > float(defs.config.tiers.bubble_radius):
		return "no camp spot near the player (%s)" % spot
	Groups.relocate(w, defs, g, spot)
	var r_b: float = float(defs.config.tiers.bubble_radius)
	for e in Groups.members(w, g):
		var d: float = (Vector2(e.pos) - Vector2(pc.pos)).length()
		if e.tier == 2 and (d < r_b - 3.0 or String(e.t2.get("activity", "")) != "travel"):
			return "%s set down %.1f tiles from the player (%s)" % [e.name, d, e.t2]
	Sim.run(w, defs, 60)
	for e in Groups.members(w, g):
		if e.tier != 1:
			return "%s not promoted at the edge" % e.name
		if (Vector2(e.pos) - Vector2(spot)).length() < 10.0:
			return "%s promoted at the camp" % e.name
	return _problems(w)


func the_words() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g = {"cx": pc.pos.x, "cy": pc.pos.y}
	var ev := {"t": w.time, "kind": "raiders_near", "who": [1, 2, 3, 4], "data": {"place": "homestead", "by": "Zug's band", "n": 4,
			"x": pc.pos.x + 40, "y": pc.pos.y + 3, "cx": g.cx, "cy": g.cy}}
	var s: String = EventText.told(ev, w, defs)
	if s != "Raiders from Zug's band, coming from the east: four of them.":
		return "said: %s" % s
	ev.data.merge({"n": 1, "x": pc.pos.x - 30, "y": pc.pos.y - 30, "place": "brackenford"}, true)
	ev.who = [1]
	s = EventText.told(ev, w, defs)
	if s != "A raider from Zug's band, coming from the north-west for Brackenford.":
		return "said: %s" % s
	return ""
