extends SceneTree
## 0.84 (boats): the designer's boat notes. A longship lies north, south, east or west only (a
## diagonal step squares to the nearer way it was lying); a single tile of water sticking out
## beside the way on is no fork; a made map's waters are one body you can sail across, and a grown
## map's are as they were; at the helm, out on the water at the map's edge, the boat crosses to the
## next land with its crew and hold (ledger and invariants on both maps); a band told to Take to
## the boats boards the boats moored near the player and follows the player's boat over the water,
## then steps ashore when the player does. tests/test_boats084.py runs it. Prints PASS/FAIL per
## scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_boats084.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-12T00:00:00Z"
const V := "0.84.0-check"

var defs: Defs
var out_dir := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = ProjectSettings.globalize_path("user://check_boats084")
	Atlas.build_days = 3
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["square_facings", "a_nub_is_not_a_fork", "made_waters_are_one", "across_the_edge_aboard",
			"take_to_the_boats"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, with_people)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 4)]


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _dry(w: World, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null \
			and not w.bridge_at(p) and Building.plan_at(w, defs, p) == null and w.map.place_at(p).is_empty()


## A block of dry open ground `size` big (a margin of 2 round it dry too), nearest `near`.
func _block(w: World, near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(0, 160, 3):
		for dy in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dy)) != r and r > 0:
					continue
				var o := near + Vector2i(dx, dy)
				var ok := true
				for y in range(o.y - 2, o.y + size.y + 2):
					for x in range(o.x - 2, o.x + size.x + 2):
						if not _dry(w, Vector2i(x, y)):
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return Vector2i(-1, -1)


func _line(from: Vector2i, d: Vector2i, n: int) -> Array:
	var out := []
	for i in n:
		out.append(from + d * i)
	return out


## check_sea077's test waterway, from its origin O: a channel east along y 0 (x 0..8); north up
## x 8 to y -3; east along y -3 (x 8..14); a side branch north up x 11 (y -4..-7); at (14, -3) a
## fork north (y -4..-6) and south (y -2..0). `extra`: more tiles carved.
func _waterway(w: World, o: Vector2i, extra := []) -> void:
	var t := []
	t += _line(o, Vector2i(1, 0), 9)
	t += _line(o + Vector2i(8, -1), Vector2i(0, -1), 3)
	t += _line(o + Vector2i(8, -3), Vector2i(1, 0), 7)
	t += _line(o + Vector2i(11, -4), Vector2i(0, -1), 4)
	t += _line(o + Vector2i(14, -4), Vector2i(0, -1), 3)
	t += _line(o + Vector2i(14, -2), Vector2i(0, 1), 3)
	for p: Vector2i in t + extra:
		w.map.set_terrain(p, "stream")


func _sail(w: World, pc, most := 6 * Clock.HOUR, keep := []) -> Array:
	var seen := [pc.pos]
	var t0: int = w.time
	while w.time - t0 < most and pc.action != null:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		for e in keep:
			_feed(e)
		if pc.pos != seen[-1]:
			seen.append(pc.pos)
	return seen


## The water bodies of a made map's rows (stream, reeds, ford: what a boat floats on), 4-connected:
## [[open water tiles, edges touched], ...] for those with 40 or more open tiles, biggest first.
func _bodies(rows: PackedStringArray) -> Array:
	var h := rows.size()
	var w := rows[0].length()
	var wet := PackedByteArray()
	wet.resize(w * h)
	for y in h:
		var b := rows[y].to_ascii_buffer()
		for x in w:
			if b[x] == 126 or b[x] == 114 or b[x] == 61:
				wet[y * w + x] = 1
	var seen := PackedByteArray()
	seen.resize(w * h)
	var out := []
	for i in w * h:
		if wet[i] == 0 or seen[i] == 1:
			continue
		seen[i] = 1
		var st := [i]
		var open := 0
		var edges := {}
		while not st.is_empty():
			var j: int = st.pop_back()
			var x := j % w
			var y := j / w
			if rows[y].unicode_at(x) == 126:
				open += 1
			if x == 0: edges["W"] = 1
			if y == 0: edges["N"] = 1
			if x == w - 1: edges["E"] = 1
			if y == h - 1: edges["S"] = 1
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := x + d.x
				var ny := y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var k := ny * w + nx
				if wet[k] == 1 and seen[k] == 0:
					seen[k] = 1
					st.append(k)
		if open >= 40:
			out.append([open, edges.keys()])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out


# --- scenarios ------------------------------------------------------------------------------

func square_facings() -> String:
	# the rule: a diagonal goes the square way nearer how it lay; a square way is kept
	var cases := [[Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 0)], [Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 1)],
			[Vector2i(-1, 1), Vector2i(0, -1), Vector2i(-1, 0)], [Vector2i(1, -1), Vector2i(0, -1), Vector2i(0, -1)],
			[Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(-1, 0)]]
	for c in cases:
		if Rafts.square(c[0], c[1]) != c[2]:
			return "square(%s, lying %s) = %s, want %s" % [c[0], c[1], Rafts.square(c[0], c[1]), c[2]]
	# a facing saved on a diagonal (before 0.84) lies along its east-west part
	if Rafts.face_of({"face": [1, -1]}) != Vector2i(1, 0) or Rafts.face_of({"face": [-1, 1]}) != Vector2i(-1, 0):
		return "an old diagonal facing: %s, %s" % [Rafts.face_of({"face": [1, -1]}), Rafts.face_of({"face": [-1, 1]})]
	# a longship stepping on a diagonal lies square, every way round
	var w := _world(7, false)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(12, 12))
	if o.x < 0:
		return "(no dry block)"
	o += Vector2i(4, 4)
	var pool := []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			pool.append(o + Vector2i(dx, dy))
	for p: Vector2i in pool:
		w.map.set_terrain(p, "stream")
	w.add_structure(defs, "longship", o + Vector2i(-3, 0))
	pc.pos = o + Vector2i(-3, 0)
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "(board)"
	pc.pos = o
	var lay := Rafts.face_of(pc.ai.raft)
	for d: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1)]:
		var from: Vector2i = pc.pos
		pc.pos = from + d
		Rafts.moved(w, defs, pc, from)
		var f := Rafts.face_of(pc.ai.raft)
		if f.x != 0 and f.y != 0:
			return "lies on a diagonal after stepping %s: %s" % [d, f]
		if f != Rafts.square(d, lay):
			return "stepping %s lying %s: lies %s, want %s" % [d, lay, f, Rafts.square(d, lay)]
		var saved: Array = pc.ai.raft.face
		if absi(int(saved[0])) + absi(int(saved[1])) != 1:
			return "saved facing %s" % [saved]
		lay = f
	return _problems(w)


func a_nub_is_not_a_fork() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(20, 14))
	if o.x < 0:
		return "(no dry block)"
	o += Vector2i(2, 10)
	# a single tile of water sticking out south at the bend, where the way on turns north
	var nub := o + Vector2i(8, 1)
	_waterway(w, o, [nub])
	if Rafts._leads_on(w, o + Vector2i(8, 0), nub) or not Rafts._leads_on(w, o + Vector2i(8, 0), o + Vector2i(8, -1)):
		return "the nub and the way on: %s, %s" % [Rafts._leads_on(w, o + Vector2i(8, 0), nub), Rafts._leads_on(w, o + Vector2i(8, 0), o + Vector2i(8, -1))]
	var bank := o + Vector2i(-1, 0)
	w.add_structure(defs, "longship", bank)
	pc.pos = bank
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "(board)"
	var why := Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why != "":
		return "set out: " + why
	var seen := _sail(w, pc)
	if seen.has(nub):
		return "went into the nub: %s" % [seen]
	if pc.pos != o + Vector2i(14, -3) or String(pc.ai.get("sail_end", "")) != "fork":
		return "past the nub, round the bend, to the real fork: at %s (want %s), %s; went %s" % [pc.pos, o + Vector2i(14, -3), pc.ai.get("sail_end", ""), seen]
	# the real fork is a fork still (two ways of three tiles each): and with a nub beside a way on
	# that isn't straight ahead either, the way on is taken
	return _problems(w)


func made_waters_are_one() -> String:
	for sd in [3, 9]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd)
		var bodies := _bodies(src.rows)
		if bodies.size() != 1:
			return "seed %d: %d bodies of 40+ open water: %s" % [sd, bodies.size(), bodies.slice(0, 5)]
		if (bodies[0][1] as Array).size() < 2:
			return "seed %d: the water reaches %s only" % [sd, bodies[0][1]]
	Mapgen._made = {}
	return ""   # (a grown map is left as it was: check_map056 holds the grown region tile for tile)


func across_the_edge_aboard() -> String:
	var w := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + 4 * Clock.DAY
	w.found(defs, 5, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(5, "0,1"), "time": t})
	Atlas.begin_world(w, defs, "0,1")
	w._defs = defs
	w.checks = true
	var pc := w.pc_entity()
	var ex: int = w.map.width - 1
	# open water on the east edge with water one in from it
	var at := Vector2i(-1, -1)
	for y in range(4, w.map.height - 4):
		var p := Vector2i(ex, y)
		if Rafts.floatable(w, p) and Rafts.floatable(w, p + Vector2i(-1, 0)) and w.structure_at(p + Vector2i(-2, 0)) == null:
			at = p
			break
	if at.x < 0:
		return "(open water at the east edge)"
	var berth := at + Vector2i(-1, 0)
	var ship = w.add_structure(defs, "longship", berth)
	if not ship.has("storage"):
		return "(a longship's hold)"
	Inventory.add(ship.storage, "firewood", 3)
	var held_item := String(ship.storage[0].item)
	var held := int(ship.storage[0].qty)
	w.ledger_change(held_item, held)
	pc.pos = berth + Vector2i(-1, 0)
	pc.action = null
	var why := Commands.apply(w, defs, {"type": "board"})
	if why != "":
		return "board: " + why
	# one of the household aboard too
	var mate = null
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person" and Places.home_id(w, e) == Places.home_id(w, pc) and Places.home_id(w, pc) != "":
			mate = e
			break
	if mate != null:
		mate.pos = pc.pos + Vector2i(-1, 0) if w.map.walkable(pc.pos + Vector2i(-1, 0)) else pc.pos
		if mate.tier != 1:
			Tiers.promote(w, defs, mate)
		mate.pos = pc.pos + Vector2i(-1, 0)
		mate.action = null
		_feed(mate)
		if Rafts.seat(w, defs, pc, mate, false) != "":
			mate = null
	pc.pos = at
	Rafts.moved(w, defs, pc, berth)
	if mate != null and mate.pos != pc.pos:
		Rafts.crew_tick(w, defs, mate)
	if Atlas.off_edge(w, pc.pos, Vector2i(1, 0)) != Atlas.EAST:
		return "the edge isn't seen from the water: %s" % pc.pos
	why = Atlas.crossing_refusal(w, defs, Atlas.EAST)
	if why != "":
		return "afloat at the edge, the crossing is refused: " + why
	var p0 := _problems(w)
	if p0 != "":
		return "before: " + p0
	var st := Store.new(out_dir.path_join("edge"))
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V)
	if String(r.get("error", "")) != "":
		return "cross: " + String(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	var p2 := w2.pc_entity()
	if w2.cell != "1,1" or not Rafts.at_helm(p2):
		return "arrived %s at the helm %s" % [w2.cell, Rafts.at_helm(p2)]
	if not Rafts.water(w2, p2.pos) or p2.pos.x > Atlas.EDGE_WATER - 1:
		# (a land with no water at the west edge brings the boat in beached: allowed, but this seed has it)
		return "came in on the water at the west edge: %s (water %s)" % [p2.pos, Rafts.water(w2, p2.pos)]
	var hold: Array = p2.ai.raft.get("storage", [])
	if Inventory.count(hold, held_item) != held:
		return "the hold came too: %s" % [hold]
	if mate != null:
		var m2 = w2.entities.get(int(mate.id))
		if m2 == null or not m2.alive or Rafts.helm_of(w2, m2) != p2 or m2.pos != p2.pos:
			return "the crew came aboard: %s" % (["missing"] if m2 == null else [m2.alive, m2.pos, p2.pos, m2.ai.get("crew")])
	var bad := _problems(w2)
	if bad != "":
		return "arrived: " + bad
	# sail on and step ashore on the new land
	Sim.run(w2, defs, 10 * Clock.MINUTE)
	bad = _problems(w2)
	if bad != "":
		return "after: " + bad
	# the land left: the boat isn't there, its hold left the ledger with it
	var back: Dictionary = st.load_map("0,1", defs)
	for s in back.world.structures:
		if int(s.id) == int(ship.id):
			return "the boat stayed behind on the land left"
	return _problems(back.world).replace("invariants", "the land left")


func take_to_the_boats() -> String:
	var w := _world(7, true)
	var pc := w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(20, 14))
	if o.x < 0:
		return "(no dry block)"
	o += Vector2i(4, 10)
	_waterway(w, o)
	var mine := o + Vector2i(-1, 0)
	var theirs := o + Vector2i(2, 1)
	var far_boat := o + Vector2i(4, 1)
	w.add_structure(defs, "longship", mine)
	var ship = w.add_structure(defs, "longship", theirs)
	w.add_structure(defs, "coracle", far_boat)
	# a band of three, led out from here
	var band := []
	for i in 4:
		var e = Chronicle._new_adult(w, defs, "Oar%d" % i, w.time - 28 * Clock.year_seconds(defs.config.calendar), "homestead")
		e.ai["traits"] = ["bold", "steady"]
		Social.shift(w, e.id, w.pc, 60.0 - Social.opinion(w, e.id, w.pc))
		e.ai["offered_at"] = 1 << 40
		band.append(e)
	if Commands.apply(w, defs, {"type": "trip_set", "k": "patrol", "to": "home"}) != "":
		return "(trip_set)"
	pc.pos = o + Vector2i(-2, 0)
	pc.action = null
	var spots := [o + Vector2i(-3, 1), o + Vector2i(-2, 1), o + Vector2i(-3, -1), o + Vector2i(-2, -1)]
	for i in band.size():
		var e = band[i]
		e.pos = spots[i]
		e.action = null
		if e.tier != 1:
			Tiers.promote(w, defs, e)
		e.pos = spots[i]
		_feed(e)
	for e in band:
		var j := Commands.apply(w, defs, {"type": "ask_join", "of": e.id})
		if j != "":
			return "(ask_join %s: %s)" % [e.name, j]
	var out := Commands.apply(w, defs, {"type": "set_out"})
	if out != "":
		return "(set out: %s)" % out
	for i in band.size():
		band[i].pos = spots[i]
		band[i].action = null
	if Orders.following(w, pc).size() != band.size():
		return "(the band follows: %d)" % Orders.following(w, pc).size()
	# the order: the boat beside the player is theirs; the longship (helm and two) and the coracle
	# (one) are shared out, nearest the player first
	var why := Commands.apply(w, defs, {"type": "order", "o": "board"})
	if why != "":
		return "the order: " + why
	var seats := {}
	for e in band:
		var a = e.ai.get("boat")
		if not (a is Array):
			return "%s has no boat to take" % e.name
		seats["%d:%d" % [int(a[0]), int(a[1])]] = e
	if seats.size() != 4 or not seats.has("%d:0" % int(ship.id)) or not seats.has("%d:2" % int(ship.id)):
		return "seats shared out: %s" % [seats.keys()]
	if Orders.refusal(w, defs, pc, "board") != "":
		return "given again (to share out afresh): %s" % Orders.refusal(w, defs, pc, "board")
	# they go and board
	var crew_of := func(): return band.filter(func(e): return Rafts.aboard(e))
	for m in 90:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
		for e in band:
			_feed(e)
		if crew_of.call().size() == band.size():
			break
	if crew_of.call().size() != band.size():
		return "all aboard their boats in 90 minutes: %s" % [band.map(func(e): return [e.name, e.pos, Rafts.aboard(e), e.ai.get("boat")])]
	var helm = null
	for e in band:
		if Rafts.at_helm(e) and int(e.ai.raft.id) == int(ship.id):
			helm = e
	if helm == null or Rafts.crew_ids(helm.ai.raft).size() != 2:
		return "the longship's helm and two crew: %s" % [band.map(func(e): return [e.name, Rafts.at_helm(e), e.ai.get("crew")])]
	var p := _problems(w)
	if p != "":
		return "aboard: " + p
	# waiting for the player: nobody sails off
	var held_at: Vector2i = helm.pos
	Sim.run(w, defs, 20 * Clock.MINUTE)
	if helm.pos != held_at or not Rafts.aboard(helm):
		return "the helm waits for the player to board: %s -> %s" % [held_at, helm.pos]
	# the player boards and sails: the longship follows over the water
	why = Commands.apply(w, defs, {"type": "board"})
	if why != "" or not Rafts.at_helm(pc):
		return "the player boards: " + why
	why = Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why != "":
		return "set out: " + why
	var seen := _sail(w, pc, 6 * Clock.HOUR, band)
	if pc.pos != o + Vector2i(14, -3):
		return "(the player's voyage to the fork: %s, want %s, %s; the helm %s, went %s)" % [pc.pos, o + Vector2i(14, -3), pc.ai.get("sail_end", ""), helm.pos, seen]
	var close := false
	for m in 90:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
		for e in band:
			_feed(e)
		if Combat_dist(helm.pos, pc.pos) <= Rafts.CONVOY_NEAR + 1:
			close = true
			break
	if not close or not Rafts.water(w, helm.pos) or not Rafts.at_helm(helm):
		return "the longship followed the player's boat: helm %s, player %s, afloat %s" % [helm.pos, pc.pos, Rafts.water(w, helm.pos)]
	for cid in Rafts.crew_ids(helm.ai.raft):
		if w.entities[int(cid)].pos != helm.pos:
			return "its crew ride with it"
	p = _problems(w)
	if p != "":
		return "following: " + p
	# the player steps ashore: so do they
	why = Commands.apply(w, defs, {"type": "leave_raft"})
	if why != "":
		return "(the player steps off: %s)" % why
	for m in 120:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
		for e in band:
			_feed(e)
		if crew_of.call().is_empty():
			break
	if not crew_of.call().is_empty():
		return "ashore when the player is: %s" % [crew_of.call().map(func(e): return [e.name, e.pos])]
	for e in band:
		if e.ai.has("boat") or e.ai.has("convoy"):
			return "%s keeps a boat to take" % e.name
	return _problems(w)


func Combat_dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
