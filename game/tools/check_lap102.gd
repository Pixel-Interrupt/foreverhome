extends SceneTree
## 1.0.2 (dog_aboard; the designer: "please make sure my companion dog gets on board longships, rafts,
## and coracles when I do - they don't need their own spot, they can sit on my lap. Make sure they eat
## from the ship stores if they get hungry."): systems/rafts.gd `lap_on`, `lap_off`, `lap_tick`.
##   godot --headless --path game --script res://tools/check_lap102.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Social := preload("res://sim/systems/social.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Args := preload("res://tools/args.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Store := preload("res://sim/save/store.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Atlas.build_days = 3
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["the_dog_boards_every_boat_in_the_lap", "the_dog_takes_no_seat", "the_dog_eats_from_the_hold", "with_none_in_the_hold_it_eats_from_the_pack",
			"the_dog_rides_through_a_reload", "a_dog_far_off_stays_ashore", "crew_bring_their_dog_too",
			"the_dog_sails_off_the_map"]:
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

func _world() -> World:
	var w := World.new()
	w.found(defs, 7, UTC, true)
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


## A berth: open water with more open water beside it (east), and dry open ground to its west.
func _berth(w: World) -> Array:
	var pc := w.pc_entity()
	for r in range(0, 200):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var land: Vector2i = p + Vector2i(-1, 0)
				if Rafts.floatable(w, p) and Rafts.floatable(w, p + Vector2i(1, 0)) and w.map.walkable(land) \
						and not w.map.has_tag(land, "water") and w.structure_at(land) == null and w.map.walkable(land + Vector2i(-1, 0)):
					return [p, land]
	return []


## The player's companion dog, at heel `off` tiles west of them.
func _dog(w: World, off := 1):
	var pc := w.pc_entity()
	var at: Vector2i = pc.pos + Vector2i(-off, 0)
	var dog = Animals.spawn_at(w, defs, "dog", at)
	dog.pos = at
	Social.form(w, "companion", dog.id, pc.id)
	dog.persistent = true
	_feed(dog)
	return dog


## The player on the bank beside a boat of `type` moored on the water, a dog at heel.
func _ready_to_board(w: World, type: String, dog_off := 1) -> Array:
	var b := _berth(w)
	if b.is_empty():
		return []
	var pc := w.pc_entity()
	pc.pos = b[1]
	pc.action = null
	var boat = w.add_structure(defs, type, b[0])
	var dog = _dog(w, dog_off)
	Tiers.update(w, defs)
	_feed(pc)
	return [boat, dog, b[0], b[1]]


# --- scenarios ------------------------------------------------------------------------------

func the_dog_boards_every_boat_in_the_lap() -> String:
	for type in ["raft", "coracle", "longship"]:
		var w := _world()
		var r := _ready_to_board(w, type)
		if r.is_empty():
			return "(a berth for the %s)" % type
		var pc := w.pc_entity()
		var dog = r[1]
		var why := Commands.apply(w, defs, {"type": "board"})
		if why != "":
			return "%s: board: %s" % [type, why]
		if int(dog.ai.get(Rafts.LAP, -1)) != pc.id or dog.pos != pc.pos:
			return "%s: the dog should come aboard in the lap (lap %s, at %s, the player at %s)" % [type, dog.ai.get(Rafts.LAP), dog.pos, pc.pos]
		var bad := _problems(w)
		if bad != "":
			return "%s aboard: %s" % [type, bad]
		# out onto the water a tile: the dog with them, a step at a time
		var was: Vector2i = pc.pos
		pc.pos = r[2] + Vector2i(1, 0)
		Rafts.moved(w, defs, pc, was)
		if dog.pos != pc.pos:
			return "%s: the dog should be carried with the boat (%s, the boat at %s)" % [type, dog.pos, pc.pos]
		Sim.run(w, defs, 5 * Clock.MINUTE)
		_feed(pc)
		if dog.pos != pc.pos or not Rafts.in_lap(w, dog):
			return "%s: a few minutes on, the dog should stay in the lap (%s, the player %s)" % [type, dog.pos, pc.pos]
		bad = _problems(w)
		if bad != "":
			return "%s afloat: %s" % [type, bad]
		# back to the bank and off: the dog steps off too, on dry ground
		was = pc.pos
		pc.pos = r[2]
		Rafts.moved(w, defs, pc, was)
		why = Commands.apply(w, defs, {"type": "leave_raft"})
		if why != "":
			return "%s: leave: %s" % [type, why]
		if dog.ai.has(Rafts.LAP) or not w.map.walkable(dog.pos) or Rafts.water(w, dog.pos) and not w.map.walkable(dog.pos):
			return "%s: the dog should step off with them onto dry ground (lap %s, at %s)" % [type, dog.ai.get(Rafts.LAP), dog.pos]
		Sim.run(w, defs, 5 * Clock.MINUTE)
		bad = _problems(w)
		if bad != "":
			return "%s ashore: %s" % [type, bad]
	return ""


func the_dog_takes_no_seat() -> String:
	var w := _world()
	var r := _ready_to_board(w, "longship")
	if r.is_empty():
		return "(a berth)"
	var pc := w.pc_entity()
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	var s: Dictionary = pc.ai[Rafts.KEY]
	if not Rafts.crew_ids(s).is_empty():
		return "the dog shouldn't be one of the crew: %s" % [Rafts.crew_ids(s)]
	# both seats still free for people
	var mates := []
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			mates.append(e)
		if mates.size() == Rafts.capacity(defs, s) - 1:
			break
	for m in mates:
		if m.tier != 1:
			Tiers.promote(w, defs, m)
		m.pos = pc.pos
		m.action = null
		_feed(m)
		var why := Rafts.seat(w, defs, pc, m, false)
		if why != "":
			return "a seat for %s with the dog aboard: %s" % [m.name, why]
	return _problems(w)


func the_dog_eats_from_the_hold() -> String:
	var w := _world()
	var r := _ready_to_board(w, "longship")
	if r.is_empty():
		return "(a berth)"
	var pc := w.pc_entity()
	var dog = r[1]
	var boat: Dictionary = r[0]
	var food := String(Companion.tames(defs, dog).eats[0])
	Inventory.add(boat.storage, food, 3)
	w.ledger_change(food, 3)
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	var was: Vector2i = pc.pos
	pc.pos = r[2] + Vector2i(1, 0)
	Rafts.moved(w, defs, pc, was)
	dog.needs["food"] = 20.0
	Sim.run(w, defs, 3 * Clock.MINUTE)
	_feed(pc)
	var hold: Array = pc.ai[Rafts.KEY].get("storage", [])
	if float(dog.needs.food) < 90.0:
		return "a hungry dog aboard should eat from the hold (food %.0f, hold %s)" % [float(dog.needs.food), hold]
	if Inventory.count(hold, food) != 2:
		return "one %s from the hold: %s" % [food, hold]
	if not Rafts.in_lap(w, dog) or dog.pos != pc.pos:
		return "and stay in the lap"
	return _problems(w)


## 1.6 (lap_eats_pack; the designer: "while on boats and carts, if a companion animal is travelling with me, they
## should eat out of my pack", "or the boat/cart storage"): the hold first, else the pack; a coracle has no hold.
func with_none_in_the_hold_it_eats_from_the_pack() -> String:
	for kind in ["coracle", "longship"]:
		for held in ([0, 1] if kind == "longship" else [0]):
			var w := _world()
			var r := _ready_to_board(w, kind)
			if r.is_empty():
				return "(a berth)"
			var pc := w.pc_entity()
			var dog = r[1]
			var food := String(Companion.tames(defs, dog).eats[0])
			var own := Inventory.count(pc.inventory, food)
			Inventory.add(pc.inventory, food, 2)
			w.ledger_change(food, 2 + held)
			if held > 0:
				Inventory.add(r[0].storage, food, held)
			if Commands.apply(w, defs, {"type": "board"}) != "":
				return "board"
			var was: Vector2i = pc.pos
			pc.pos = r[2] + Vector2i(1, 0)
			Rafts.moved(w, defs, pc, was)
			_feed(pc)
			dog.needs["food"] = 20.0
			Sim.run(w, defs, 3 * Clock.MINUTE)
			if float(dog.needs.food) < 90.0:
				return "%s: a hungry dog aboard should eat from the pack (food %.0f)" % [kind, float(dog.needs.food)]
			if Inventory.count(pc.inventory, food) != own + 1 + held:
				return "%s, %d in the hold: %d %s in the pack, of %d" % [kind, held, Inventory.count(pc.inventory, food), food, own + 2]
			var why := _problems(w)
			if why != "":
				return why
	return ""


func the_dog_rides_through_a_reload() -> String:
	var w := _world()
	var r := _ready_to_board(w, "coracle")
	if r.is_empty():
		return "(a berth)"
	var pc := w.pc_entity()
	var dog = r[1]
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	var was: Vector2i = pc.pos
	pc.pos = r[2] + Vector2i(1, 0)
	Rafts.moved(w, defs, pc, was)
	var res = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = res.world
	w2._defs = defs
	w2.checks = true
	var d2 = w2.entities.get(int(dog.id))
	var p2 = w2.pc_entity()
	if d2 == null or int(d2.ai.get(Rafts.LAP, -1)) != int(p2.id) or d2.pos != p2.pos:
		return "after a reload the dog should be in the lap still: %s" % ([] if d2 == null else [d2.ai.get(Rafts.LAP), d2.pos, p2.pos])
	Sim.run(w2, defs, 3 * Clock.MINUTE)
	if not Rafts.in_lap(w2, d2) or d2.pos != w2.pc_entity().pos:
		return "and ride on after it"
	return _problems(w2)


func a_dog_far_off_stays_ashore() -> String:
	var w := _world()
	var r := _ready_to_board(w, "raft", Rafts.LAP_REACH + 4)
	if r.is_empty():
		return "(a berth)"
	var dog = r[1]
	if not w.map.walkable(dog.pos):
		return "(the dog's ground)"
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	if dog.ai.has(Rafts.LAP) or dog.pos == w.pc_entity().pos:
		return "a dog %d tiles off shouldn't come aboard" % (Rafts.LAP_REACH + 4)
	return _problems(w)


## Parity, and the player seated: a villager's dog comes aboard when its keeper is taken aboard as
## one of the crew, and steps off when they are put ashore.
func crew_bring_their_dog_too() -> String:
	var w := _world()
	var r := _ready_to_board(w, "longship", Rafts.LAP_REACH + 20)
	if r.is_empty():
		return "(a berth)"
	var pc := w.pc_entity()
	var mate = null
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			mate = e
			break
	if mate == null:
		return "(a housemate)"
	if mate.tier != 1:
		Tiers.promote(w, defs, mate)
	mate.pos = pc.pos
	mate.action = null
	_feed(mate)
	var theirs = Animals.spawn_at(w, defs, "dog", r[3])
	theirs.pos = r[3]
	Social.form(w, "companion", theirs.id, mate.id)
	theirs.persistent = true
	_feed(theirs)
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	if Rafts.seat(w, defs, pc, mate, false) != "":
		return "seat"
	if int(theirs.ai.get(Rafts.LAP, -1)) != int(mate.id) or theirs.pos != pc.pos:
		return "the crew's dog should come aboard in their lap (%s, at %s)" % [theirs.ai.get(Rafts.LAP), theirs.pos]
	var was: Vector2i = pc.pos
	pc.pos = r[2] + Vector2i(1, 0)
	Rafts.moved(w, defs, pc, was)
	if theirs.pos != pc.pos:
		return "carried with the crew"
	was = pc.pos
	pc.pos = r[2]
	Rafts.moved(w, defs, pc, was)
	if Rafts.put_ashore(w, defs, pc, mate) != "":
		return "put ashore"
	if theirs.ai.has(Rafts.LAP) or not w.map.walkable(theirs.pos) or theirs.pos == pc.pos:
		return "put ashore, their dog goes with them (%s, at %s)" % [theirs.ai.get(Rafts.LAP), theirs.pos]
	return _problems(w)


## Off the map by longship (the designer wanted to sail off the map with their dog in a longship):
## the dog in the lap crosses with the boat and comes in aboard on the next land, in the lap still,
## and steps ashore there with them.
func the_dog_sails_off_the_map() -> String:
	var w := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + 4 * Clock.DAY
	w.found(defs, 5, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(5, "0,1"), "time": t})
	Atlas.begin_world(w, defs, "0,1")
	w._defs = defs
	w.checks = true
	var pc := w.pc_entity()
	var ex: int = w.map.width - 1
	var at := Vector2i(-1, -1)
	for y in range(4, w.map.height - 4):
		var p := Vector2i(ex, y)
		if Rafts.floatable(w, p) and Rafts.floatable(w, p + Vector2i(-1, 0)) and w.structure_at(p + Vector2i(-2, 0)) == null \
				and w.map.walkable(p + Vector2i(-2, 0)) and not w.map.has_tag(p + Vector2i(-2, 0), "water"):
			at = p
			break
	if at.x < 0:
		return "(open water at the east edge with a bank)"
	var berth := at + Vector2i(-1, 0)
	w.add_structure(defs, "longship", berth)
	pc.pos = berth + Vector2i(-1, 0)
	pc.action = null
	var dog = Animals.spawn_at(w, defs, "dog", pc.pos)
	dog.pos = pc.pos
	Social.form(w, "companion", dog.id, pc.id)
	dog.persistent = true
	_feed(dog)
	_feed(pc)
	Tiers.update(w, defs)
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	if not Rafts.in_lap(w, dog):
		return "the dog aboard before sailing"
	pc.pos = at
	Rafts.moved(w, defs, pc, berth)
	var why := Atlas.crossing_refusal(w, defs, Atlas.EAST)
	if why != "":
		return "the crossing: " + why
	var st := Store.new(ProjectSettings.globalize_path("user://check_lap102").path_join("edge"))
	var r := Atlas.cross(st, w, defs, Atlas.EAST, "1.0.2-check")
	if String(r.get("error", "")) != "":
		return "cross: " + String(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	var p2 := w2.pc_entity()
	var d2 = w2.entities.get(int(dog.id))
	if d2 == null or not d2.alive:
		return "the dog should cross with the boat"
	if Rafts.at_helm(p2) and (not Rafts.in_lap(w2, d2) or d2.pos != p2.pos):
		return "came in aboard: the dog in the lap still (%s at %s, the player at %s)" % [d2.ai.get(Rafts.LAP), d2.pos, p2.pos]
	var bad := _problems(w2)
	if bad != "":
		return "arrived: " + bad
	if Rafts.at_helm(p2) and Rafts.leave_refusal(w2, defs, p2) == "":
		if Commands.apply(w2, defs, {"type": "leave_raft"}) != "":
			return "ashore on the new land"
		if d2.ai.has(Rafts.LAP) or not w2.map.walkable(d2.pos):
			return "stepped ashore together (%s at %s)" % [d2.ai.get(Rafts.LAP), d2.pos]
	Sim.run(w2, defs, 10 * Clock.MINUTE)
	return _problems(w2)
