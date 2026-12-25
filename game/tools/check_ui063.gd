extends SceneTree
## 0.63: the simulation's half of the UI fixes from a playtest of 0.62 (findings063.md,
## branch ui063). The screen's half is tools/ui_fix063_check.gd. tests/test_ui_fix063.py runs both:
##   godot --headless --path game --script res://tools/check_ui063.gd
##  - 36: a raft passes under a bridge (a river is a road), poled or routed; it is never left there:
##    stepping off under one is refused with why, and set ashore under one it is left on open water.
##  - 33: a d-pad walk asked to stay aboard (the pad still held from the water) stops where the raft
##    grounds, with a word; asked again without it, the rider steps off and walks on.
##  - 35: a raft's refusal names what is in the way.
##  - 32: someone beside two plans can work on either (only the first in the list could be), the
##    player by the command, a villager by the AI's own way of going about it.
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	var failed := 0
	for name in ["a_raft_passes_under_a_bridge", "never_left_under_a_bridge", "a_held_pad_stops_where_the_raft_grounds",
			"a_raft_says_what_is_in_the_way", "either_plan_beside_you"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := false) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _dry(w: World, p: Vector2i) -> bool:
	return w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and not w.bridge_at(p)


## One d-pad step by `e` run to its end; `extra` goes on the command.
func _pad(w: World, e, dir: Vector2i, extra := {}) -> String:
	var cmd := {"type": "walk_dir", "dx": dir.x, "dy": dir.y, "who": e.id}
	cmd.merge(extra)
	var why := Commands.apply(w, defs, cmd)
	if why != "":
		return why
	var at: Vector2i = e.pos
	for i in 40:
		Sim.run(w, defs, Sim.TICK)
		_feed(e)
		if e.pos != at:
			break
	if e.action != null and e.action.type == "walk":
		e.action = null
	return ""


## A north-south run of three tiles of deep water with a dry bank west of the first:
## {bank, water: [a, b, c]}, nearest `near`.
func _river_run(w: World, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(maxi(1, near.y - 120), mini(w.map.height - 4, near.y + 120)):
		for x in range(maxi(1, near.x - 120), mini(w.map.width - 2, near.x + 120)):
			var a := Vector2i(x, y)
			var s := Vector2i(0, 1)
			var ok := _dry(w, a + Vector2i(-1, 0))
			for k in 3:
				ok = ok and Rafts.floatable(w, a + s * k) and not w.map.walkable(a + s * k)
			if not ok:
				continue
			var d := (a - near).length_squared()
			if d < best_d:
				best = {"bank": a + Vector2i(-1, 0), "water": [a, a + s, a + 2 * s]}
				best_d = d
	return best


## A river crossing east to west: dry bank, two tiles of deep water, the far bank, dry beyond it,
## and dry beyond that: {west, water: [a, b], east, beyond, further}.
func _crossing(w: World, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(maxi(1, near.y - 120), mini(w.map.height - 1, near.y + 120)):
		for x in range(maxi(1, near.x - 120), mini(w.map.width - 6, near.x + 120)):
			var a := Vector2i(x, y)
			var e := Vector2i(1, 0)
			if not (_dry(w, a) and _dry(w, a - e) and Rafts.floatable(w, a + e) and Rafts.floatable(w, a + 2 * e) and not w.map.walkable(a + e) and not w.map.walkable(a + 2 * e)
					and _dry(w, a + 3 * e) and _dry(w, a + 4 * e) and _dry(w, a + 5 * e)):
				continue
			var d := (a - near).length_squared()
			if d < best_d:
				best = {"west": a, "water": [a + e, a + 2 * e], "east": a + 3 * e, "beyond": a + 4 * e, "further": a + 5 * e}
				best_d = d
	return best


## Aboard a raft moored at `at`, boarded from `from` beside it.
func _aboard(w: World, e, from: Vector2i, at: Vector2i) -> String:
	w.add_structure(defs, "raft", at)
	e.pos = from
	e.action = null
	var why := Commands.apply(w, defs, {"type": "board", "who": e.id})
	if why != "" or not Rafts.aboard(e) or e.pos != at:
		return "aboard at %s: %s (at %s)" % [at, why, e.pos]
	return ""


# --- 36: under a bridge --------------------------------------------------------------------

func a_raft_passes_under_a_bridge() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var run := _river_run(w, pc.pos)
	if run.is_empty():
		return "no run of deep water on the map"
	var under: Vector2i = run.water[1]
	w.add_structure(defs, "timber_bridge", under)
	if not w.bridge_at(under) or not w.map.walkable(under):
		return "the bridge stands over %s" % under
	var why := _aboard(w, pc, run.bank, run.water[0])
	if why != "":
		return why
	if Rafts.step_refusal(w, defs, pc, run.water[0], under) != "":
		return "the step under the bridge: '%s'" % Rafts.step_refusal(w, defs, pc, run.water[0], under)
	why = _pad(w, pc, Vector2i(0, 1))
	if why != "" or pc.pos != under or not Rafts.aboard(pc):
		return "poled under the bridge: '%s' at %s" % [why, pc.pos]
	var p := _problems(w)
	if p != "":
		return "under the bridge: " + p
	why = _pad(w, pc, Vector2i(0, 1))
	if why != "" or pc.pos != run.water[2]:
		return "and out the other side: '%s' at %s" % [why, pc.pos]
	# a route over the water goes under it too
	why = Rafts.walk_to(w, defs, pc, run.water[0])
	if why != "":
		return "a route back under the bridge: " + why
	var path: Array = pc.action.path
	var through := false
	for st in path:
		through = through or Vector2i(int(st[0]), int(st[1])) == under
	if not through:
		return "the route back goes under the bridge: %s" % [path]
	for i in 200:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		if pc.action == null:
			break
	if pc.pos != run.water[0]:
		return "routed back under it to %s: at %s" % [run.water[0], pc.pos]
	return _problems(w)


func never_left_under_a_bridge() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var run := _river_run(w, pc.pos)
	if run.is_empty():
		return "no run of deep water on the map"
	var under: Vector2i = run.water[1]
	var bridge := w.add_structure(defs, "timber_bridge", under)
	var why := _aboard(w, pc, run.bank, run.water[0])
	if why != "":
		return why
	_pad(w, pc, Vector2i(0, 1))
	if pc.pos != under:
		return "under the bridge: at %s" % pc.pos
	var no := Rafts.leave_refusal(w, defs, pc)
	if no == "" or not no.contains("bridge"):
		return "stepping off under the bridge is refused with why: '%s'" % no
	if Commands.apply(w, defs, {"type": "leave_raft"}) == "" or not Rafts.aboard(pc):
		return "and the command refuses it"
	# forced ashore there (a fight's step, leaving the bubble): the raft goes onto open water beside
	var raft_id: int = int(Rafts.raft_of(pc).id)
	Rafts.land(w, defs, pc)
	if Rafts.aboard(pc):
		return "set ashore"
	var left = null
	for s in w.structures:
		if int(s.id) == raft_id:
			left = s
	if left == null:
		return "the raft is left on the water"
	var at := Vector2i(int(left.pos[0]), int(left.pos[1]))
	if at == under or w.bridge_at(at) or not Rafts.water(w, at):
		return "left on open water, not under the bridge: %s" % at
	if w.structure_at(under) != bridge:
		return "the bridge still stands alone on its tile"
	return _problems(w)


# --- 33: the raft grounds ---------------------------------------------------------------------

func a_held_pad_stops_where_the_raft_grounds() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	if cross.is_empty():
		return "no river crossing on the map"
	var why := _aboard(w, pc, cross.west, cross.water[0])
	if why != "":
		return why
	why = _pad(w, pc, Vector2i(1, 0), {"stay_aboard": true})
	if why != "" or pc.pos != cross.water[1]:
		return "on over the water, held: '%s' at %s" % [why, pc.pos]
	why = _pad(w, pc, Vector2i(1, 0), {"stay_aboard": true})
	if why != "" or pc.pos != cross.east or not Rafts.aboard(pc):
		return "run up the bank, held: '%s' at %s" % [why, pc.pos]
	var t0 := w.time
	why = Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0, "stay_aboard": true})
	if why != Rafts.AGROUND or not Rafts.aboard(pc) or pc.pos != cross.east:
		return "held on over land, it stops where it grounds: '%s' at %s, aboard %s" % [why, pc.pos, Rafts.aboard(pc)]
	if pc.action == null or not bool(pc.action.get("blocked", false)) or String(pc.action.get("why", "")) != Rafts.AGROUND:
		return "the walk is blocked with the word: %s" % [pc.action]
	Sim.run(w, defs, Sim.TICK * 4)
	if pc.pos != cross.east or not Rafts.aboard(pc) or w.time - t0 > Sim.TICK * 4:
		return "and stays there: at %s" % pc.pos
	pc.action = null
	why = _pad(w, pc, Vector2i(1, 0))
	if why != "" or Rafts.aboard(pc) or pc.pos != cross.beyond:
		return "pressed again, steps off and walks on: '%s' at %s, aboard %s" % [why, pc.pos, Rafts.aboard(pc)]
	var left = w.structure_at(cross.east)
	if left == null or not Rafts.is_raft(defs, left):
		return "the raft lies beached where it grounded: %s" % [left]
	return _problems(w)


func a_raft_says_what_is_in_the_way() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	if cross.is_empty():
		return "no river crossing on the map"
	var why := _aboard(w, pc, cross.west, cross.water[0])
	if why != "":
		return why
	w.add_structure(defs, "raft", cross.water[1])   # another raft moored in the way
	var said := Rafts.step_refusal(w, defs, pc, cross.water[0], cross.water[1])
	if not said.begins_with("The raft is in the way"):
		return "a moored raft: '%s'" % said
	w.structures = w.structures.filter(func(s): return Vector2i(int(s.pos[0]), int(s.pos[1])) != cross.water[1])
	w.index_structures(defs)
	pc.pos = cross.water[1]
	Rafts.raft_of(pc).pos = [cross.water[1].x, cross.water[1].y]
	w.add_structure(defs, "nest", cross.east)
	said = Rafts.step_refusal(w, defs, pc, cross.water[1], cross.east)
	if not said.begins_with("The nest is in the way"):
		return "a building on the bank: '%s'" % said
	return ""


# --- 32: plans beside you ------------------------------------------------------------------

func either_plan_beside_you() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	# two plans laid side by side, the player between them
	var at := Vector2i(-1, -1)
	for r in range(2, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if at.x < 0 and Building.placement_problem(w, defs, "nest", p + Vector2i(-1, 0)) == "" and Building.placement_problem(w, defs, "nest", p + Vector2i(1, 0)) == "" \
						and _dry(w, p) and Building.plan_at(w, defs, p) == null:
					at = p
	if at.x < 0:
		return "no room for two plans"
	var why := Commands.apply(w, defs, {"type": "place_plan", "structure": "nest", "x": at.x - 1, "y": at.y})
	if why != "":
		return "lay the first plan: " + why
	why = Commands.apply(w, defs, {"type": "place_plan", "structure": "nest", "x": at.x + 1, "y": at.y})
	if why != "":
		return "lay the second plan: " + why
	pc.pos = at
	var near: Array = Building.plans_near(w, defs, pc)
	if near.size() != 2 or int(near[0].id) < int(near[1].id):
		return "both plans beside the player, the newest first: %s" % [near]
	var newer: int = int(near[0].id)
	var first: int = int(near[1].id)
	if Building.plan_near(w, defs, pc).id != first:
		return "(the list's first is the older)"
	Inventory.add(pc.inventory, "thatch", 10)
	w.ledger_change("thatch", 10)
	why = Commands.apply(w, defs, {"type": "build", "plan": newer})
	if why != "" or pc.action == null or int(pc.action.get("plan", -1)) != newer:
		return "the player works on the newer: '%s', %s" % [why, pc.action]
	pc.action = null
	why = Commands.apply(w, defs, {"type": "build"})
	if why != "" or pc.action == null or int(pc.action.get("plan", -1)) != newer:
		return "Build with no plan named takes the newest beside: '%s', %s" % [why, pc.action]
	pc.action = null
	# a villager beside both goes to work on the one they mean, not the list's first
	var o = null
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			o = e
			break
	if o == null:
		return "someone else"
	pc.pos = at + Vector2i(0, 1) if _dry(w, at + Vector2i(0, 1)) else at
	o.pos = at
	o.action = null
	Inventory.add(o.inventory, "thatch", 10)
	w.ledger_change("thatch", 10)
	AI._build(w, defs, o, newer)
	if o.action == null or String(o.action.type) != "build" or int(o.action.get("plan", -1)) != newer:
		return "a villager beside both works on the newer: %s" % [o.action]
	return _problems(w)
