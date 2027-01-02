extends SceneTree
## 0.77 Viking: boats (systems/rafts.gd, the raft's engine with a crew, a hold and a heading;
## systems/sea.gd, raiders by longship). Each boat built; boarded with a crew, to its capacity and no
## further; a hold aboard; a longship on a heading following the water past a bend and a fork without
## running aground, choosing the branch nearest the heading, stopping where it can't choose; under a
## bridge; over a ford; stopped at the map's edge; a band raiding by longship and landing (in the
## bubble and away); saved and loaded mid-voyage. 0.83.1: the player's band comes aboard with them (to
## the boat's capacity, nearest first; not strangers, not the sleeping, not the far off) and steps
## off with them onto tiles of their own. With --playtest, a voyage on the designer's world.
##   godot --headless --path game --script res://tools/check_sea077.gd -- [--only name] [--playtest /abs/world.json]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Sea := preload("res://sim/systems/sea.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")
const Trip := preload("res://sim/systems/trip.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["each_boat_is_built", "a_crew_aboard_and_no_more", "a_hold_aboard", "a_heading_follows_the_water",
			"the_branch_nearest_the_heading", "a_coracle_holds_a_heading_and_a_raft_doesnt", "a_fork_it_cant_choose", "under_a_bridge", "over_a_ford", "stopped_at_the_maps_edge",
			"the_pad_takes_the_helm_back", "saved_and_loaded_mid_voyage", "a_band_builds_a_longship", "a_band_raids_by_longship_and_lands",
			"a_band_raids_by_water_away", "the_band_comes_aboard_and_steps_off", "riders_get_off_by_themselves", "a_band_bigger_than_the_boat", "only_the_band_and_only_awake",
			"on_the_playtest_world"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _reload(w: World) -> World:
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = back.world
	w2._defs = defs
	w2.checks = true
	return w2


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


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


## Channels of stream carved into dry ground (Map.set_terrain, as a ford broken up is): a world's
## own map, so no other world sees it.
func _carve(w: World, tiles: Array, kind := "stream") -> void:
	for p: Vector2i in tiles:
		w.map.set_terrain(p, kind)


func _run_line(from: Vector2i, d: Vector2i, n: int) -> Array:
	var out := []
	for i in n:
		out.append(from + d * i)
	return out


## The test waterway, from its origin O (all on dry ground):
##   the bank at O + (-1, 0); a channel east along y 0 (x 0..8); north up x 8 to y -3; east along
##   y -3 (x 8..14); a side branch north up x 11 (y -4..-7, a dead end); at (14, -3) the way on east
##   is land and it splits north (y -4..-6) and south (y -2..0): a fork square to an east heading.
func _waterway(w: World, o: Vector2i) -> void:
	var t := []
	t += _run_line(o, Vector2i(1, 0), 9)
	t += _run_line(o + Vector2i(8, -1), Vector2i(0, -1), 3)
	t += _run_line(o + Vector2i(8, -3), Vector2i(1, 0), 7)
	t += _run_line(o + Vector2i(11, -4), Vector2i(0, -1), 4)
	t += _run_line(o + Vector2i(14, -4), Vector2i(0, -1), 3)
	t += _run_line(o + Vector2i(14, -2), Vector2i(0, 1), 3)
	_carve(w, t)


## A world with the test waterway, the player at the helm of a longship beached at its bank.
func _afloat(with_people := false, boat := "longship") -> Dictionary:
	var w := _world(7, with_people)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(20, 14))
	if o.x < 0:
		return {"why": "(no dry block)"}
	o += Vector2i(2, 10)
	_waterway(w, o)
	var bank := o + Vector2i(-1, 0)
	w.add_structure(defs, boat, bank)
	pc.pos = bank
	var why := Commands.apply(w, defs, {"type": "board"})
	if why != "":
		return {"why": "board: " + why}
	return {"w": w, "pc": pc, "o": o, "why": ""}


## Runs time until the player's voyage ends (or `most` game seconds), every tile they stand on
## noted. Returns [tiles, aground?].
func _sail(w: World, pc, most := 6 * Clock.HOUR) -> Array:
	var seen := [pc.pos]
	var aground := false
	var t0: int = w.time
	while w.time - t0 < most and pc.action != null:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		if pc.pos != seen[-1]:
			seen.append(pc.pos)
			if not Rafts.water(w, pc.pos):
				aground = true
	return [seen, aground]


# --- building ------------------------------------------------------------------------------

func each_boat_is_built() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(20, 14))
	if o.x < 0:
		return "(no dry block)"
	o += Vector2i(2, 10)
	_waterway(w, o)
	for type in ["coracle", "longship"]:
		var d: Dictionary = defs.get_def("structures", type)
		if not d.has("raft") or not d.has("build") or bool(d.build.get("plan", false)) != (type == "longship"):
			return "%s: a boat, built (0.98: the longship by its plan, the coracle with none)" % type
		var at := o + Vector2i(-1, 0) if type == "coracle" else o + Vector2i(3, 1)
		if Building.placement_problem(w, defs, type, o + Vector2i(3, 6)).find("water") < 0:
			return "%s: only at the water's edge: '%s'" % [type, Building.placement_problem(w, defs, type, o + Vector2i(3, 6))]
		pc.pos = at + Vector2i(0, 1)
		pc.skills["construction"] = 2.0
		var why := Commands.apply(w, defs, {"type": "place_plan", "structure": type, "x": at.x, "y": at.y})
		if type == "longship":
			if why == "" or why.find("plan") < 0:   # 0.98: its plan first
				return "a longship wants its plan known: '%s'" % why
			var ps: Array = pc.ai.get("plans", []).duplicate()
			ps.append("longship")
			pc.ai["plans"] = ps
			why = Commands.apply(w, defs, {"type": "place_plan", "structure": type, "x": at.x, "y": at.y})
			if why == "" or why.find("construction") < 0:
				return "a longship wants some construction: '%s'" % why
			pc.skills["construction"] = float(d.build.min_level)
			why = Commands.apply(w, defs, {"type": "place_plan", "structure": type, "x": at.x, "y": at.y})
		if why != "":
			return "%s: plan: %s" % [type, why]
		for i in d.build.inputs:
			_give(w, pc.inventory, String(i.item), int(i.qty))
		why = Commands.apply(w, defs, {"type": "build"})
		if why != "":
			return "%s: build: %s" % [type, why]
		var t0: int = w.time
		while w.structure_at(at) == null and w.time - t0 < 3 * Clock.DAY:
			Sim.run(w, defs, 10 * Clock.MINUTE)
			_feed(pc)
			if pc.action == null:
				Commands.apply(w, defs, {"type": "build"})
		var s = w.structure_at(at)
		if s == null or String(s.type) != type:
			return "%s built where it was laid: %s" % [type, s]
		for i in d.build.inputs:
			if Inventory.count(pc.inventory, String(i.item)) != 0:
				return "%s: its %s went into it" % [type, i.item]
	return _problems(w)


# --- the crew ------------------------------------------------------------------------------

func a_crew_aboard_and_no_more() -> String:
	var got := _afloat(true)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var home := Places.home_id(w, pc)
	var mates := []
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and Places.home_id(w, e) == home and home != "":
			mates.append(e)
	if mates.size() < 2:
		return "(two housemates: %d)" % mates.size()
	var stranger = Duel.person(w, defs, "Stranger", pc.pos + Vector2i(0, 1), [], "defensive", "melee")
	var outsider = Duel.person(w, defs, "Outsider", pc.pos + Vector2i(1, 1), [], "defensive", "melee")
	for e in mates + [stranger, outsider]:
		e.pos = pc.pos + Vector2i(0, 1) if w.map.walkable(pc.pos + Vector2i(0, 1)) else pc.pos + Vector2i(-1, 0)
		e.action = null
		e.tier = 1
		Social.shift(w, e.id, pc.id, 40.0 - Social.opinion(w, e.id, pc.id))
	# a stranger isn't of the household
	var why := Commands.apply(w, defs, {"type": "take_aboard", "of": stranger.id})
	if why.find("household") < 0:
		return "a stranger won't come aboard: '%s'" % why
	# one who thinks ill of you won't
	Social.shift(w, mates[0].id, pc.id, -20.0 - Social.opinion(w, mates[0].id, pc.id))
	why = Commands.apply(w, defs, {"type": "take_aboard", "of": mates[0].id})
	if why == "":
		return "one who thinks ill of you won't sail with you"
	Social.shift(w, mates[0].id, pc.id, 40.0 - Social.opinion(w, mates[0].id, pc.id))
	for i in 2:
		why = Commands.apply(w, defs, {"type": "take_aboard", "of": mates[i].id})
		if why != "" or not Rafts.aboard(mates[i]) or mates[i].pos != pc.pos:
			return "housemate %d aboard: %s at %s" % [i, why, mates[i].pos]
	var p := _problems(w)
	if p != "":
		return "aboard: " + p
	# the longship carries three
	if mates.size() > 2:
		mates[2].pos = pc.pos + Vector2i(0, 1)
		why = Commands.apply(w, defs, {"type": "take_aboard", "of": mates[2].id})
		if why.find("room") < 0:
			return "no room for a fourth: '%s'" % why
	# the crew are carried with the helm, and can't steer
	if Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0, "who": mates[0].id}) == "":
		return "one of the crew took the helm"
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	for i in 40:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		if pc.pos == got.o:
			break
	pc.action = null
	if pc.pos != got.o or mates[0].pos != pc.pos or mates[1].pos != pc.pos:
		return "the crew went with the helm: %s %s %s" % [pc.pos, mates[0].pos, mates[1].pos]
	Sim.run(w, defs, 10 * Clock.MINUTE)   # the crew's own minutes: they ride, they don't wander off
	if mates[0].pos != pc.pos or not Rafts.aboard(mates[0]):
		return "the crew ride: %s" % mates[0].pos
	p = _problems(w)
	if p != "":
		return "on the water: " + p
	# let one off, then everyone off with the helm
	why = Commands.apply(w, defs, {"type": "put_ashore", "of": mates[1].id})
	if why != "" or Rafts.aboard(mates[1]) or Rafts.water(w, mates[1].pos):
		return "let off onto the bank: %s at %s" % [why, mates[1].pos]
	why = Commands.apply(w, defs, {"type": "leave_raft"})
	if why != "" or Rafts.aboard(pc) or Rafts.aboard(mates[0]) or Rafts.water(w, mates[0].pos):
		return "off with the helm: %s %s" % [why, mates[0].pos]
	var left = w.structure_at(got.o)
	if left == null or left.has("crew"):
		return "the longship moored where it floats, nobody's crew: %s" % [left]
	# a coracle and a raft carry one
	for type in ["coracle", "raft"]:
		var bank: Vector2i = got.o + Vector2i(-1, 0)
		pc.pos = bank + Vector2i(-1, 0)
		var s := w.add_structure(defs, type, bank)
		pc.pos = bank
		why = Commands.apply(w, defs, {"type": "board", "raft": int(s.id)})
		if why != "":
			return "%s: board: %s" % [type, why]
		mates[0].pos = bank + Vector2i(0, 1)
		why = Commands.apply(w, defs, {"type": "take_aboard", "of": mates[0].id})
		if why.find("carries one") < 0:
			return "a %s carries one: '%s'" % [type, why]
		Commands.apply(w, defs, {"type": "leave_raft"})
		var b = w.structure_at(bank)
		if b != null:
			w.structures.erase(b)
			w.index_structures(defs)
	return _problems(w)


func a_hold_aboard() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	_give(w, pc.inventory, "dried_berries", 6)
	var why := Commands.apply(w, defs, {"type": "store", "item": "dried_berries", "qty": 4})
	var hold = Rafts.hold(w, pc)
	if why != "" or hold == null or Inventory.count(hold.storage, "dried_berries") != 4:
		return "stored in the hold: %s" % why
	var p := _problems(w)
	if p != "":
		return "the hold is counted: " + p
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	_sail(w, pc, Clock.HOUR)
	pc.action = null
	if Inventory.count(Rafts.hold(w, pc).storage, "dried_berries") != 4:
		return "the hold goes with the longship"
	why = Commands.apply(w, defs, {"type": "take", "item": "dried_berries", "qty": 1})
	if why != "" or Inventory.count(pc.inventory, "dried_berries") != 3:
		return "taken from the hold: %s" % why
	var w2 := _reload(w)
	if _form(w2) != _form(w) or Inventory.count(Rafts.hold(w2, w2.pc_entity()).storage, "dried_berries") != 3:
		return "the hold saved and loaded"
	p = _problems(w2)
	if p != "":
		return p
	# moored, it's a store anyone may use, but never a household's
	Commands.apply(w, defs, {"type": "leave_raft"})
	var s = null
	for st in w.structures:
		if String(st.type) == "longship":
			s = st
	if s == null or Inventory.count(s.storage, "dried_berries") != 3 or Places.is_store(defs, s):
		return "left moored with its hold, no household's store"
	# a coracle has none
	var bank: Vector2i = got.o + Vector2i(-1, 0)
	var c = w.add_structure(defs, "coracle", bank + Vector2i(0, 1)) if _dry(w, bank + Vector2i(0, 1)) else null
	if c != null:
		pc.pos = bank + Vector2i(0, 1)
		Commands.apply(w, defs, {"type": "board", "raft": int(c.id)})
		why = Commands.apply(w, defs, {"type": "store", "item": "dried_berries", "qty": 1})
		if why.find("aboard") < 0:
			return "a coracle has no hold: '%s'" % why
	return _problems(w)


# --- a heading ----------------------------------------------------------------------------

func a_heading_follows_the_water() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	var why := Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why != "":
		return "set out: " + why
	var t0: int = w.time
	var r := _sail(w, pc)
	if bool(r[1]):
		return "ran aground: %s" % [r[0]]
	# east, round the bend north, east past the side branch, to the fork it can't choose
	if pc.pos != o + Vector2i(14, -3) or String(pc.ai.get("sail_end", "")) != "fork":
		return "stopped at the fork: at %s (want %s), %s; went %s" % [pc.pos, o + Vector2i(14, -3), pc.ai.get("sail_end", ""), r[0]]
	if not (r[0] as Array).has(o + Vector2i(8, -2)):
		return "round the bend"
	var tiles: int = (r[0] as Array).size() - 1
	var per := float(w.time - t0) / float(tiles)
	var want := float(defs.config.clock.tile_walk_seconds) * float(defs.get_def("structures", "longship").raft.move_cost)
	if per > want * 1.3:
		return "a longship's pace: %.0f s a tile, want about %.0f" % [per, want]
	if Rafts.end_words("fork").find("fork") < 0:
		return "says why"
	return _problems(w)


## 1.1 (coracle_heading; the designer: "I thought we made coracles sail on a heading like longships?
## Otherwise it's just a raft really"): a coracle follows the water on a heading as a longship does, at
## its own pace; a raft is poled with the pad and says so.
func a_coracle_holds_a_heading_and_a_raft_doesnt() -> String:
	var got := _afloat(false, "coracle")
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	var why := Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why != "":
		return "a coracle should take a heading: " + why
	var t0: int = w.time
	var r := _sail(w, pc)
	if bool(r[1]):
		return "the coracle ran aground: %s" % [r[0]]
	if pc.pos != o + Vector2i(14, -3) or String(pc.ai.get("sail_end", "")) != "fork":
		return "the coracle should follow the water to the fork: at %s (want %s), %s" % [pc.pos, o + Vector2i(14, -3), pc.ai.get("sail_end", "")]
	var per := float(w.time - t0) / float((r[0] as Array).size() - 1)
	var want := float(defs.config.clock.tile_walk_seconds) * float(defs.get_def("structures", "coracle").raft.move_cost)
	if per > want * 1.3:
		return "a coracle's pace: %.0f s a tile, want about %.0f" % [per, want]
	var bad := _problems(w)
	if bad != "":
		return bad
	var got2 := _afloat(false, "raft")
	if got2.why != "":
		return got2.why
	why = Commands.apply(got2.w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why == "" or not "pad" in why:
		return "a raft should be poled, not set on a heading: '%s'" % why
	return ""


func the_branch_nearest_the_heading() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	Commands.apply(w, defs, {"type": "set_heading", "dx": 0, "dy": -1})
	var r := _sail(w, pc)
	if bool(r[1]):
		return "ran aground: %s" % [r[0]]
	# north: along the channel (the way on), up the bend, then up the side branch to its dead end
	if pc.pos != o + Vector2i(11, -7) or String(pc.ai.get("sail_end", "")) != "end":
		return "up the north branch to its end: at %s (want %s), %s; went %s" % [pc.pos, o + Vector2i(11, -7), pc.ai.get("sail_end", ""), r[0]]
	return _problems(w)


func a_fork_it_cant_choose() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": -1})
	var r := _sail(w, pc)
	if bool(r[1]):
		return "ran aground"
	# north-east: at the side branch, north and east are as near as each other, land between
	if pc.pos != o + Vector2i(11, -3) or String(pc.ai.get("sail_end", "")) != "fork":
		return "waits at the side branch: at %s (want %s), %s" % [pc.pos, o + Vector2i(11, -3), pc.ai.get("sail_end", "")]
	# a heading straight back the way it came, from a dead end: nothing to take
	var why := Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 1})
	if why != "" and pc.action != null:
		return "a refused heading leaves nothing under way"
	return _problems(w)


func under_a_bridge() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	var under := o + Vector2i(4, 0)
	w.add_structure(defs, "timber_bridge", under)
	if not w.bridge_at(under):
		return "(the bridge stands)"
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	var r := _sail(w, pc)
	if not (r[0] as Array).has(under) or pc.pos != o + Vector2i(14, -3):
		return "on under the bridge: %s" % [r[0]]
	return _problems(w)


func over_a_ford() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var o: Vector2i = got.o
	var ford := o + Vector2i(6, 0)
	_carve(w, [ford], "ford")
	if not w.map.has_tag(ford, "ford") or not w.map.walkable(ford):
		return "(the ford's stones)"
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	var r := _sail(w, pc)
	if not (r[0] as Array).has(ford) or pc.pos != o + Vector2i(14, -3):
		return "on over the ford: %s" % [r[0]]
	return _problems(w)


func stopped_at_the_maps_edge() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var edge_x: int = w.map.width - 1
	var row := -1
	for y in range(20, w.map.height - 20):
		var ok := true
		for x in range(edge_x - 10, edge_x + 1):
			for dy in [-1, 0, 1]:
				if not _dry(w, Vector2i(x, y + dy)):
					ok = false
		if ok:
			row = y
			break
	if row < 0:
		return "(dry ground at the east edge)"
	_carve(w, _run_line(Vector2i(edge_x - 6, row), Vector2i(1, 0), 7))
	var bank := Vector2i(edge_x - 7, row)
	w.add_structure(defs, "longship", bank)
	pc.pos = bank
	Commands.apply(w, defs, {"type": "board"})
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	_sail(w, pc)
	if pc.pos != Vector2i(edge_x, row) or String(pc.ai.get("sail_end", "")) != "edge":
		return "stopped at the edge: %s %s" % [pc.pos, pc.ai.get("sail_end", "")]
	var why := Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	if why == "":
		return "the pad won't take it off the map either"
	if Rafts.end_words("edge").find("edge") < 0:
		return "says why"
	return _problems(w)


func the_pad_takes_the_helm_back() -> String:
	var got := _afloat(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	Sim.run(w, defs, 4 * Clock.MINUTE)
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	if pc.action == null or pc.action.has("sail"):
		return "the pad's step replaces the heading"
	# a raft and a coracle don't hold a heading
	Commands.apply(w, defs, {"type": "stop"})
	var why := Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	if why != "":
		return "a longship does: " + why
	pc.action = null
	return _problems(w)


func saved_and_loaded_mid_voyage() -> String:
	var got := _afloat(true)
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var home := Places.home_id(w, pc)
	var mate = null
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and Places.home_id(w, e) == home:
			mate = e
			break
	if mate == null:
		return "(a housemate)"
	mate.pos = pc.pos + Vector2i(0, 1)
	mate.action = null
	Social.shift(w, mate.id, pc.id, 40.0 - Social.opinion(w, mate.id, pc.id))
	var why := Commands.apply(w, defs, {"type": "take_aboard", "of": mate.id})
	if why != "":
		return "aboard: " + why
	_give(w, pc.inventory, "dried_berries", 3)
	Commands.apply(w, defs, {"type": "store", "item": "dried_berries", "qty": 3})
	Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0})
	Sim.run(w, defs, 4 * Clock.MINUTE + 2 * Sim.TICK)   # mid-voyage (the whole of it is ten minutes or so), mid-step
	if pc.action == null or not pc.action.has("sail") or int(pc.action.progress) <= 0 or not Rafts.water(w, pc.pos):
		return "(mid-step on the water: %s %s)" % [pc.pos, pc.action]
	var w2 := _reload(w)
	_waterway(w2, got.o)   # the test's channels are dug into this world's map only, not the data a load reads
	var p2 = w2.pc_entity()
	if _form(w2) != _form(w):
		var a := _form(w).replace("},{", "},\n{").replace(",\"", ",\n\"").split("\n")
		var b := _form(w2).replace("},{", "},\n{").replace(",\"", ",\n\"").split("\n")
		var at := 0
		while at < mini(a.size(), b.size()) and a[at] == b[at]:
			at += 1
		return "the same world back (first difference: %s | %s)" % [a[at] if at < a.size() else "", b[at] if at < b.size() else ""]
	if not Rafts.at_helm(p2) or not Rafts.aboard(w2.entities[mate.id]) or not p2.action.has("sail"):
		return "aboard, with the crew, on the heading"
	var p := _problems(w2)
	if p != "":
		return p
	for ww: World in [w, w2]:
		var e = ww.pc_entity()
		var t0: int = ww.time
		while ww.time - t0 < 6 * Clock.HOUR and e.action != null:
			Sim.run(ww, defs, Sim.TICK)
			_feed(e)
			_feed(ww.entities[mate.id])
	if _form(w2) != _form(w) or w2.pc_entity().pos != got.o + Vector2i(14, -3):
		return "the voyage goes on the same: %s %s / %s %s" % [w.pc_entity().pos, w.pc_entity().ai.get("sail_end", ""), w2.pc_entity().pos, w2.pc_entity().ai.get("sail_end", "")]
	Tiers.update(w2, defs)
	return _problems(w2)


# --- raiders by longship ----------------------------------------------------------------------

## A band of `n` camped at `camp` (its camp moved there), the leader strongest.
func _band(w: World, camp: Vector2i, n := 4):
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "Raider%d" % i, camp, ["club"], "aggressive", "melee", {"strength": 14 if i == 0 else 10})
		e.ai["wandering"] = {"since": w.time, "from": "brackenford"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	g.pos = camp
	for e in party:
		e.pos = camp
		e.tier = 2
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
	return g


func a_band_builds_a_longship() -> String:
	var w := _world(7, true)
	# a camp by the water: the river's bank nearest the homestead, a little off
	var camp := _camp_by_water(w, w.pc_entity().pos, 60)
	if camp.x < 0:
		return "(a bank)"
	var g = _band(w, camp)
	if g == null:
		return "(a band)"
	if Sea.ship_of(w, defs, g) != null:
		return "no longship to begin with"
	var built := false
	for d in 30:
		w.time = (w.time / Clock.DAY + 1) * Clock.DAY
		Sea.day(w, defs)
		if Sea.ship_of(w, defs, g) != null:
			built = true
			break
	if not built:
		return "built one within a month"
	var s = Sea.ship_of(w, defs, g)
	if String(s.type) != "longship" or not Sea._by_water(w, Vector2i(int(s.pos[0]), int(s.pos[1]))):
		return "a longship at the water's edge: %s" % [s]
	var n := 0
	for st in w.structures:
		if String(st.type) == "longship":
			n += 1
	for d in 20:
		w.time = (w.time / Clock.DAY + 1) * Clock.DAY
		Sea.day(w, defs)
	var n2 := 0
	for st in w.structures:
		if String(st.type) == "longship":
			n2 += 1
	if n2 != n:
		return "one at a time: %d then %d" % [n, n2]
	# a band of two builds none
	var w3 := _world(7, true)
	var g3 = _band(w3, camp, 2)
	for d in 30:
		w3.time = (w3.time / Clock.DAY + 1) * Clock.DAY
		Sea.day(w3, defs)
	if g3 != null and g3.ai.has("ship"):
		return "a band of two builds none"
	return _problems(w)


## A dry tile about `d` tiles from `near` (on the square ring at d, then d ± 1, ± 2 ...) with open
## water near enough for a band to build a longship by.
func _camp_by_water(w: World, near: Vector2i, d: int) -> Vector2i:
	for k in 21:
		for r in ([d] if k == 0 else [d - k, d + k]):
			if r < 1:
				continue
			for i in 8 * r:
				var side: int = i / (2 * r)
				var t: int = i % (2 * r) - r
				var off: Vector2i = [Vector2i(t, -r), Vector2i(r, t), Vector2i(-t, r), Vector2i(-r, -t)][side]
				var p := near + off
				if _dry(w, p) and Sea.build_spot(w, defs, p).x >= 0:
					return p
	return Vector2i(-1, -1)


## A band with a longship by the river, and a target it would go to by water (shorter, or a night it
## fancies it): {w, g, store, home, plan, camp} or {why}.
func _sea_raid(pc_near_camp: bool) -> Dictionary:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var store = null
	if store == null:
		for s in w.structures:
			if Places.is_store(defs, s) and Places.area(w, home).has_point(Vector2i(s.pos[0], s.pos[1])):
				store = s
				break
	if store == null:
		return {"why": "(the homestead's store)"}
	for d in [30, 34, 26, 38, 22]:
		var camp := _camp_by_water(w, Vector2i(store.pos[0], store.pos[1]), d)
		if camp.x < 0:
			continue
		var w2 := _world(7, true)
		var g = _band(w2, camp)
		if g == null:
			continue
		var at := Sea.build_spot(w2, defs, camp)
		var s := w2.add_structure(defs, "longship", at)
		g.ai["ship"] = int(s.id)
		var spot := Places.beside(w2, defs, store, camp)   # as Raids.start works it out, from where the raiders stand
		# by water when it's the shorter way, or on a night the band fancies it (one in FLAVOUR_ONE_IN, a
		# hash of the band and the day) when it's not much longer: the first of the next dozen days it goes
		var plan := {}
		var t0: int = w2.time
		for k in 12:
			w2.time = t0 + k * Clock.DAY
			plan = Sea.decide(w2, defs, g, {"store": int(store.id), "spot": [spot.x, spot.y], "place": home})
			if not plan.is_empty():
				break
		if plan.is_empty():
			w2.time = t0
			continue
		var pc2 = w2.pc_entity()
		if pc_near_camp:
			pc2.pos = Places.free_beside(w2, Rect2i(camp, Vector2i.ONE), camp)
		else:   # far off: the band, the landing and the homestead all out of the bubble
			var away := Vector2i(-1, -1)
			for y in range(8, w2.map.height - 8, 4):
				for x in range(8, w2.map.width - 8, 4):
					var q := Vector2i(x, y)
					if away.x < 0 and _dry(w2, q) and maxi(absi(x - camp.x), absi(y - camp.y)) > 90 \
							and maxi(absi(x - int(store.pos[0])), absi(y - int(store.pos[1]))) > 90:
						away = q
			if away.x < 0:
				continue
			pc2.pos = away
		Tiers.update(w2, defs)
		return {"w": w2, "g": g, "store": store, "home": home, "plan": plan, "camp": camp, "why": ""}
	return {"why": "(a camp the water serves better than the road)"}


func a_band_raids_by_longship_and_lands() -> String:
	var got := _sea_raid(true)
	if got.why != "":
		return got.why
	var w: World = got.w
	var g = got.g
	var people: Array = Groups.members(w, g)
	for e in people:
		if e.tier != 1:
			return "(the band in the bubble: %s tier %d)" % [e.name, e.tier]
	var store = null
	for s in w.structures:
		if int(s.id) == int(got.store.id):
			store = s
	for e in people:
		Raids.start(w, defs, e, {"place": got.home, "store": store}, true)
	var lead = Groups.leader(w, g)
	var seats := 0
	for e in people:
		if e.ai.raid.has("sea"):
			seats += 1
	if seats != 3 or not lead.ai.raid.has("sea") or int(lead.ai.raid.sea.helm) != lead.id:
		return "the leader at the helm, two more aboard, the rest on foot: %d seats (ship %s, decide %s, g.ai %s, raid %s)" % [seats,
				Sea.ship_of(w, defs, g), Sea.decide(w, defs, g, lead.ai.raid), g.ai.keys(), lead.ai.raid]
	var land := Vector2i(int(got.plan.land[0]), int(got.plan.land[1]))
	var pc = w.pc_entity()
	var aboard_seen := false
	var landed := false
	var t0: int = w.time
	while w.time - t0 < 10 * Clock.HOUR:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
		# the player keeps near the helm, so the voyage stays in the bubble
		if lead.alive and lead.pos != null and maxi(absi(pc.pos.x - lead.pos.x), absi(pc.pos.y - lead.pos.y)) > 20:
			var near: Vector2i = Rafts.nearest_ground(w, lead.pos)
			if near.x >= 0:
				pc.pos = near
		if Rafts.at_helm(lead) and Rafts.crew_ids(lead.ai.raft).size() == 2:
			aboard_seen = true
		if aboard_seen and lead.ai.has("raid") and not lead.ai.raid.has("sea") and not Rafts.aboard(lead):
			landed = true
			break
	if not aboard_seen:
		return "the helm and two crew aboard: helm %s, at %s" % [Rafts.at_helm(lead), lead.pos]
	if not landed:
		return "landed within the night: at %s, want %s; %s" % [lead.pos, land, lead.ai.get("raid", {})]
	var s = w.structure_at(land)
	if s == null or String(s.type) != "longship":
		return "the longship beached at the landing %s: %s" % [land, s]
	if lead.pos.distance_to(land) > 1.5:
		return "the helm ashore at the landing: %s" % lead.pos
	for e in people:
		if Rafts.aboard(e):
			return "%s still aboard" % e.name
	# and on foot to the store from there
	for i in 120:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
	if lead.alive and lead.ai.has("raid") and lead.pos.distance_to(land) < 1.0 and String(lead.ai.raid.stage) == "going":
		return "on foot from the landing"
	return _problems(w)


func a_band_raids_by_water_away() -> String:
	var got := _sea_raid(false)
	if got.why != "":
		return got.why
	var w: World = got.w
	var g = got.g
	var people: Array = Groups.members(w, g)
	for e in people:
		if e.tier == 1:
			return "(the band away from the player: %s)" % e.name
	var store = null
	for s in w.structures:
		if int(s.id) == int(got.store.id):
			store = s
	for e in people:
		Raids.start(w, defs, e, {"place": got.home, "store": store}, true)
	var land := Vector2i(int(got.plan.land[0]), int(got.plan.land[1]))
	var lead = Groups.leader(w, g)
	# 0.82b: run up out of sight with no step taken, it lies as its route came in (its last step's heading)
	var head := Vector2i.ZERO
	for st in w.structures:
		if int(st.id) == int(g.ai.get("ship", -1)):
			var from := Vector2i(int(st.pos[0]), int(st.pos[1]))
			var path: Array = Rafts.route_from(w, defs, from, land)
			if not path.is_empty():
				var before: Vector2i = from if path.size() < 2 else path[path.size() - 2]
				head = Vector2i(signi(path[-1].x - before.x), signi(path[-1].y - before.y))
	var landed := false
	var t0: int = w.time
	while w.time - t0 < 10 * Clock.HOUR:
		for e in people:
			if e.ai.has("raid") and e.tier != 1:
				Raids.hour_away(w, defs, e)
		w.time += Clock.HOUR
		var s = w.structure_at(land)
		if s != null and String(s.type) == "longship":
			landed = true
			break
	if not landed:
		return "the longship at the landing within the night"
	var beached = w.structure_at(land)
	if head == Vector2i.ZERO or beached.get("face") != [head.x, head.y] or typeof(beached.face[0]) != TYPE_INT:
		return "beached lying as it came in (%s): %s" % [head, beached.get("face")]
	return ""


# --- 0.83.1: the band comes aboard with the player ------------------------------------------------

## A world with the test waterway, a longship beached at its bank and the player beside it, ashore;
## the player leading a band (set, gathering) of `n` made for it, each `at` tiles of `ats` from the
## player. {w, pc, o, bank, band [members], why}.
func _ashore_with_band(ats: Array) -> Dictionary:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(20, 14))
	if o.x < 0:
		return {"why": "(no dry block)"}
	o += Vector2i(2, 10)
	_waterway(w, o)
	var bank := o + Vector2i(-1, 0)
	w.add_structure(defs, "longship", bank)
	pc.pos = bank + Vector2i(-1, 0)
	var set := ""
	for k in Trip.KINDS:
		var ts: Array = Trip.targets(w, defs, pc, k)
		if not ts.is_empty():
			set = Commands.apply(w, defs, {"type": "trip_set", "k": k, "to": String(ts[0].to)})
			if set == "":
				break
	var g = Trip.band_of(w, pc)
	if g == null:
		return {"why": "(a band of the player's: %s)" % set}
	var band := []
	var i := 0
	for d: Vector2i in ats:
		var e = Duel.person(w, defs, "Mate%d" % i, pc.pos + d, [], "defensive", "melee")
		e.tier = 1
		e.action = null
		_feed(e)
		Groups._bind(w, defs, e, g, false)
		band.append(e)
		i += 1
	for e in band:
		if not _dry(w, e.pos) and w.structure_at(e.pos) == null:
			return {"why": "(%s's tile %s is dry ground)" % [e.name, e.pos]}
	return {"w": w, "pc": pc, "o": o, "bank": bank, "band": band, "why": ""}


## 1.7 (riders_get_off): with the band done with, they get off by themselves at the bank and not before; asked aboard, they
## ride a while; hungry, they eat from the hold as they go, and with nothing for it, get off.
func riders_get_off_by_themselves() -> String:
	var got := _ashore_with_band([Vector2i(-1, 0), Vector2i(-3, 1)])
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var band: Array = got.band
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	var bank: Vector2i = pc.pos
	var lake := []
	for dy in range(-1, 2):
		for dx in range(4, 7):
			lake.append(got.o + Vector2i(dx, dy))
	_carve(w, lake)
	pc.pos = got.o + Vector2i(5, 0)   # out on the water, a tile of it all round
	Rafts.moved(w, defs, pc, bank)
	if Rafts.leave_spot(w, defs, pc).x >= 0:
		return "(open water with no bank beside it)"
	# hungry, with food in the hold: they eat, and ride on
	band[0].needs["food"] = 20.0
	band[0].inventory = []
	_give(w, pc.ai.raft.storage, "pottage", 2)
	var loaves: int = Inventory.count(pc.ai.raft.storage, "pottage")
	Sim.run(w, defs, 3 * Clock.MINUTE)
	if float(band[0].needs.food) < 30.0 or Inventory.count(pc.ai.raft.storage, "pottage") >= loaves:
		return "a hungry rider eats from the hold (food %.0f, %d of %d portions)" % [float(band[0].needs.food), Inventory.count(pc.ai.raft.storage, "pottage"), loaves]
	# the band over: they want off, and can't here
	var Sally = load("res://sim/systems/sally.gd")
	if pc.ai.has("sally"):
		Sally.end(w, defs, pc, "recalled")
	for e in band:
		e.ai.erase("follow")
	var Groups = load("res://sim/systems/groups.gd")
	var g = Groups.group_of(w, pc)
	if g != null:
		for e in band:
			Groups._unbind(w, e, g)
	Sim.run(w, defs, 5 * Clock.MINUTE)
	for e in band:
		if not Rafts.aboard(e):
			return "nobody gets off in the middle of the water"
	var was: Vector2i = pc.pos
	pc.pos = bank
	Rafts.moved(w, defs, pc, was)
	Sim.run(w, defs, 2 * Clock.MINUTE)
	for e in band:
		if Rafts.aboard(e):
			return "%s should get off at the bank by themselves" % e.name
		if w.map.has_tag(e.pos, "water"):
			return "%s got off into the water" % e.name
	if not w.events.any(func(x): return String(x.kind) == "left_raft" and int(x.data.get("own", 0)) == 1 and int(x.data.get("from", -1)) == pc.id):
		return "and the player is told"
	if not Rafts.at_helm(pc):
		return "the player stays at the helm"
	return _problems(w)


func the_band_comes_aboard_and_steps_off() -> String:
	var got := _ashore_with_band([Vector2i(-1, 0), Vector2i(-3, 1)])
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var band: Array = got.band
	var why := Commands.apply(w, defs, {"type": "board"})
	if why != "" or not Rafts.at_helm(pc):
		return "board: %s" % why
	for e in band:
		if not Rafts.aboard(e) or e.pos != pc.pos or Rafts.helm_of(w, e) != pc:
			return "%s of the band came aboard with the player: %s at %s" % [e.name, Rafts.aboard(e), e.pos]
	var p := _problems(w)
	if p != "":
		return "aboard: " + p
	# out on the water they ride, and don't walk off
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	for i in 40:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		if pc.pos == got.o:
			break
	pc.action = null
	if pc.pos != got.o:
		return "(the helm reached the water: %s)" % pc.pos
	Sim.run(w, defs, 15 * Clock.MINUTE)
	for e in band:
		if not Rafts.aboard(e) or e.pos != pc.pos:
			return "%s rides with the helm: %s at %s" % [e.name, Rafts.aboard(e), e.pos]
	p = _problems(w)
	if p != "":
		return "on the water: " + p
	# off the boat, off with the player, each on dry ground of their own
	why = Commands.apply(w, defs, {"type": "leave_raft"})
	if why != "" or Rafts.aboard(pc):
		return "leave: %s" % why
	var tiles := [pc.pos]
	for e in band:
		if Rafts.aboard(e) or Rafts.water(w, e.pos):
			return "%s stepped off with the player: %s at %s" % [e.name, Rafts.aboard(e), e.pos]
		if e.pos in tiles:
			return "%s stepped off onto a tile of their own: %s (%s)" % [e.name, e.pos, tiles]
		if maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) > 2:
			return "%s stepped off beside the player: %s, the player %s" % [e.name, e.pos, pc.pos]
		tiles.append(e.pos)
	Sim.run(w, defs, 10 * Clock.MINUTE)
	for e in band:
		if Rafts.aboard(e):
			return "%s stays ashore" % e.name
	return _problems(w)


func a_band_bigger_than_the_boat() -> String:
	var got := _ashore_with_band([Vector2i(-3, 0), Vector2i(-1, 1), Vector2i(-2, 0)])
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var band: Array = got.band
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	var cap := Rafts.capacity(defs, Rafts.boat_of(w, pc))
	if Rafts.crew_ids(Rafts.boat_of(w, pc)).size() != cap - 1:
		return "the longship filled to its %d: %s aboard" % [cap, Rafts.crew_ids(Rafts.boat_of(w, pc))]
	# nearest first: Mate1 (1 off) and Mate2 (2 off); Mate0 (3 off) stays ashore, still of the band
	if not Rafts.aboard(band[1]) or not Rafts.aboard(band[2]) or Rafts.aboard(band[0]):
		return "the nearest two aboard: %s" % [band.map(func(e): return Rafts.aboard(e))]
	if Trip.band_of(w, band[0]) == null:
		return "the one left ashore is still of the band"
	return _problems(w)


func only_the_band_and_only_awake() -> String:
	var got := _ashore_with_band([Vector2i(-1, 0), Vector2i(-2, 1), Vector2i(-12, 0)])
	if got.why != "":
		return got.why
	var w: World = got.w
	var pc = got.pc
	var band: Array = got.band
	band[0].action = {"type": "sleep", "since": w.time, "forced": false}
	var stranger = Duel.person(w, defs, "Stranger", pc.pos + Vector2i(0, 1) if _dry(w, pc.pos + Vector2i(0, 1)) else pc.pos + Vector2i(-1, -1), [], "defensive", "melee")
	stranger.tier = 1
	stranger.action = null
	Social.shift(w, stranger.id, pc.id, 60.0 - Social.opinion(w, stranger.id, pc.id))
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return "board"
	if Rafts.aboard(stranger):
		return "a stranger, not of the band, stays ashore"
	if Rafts.aboard(band[0]):
		return "a sleeping member stays ashore"
	if Rafts.aboard(band[2]):
		return "a member 12 tiles off stays ashore"
	if not Rafts.aboard(band[1]):
		return "the member awake and near comes aboard"
	Commands.apply(w, defs, {"type": "leave_raft"})
	if Rafts.aboard(band[1]):
		return "off again"
	return _problems(w)


# --- the designer's world -----------------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "can't read " + playtest
	var w: World = r.world
	w._defs = defs
	var pc = w.pc_entity()
	# a longship at the bank nearest the player, and a voyage each way of the compass
	var bank := Vector2i(-1, -1)
	for rr in range(1, 80):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if bank.x >= 0 or maxi(absi(dx), absi(dy)) != rr:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if Rafts.beachable(w, defs, p) and Sea._by_water(w, p):
					bank = p
	if bank.x < 0:
		return "(a bank)"
	var s := w.add_structure(defs, "longship", bank)
	var longest := 0
	for d in Rafts.DIRS8:
		pc.action = null
		if Rafts.aboard(pc) and Commands.apply(w, defs, {"type": "leave_raft"}) != "":
			Rafts.land(w, defs, pc)
		var b = null
		for st in w.structures:
			if int(st.id) == int(s.id):
				b = st
		if b == null:
			return "(the longship lost)"
		b.pos = [bank.x, bank.y]
		w.index_structures(defs)
		pc.pos = bank
		var why := Commands.apply(w, defs, {"type": "board", "raft": int(s.id)})
		if why != "":
			return "board: " + why
		why = Commands.apply(w, defs, {"type": "set_heading", "dx": d.x, "dy": d.y})
		var res := _sail(w, pc, 3 * Clock.DAY)
		var tiles: int = (res[0] as Array).size() - 1
		longest = maxi(longest, tiles)
		print("  heading %s from %s: %d tiles to %s, %s%s" % [Rafts.heading_words(d.x, d.y), bank, tiles, pc.pos,
				pc.ai.get("sail_end", why), " AGROUND" if bool(res[1]) else ""])
		pc.ai.erase("sail_end")
		if bool(res[1]):
			return "ran aground heading %s" % Rafts.heading_words(d.x, d.y)
	if longest < 10:
		return "no heading goes anywhere much (longest %d)" % longest
	return ""
