extends SceneTree
## 0.93 (the designer's playtest notes and decisions of 2026-12-17), the sim's side:
##  - reeds are shallow water: standing on or beside them is a drinking spot (the player's Drink and
##    villagers' drink spots, one rule), and they stay walkable and gatherable;
##  - a path's tile part done keeps its work (the felling and grubbing too): stopped and started
##    again, a one-off or a tile laid as you walk carries on where it was;
##  - "Plan a path as I walk": every tile stepped onto is planned (no waiting, nothing spent), laying
##    and planning as you walk are one or the other, the household lays the plans (in the bubble and
##    away), plans save and load;
##  - the headship card: an NPC head stepping down whose successor would be the player asks first;
##    Take it, Let someone else, a lapse; an NPC successor just takes it; held while another waits;
##  - the empty villages' brown ground grassed once, on a land's first load by a 0.93 build;
##  - the designer's world (`--playtest <world.json>`, its maps/ beside it): which villages it changes.
## tests/test_ui093.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_ui093.gd [-- <name> ...] [--playtest <world>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const AI := preload("res://sim/systems/ai.gd")
const Social := preload("res://sim/systems/social.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Regrass := preload("res://sim/systems/regrass.gd")
const Work := preload("res://sim/systems/work.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--playtest" and i + 1 < args.size():
			playtest = args[i + 1]
			i += 2
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["reeds_are_a_drinking_spot", "a_one_off_carries_on", "a_walk_tile_carries_on", "planning_as_you_walk",
			"the_household_lays_the_plans", "plans_save_and_load", "the_headship_card", "letting_someone_else_take_it",
			"a_lapse_lets_someone_else", "an_npc_successor_just_takes_it", "held_while_another_waits",
			"empty_villages_grassed_once", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():   # (nobody calls on the player, offers or asks while a scenario runs)
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _no_axe(w: World, e) -> void:
	for st in e.inventory.duplicate():
		if "axe" in String(st.item):
			Inventory.take(e.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _run_until(w: World, cond: Callable, most: int) -> bool:
	var pc = w.pc_entity()
	var end := w.time + most
	while w.time < end:
		if cond.call():
			return true
		_feed(pc)
		Sim.run(w, defs, Sim.TICK * 12)
	return cond.call()


## A tile of `terrain` with a ring of it round, nothing built, nearest home, outside every place.
func _open(w: World, terrain: String, margin := 1) -> Vector2i:
	var near: Vector2i = Places.home_area(w, w.pc_entity()).get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(2, near.y - 150), mini(w.map.height - 3, near.y + 150)):
		for x in range(maxi(2, near.x - 150), mini(w.map.width - 3, near.x + 150)):
			var d: int = absi(x - near.x) + absi(y - near.y)
			if d >= best_d:
				continue
			var all := true
			for dy in range(-margin, margin + 1):
				for dx in range(-margin, margin + 1):
					var q := Vector2i(x + dx, y + dy)
					if w.map.terrain_at(q) != terrain or w.structure_at(q) != null or not w.map.place_at(q).is_empty():
						all = false
			if all:
				best = Vector2i(x, y)
				best_d = d
	return best


## A run of `n` grass tiles going east, open grass above and below, outside every place.
func _grass_run(w: World, n: int) -> Array:
	var near: Vector2i = Places.home_area(w, w.pc_entity()).get_center()
	for r in 80:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var a := near + Vector2i(dx, dy)
				var ok := true
				for k in n:
					for yy in [-1, 0, 1]:
						var p := a + Vector2i(k, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty() or Paths.at(w, p) != "":
							ok = false
				if ok:
					var out := []
					for k in n:
						out.append(a + Vector2i(k, 0))
					return out
	return []


## The player walks to `to` a d-pad step at a time (the screen's way); true there.
func _step_to(w: World, to: Vector2i, most_ticks := 20000) -> bool:
	var pc := w.pc_entity()
	for k in most_ticks:
		if pc.pos == to and (pc.action == null or not pc.action.has("lay")):
			pc.action = null
			return true
		var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
		if pc.action == null or (dir_walk and pc.action.path.is_empty() and not pc.action.has("lay")):
			var d: Vector2i = to - pc.pos
			var step := Vector2i(signi(d.x), 0) if d.x != 0 else Vector2i(0, signi(d.y))
			if Commands.apply(w, defs, {"type": "walk_dir", "dx": step.x, "dy": step.y}) != "":
				return false
		Sim.step(w, defs)
		if k % 120 == 0:
			_feed(pc)
	return false


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


# --- reeds -------------------------------------------------------------------------------------

## A walkable non-water tile beside reeds, with no stream, ford or well within two tiles: [it, the reeds].
func _by_reeds(w: World) -> Array:
	var m = w.map
	for y in range(2, m.height - 2):
		for x in range(2, m.width - 2):
			var r := Vector2i(x, y)
			if m.terrain_at(r) != "reeds":
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var g: Vector2i = r + d
				if not m.walkable(g) or m.has_tag(g, "water") or w.structure_at(g) != null:
					continue
				var clear := true
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						var q := g + Vector2i(dx, dy)
						if m.in_bounds(q) and (m.terrain_at(q) in ["stream", "ford"] or w.structure_at(q) != null):
							clear = false
				if clear:
					return [g, r]
	return []


func reeds_are_a_drinking_spot() -> String:
	var t: Dictionary = defs.get_def("terrain", "reeds")
	if not bool(t.get("walkable", false)) or not "reeds" in t.get("tags", []):
		return "reeds stay walkable and gatherable (the reeds tag): %s" % [t]
	var w := _world()
	var pc := w.pc_entity()
	var spot := _by_reeds(w)
	if spot.is_empty():
		return "no reeds on the map away from a stream"
	var drink := ""
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).get("satisfied_by", "")) == "hydration":
			drink = id
	for at in [spot[0], spot[1]]:   # beside them, and standing in them
		pc.pos = at
		pc.action = null
		pc.inventory.clear()
		pc.needs[drink] = 40.0
		var why := Commands.apply(w, defs, {"type": "satisfy", "need": drink})
		if why != "" or float(pc.needs[drink]) <= 40.0:
			return "drinking at %s (%s) beside reeds: '%s', %.0f" % [at, w.map.terrain_at(at), why, float(pc.needs[drink])]
	# villagers: the same rule (AI.nearest_drink_spot reads the ground's hydration)
	var near: Vector2i = AI.nearest_drink_spot(w, defs, spot[0])
	if near != spot[0]:
		return "a villager beside reeds finds the nearest drink spot at %s, not where they stand %s" % [near, spot[0]]
	if not AI.all_drink_spots(w, defs).has(spot[1]):
		return "the reed tile itself is a drink spot (walkable, on water)"
	return ""


# --- a tile part done --------------------------------------------------------------------------

func a_one_off_carries_on() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var at := _open(w, "forest", 1)
	if at.x < 0:
		return "no woods"
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "" or pc.action == null or not pc.action.has("clear"):
		return "no clearing job: %s" % [pc.action]
	var clear_s := int(pc.action.clear_s)
	if not _run_until(w, func(): return int(pc.action.progress) * 2 >= clear_s, 24 * Clock.HOUR):
		return "no progress"
	var done := int(pc.action.progress)
	var held = w.path_held.get(Paths.index(w, at))
	if held == null or int(held[1]) < 400:
		return "the clearing's share isn't kept on the tile: %s" % [held]
	pc.action = null   # something else came up
	Sim.run(w, defs, Clock.HOUR)
	pc.pos = at
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "":
		return "can't start again"
	var again := int(pc.action.progress)
	print("  felling half done (%d s of %d), started again at %d s" % [done, clear_s, again])
	if absi(again - done) > clear_s / 50 + 60:
		return "started again at %d s, not where it was (%d s)" % [again, done]
	# past the clearing, the laying stopped and taken up again
	if not _run_until(w, func(): return pc.action == null or not pc.action.has("clear"), 24 * Clock.HOUR) or pc.action == null:
		return "the clearing never ended"
	Sim.run(w, defs, 5 * 60)
	pc.action = null
	if w.map.has_tag(at, "forest"):
		return "the tree still stands past its felling"
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "" or pc.action.has("clear"):
		return "the laying taken up again: %s" % [pc.action]
	if int(pc.action.progress) <= 0:
		return "the laying's share was lost"
	if not _run_until(w, func(): return pc.action == null, 6 * Clock.HOUR) or Paths.at(w, at) != "earth_path":
		return "never laid"
	if w.path_held.has(Paths.index(w, at)):
		return "the tile's share outlives the path laid"
	return _problems(w)


func a_walk_tile_carries_on() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var at := _open(w, "forest", 1)
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	pc.ai["pave"] = "earth_path"
	var a := {"type": "walk", "path": [], "progress": 0, "dir": [1, 0]}
	pc.action = a
	Paths.arrive(w, defs, pc, a)
	var owed := int(a.get("lay_left", 0))
	if owed <= 0 or not a.has("clear"):
		return "no clearing owed on the walk's tile: %s" % [a]
	a.progress = owed / 2
	if Paths.pay(w, defs, pc, a):
		return "paid in full at half"
	Paths.drop_lay(pc)   # a press another way: the tile left as it is
	var b := {"type": "walk", "path": [], "progress": 0, "dir": [1, 0]}
	pc.action = b
	Paths.arrive(w, defs, pc, b)
	var left := int(b.get("lay_left", 0))
	print("  owed %d s, half paid, stepped back on: %d s left" % [owed, left])
	if absi(left - (owed - owed / 2)) > owed / 50 + 60:
		return "back on the tile %d s are owed, not the half left (%d)" % [left, owed - owed / 2]
	pc.ai.erase("pave")
	pc.action = null
	# ...and a one-off taken up there goes on from it too
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "":
		return "a one-off there refused"
	if absi(int(pc.action.progress) - owed / 2) > owed / 50 + 60:
		return "a one-off at the walk's tile starts at %d, not %d" % [int(pc.action.progress), owed / 2]
	return ""


# --- planning as you walk ------------------------------------------------------------------------

func planning_as_you_walk() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	if run.is_empty():
		return "no grass"
	pc.pos = run[0]
	pc.action = null
	if Commands.apply(w, defs, {"type": "plan_pave", "path": "earth_path"}) != "":
		return "planning refused"
	if not w.path_plans.has(Paths.index(w, run[0])):
		return "the tile where planning began isn't planned"
	var t0 := w.time
	if not _step_to(w, run[-1]):
		return "the walk stopped"
	var mins := (w.time - t0) / 60
	for p in run:
		if String(w.path_plans.get(Paths.index(w, p), "")) != "earth_path":
			return "%s not planned (%d plans)" % [p, w.path_plans.size()]
		if Paths.at(w, p) != "":
			return "planning laid a path"
	if mins > 5 * 6:
		return "the walk waited on the planning: %d min for 5 steps" % mins
	# laying as you walk and planning as you walk: one or the other
	if Commands.apply(w, defs, {"type": "pave", "path": "earth_path"}) != "" or pc.ai.has("plan_pave"):
		return "laying as you walk left planning on"
	if Commands.apply(w, defs, {"type": "plan_pave", "path": "earth_path"}) != "" or pc.ai.has("pave"):
		return "planning left laying as you walk on"
	if Commands.apply(w, defs, {"type": "plan_pave", "path": ""}) != "" or pc.ai.has("plan_pave"):
		return "it doesn't stop"
	# woods are planned (cleared when laid); water is not
	var wood := _open(w, "forest", 0)
	if not Paths.plan_takes(w, defs, "earth_path", wood):
		return "woods can't be planned"
	# taking a plan off
	pc.pos = run[2]
	if Commands.apply(w, defs, {"type": "unplan_path"}) != "" or w.path_plans.has(Paths.index(w, run[2])):
		return "the plan isn't taken off"
	# a path laid on a planned tile meets it
	pc.pos = run[3]
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "":
		return "laying a planned tile refused"
	if not _run_until(w, func(): return pc.action == null, 2 * Clock.HOUR) or w.path_plans.has(Paths.index(w, run[3])):
		return "a laid tile is still planned"
	return _problems(w)


## A villager of `home` (by id order), or null.
func _villager(w: World, home: String):
	for o in Places.members(w, home):
		if o.id != w.pc and o.alive:
			return o
	return null


func the_household_lays_the_plans() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	var v = _villager(w, home)
	if v == null:
		return "nobody at home"
	var run := _grass_run(w, 5)
	for p in run:
		w.path_plans[Paths.index(w, p)] = "earth_path"
	var wood := _open(w, "forest", 0)
	w.path_plans[Paths.index(w, wood)] = "earth_path"
	w.path_plans[Paths.index(w, run[0] + Vector2i(0, 1))] = "stone_path"   # (no stone at home: it waits)
	w.paths_rev += 1
	var c: Dictionary = Paths.chore(w, defs, v)
	if c.is_empty() or not c.has("plan") or float(c.score) <= Paths.PATH_SCORE:
		return "the chore isn't a plan, above home's own: %s" % [c]
	var first := Vector2i(int(c.at[0]), int(c.at[1]))
	if not run.has(first):
		return "the chore's tile %s isn't one of the open plans" % [first]
	_no_axe(w, v)
	if Paths.next_plan(w, defs, v, home, 5) != Vector2i(-1, -1):
		return "the woods or the stone are taken on with no axe, no stone"
	# in the bubble: the goal acted on lays the tile
	v.pos = first
	v.action = null
	AI.act(w, defs, v, c)
	if v.action == null or String(v.action.get("type", "")) != "lay_path":
		return "acting on it: %s" % [v.action]
	for k in 600:
		if v.action == null:
			break
		_feed(v)
		Paths.tick(w, defs, v, Sim.TICK)
	if Paths.at(w, first) != "earth_path" or w.path_plans.has(Paths.index(w, first)):
		return "the planned tile isn't laid (%s)" % Paths.at(w, first)
	# away: an hour lays a few, plans before home's own; the axe (and room in the pack) lets the woods be cleared
	for st in v.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	v.inventory.clear()
	_give(w, v.inventory, "axe", 1)
	for k in 4:
		Paths.hour_away(w, defs, v)
	for p in run:
		if Paths.at(w, p) != "earth_path":
			return "away, %s still unlaid" % [p]
	if Paths.at(w, wood) != "earth_path" or w.map.has_tag(wood, "forest"):
		return "the planned woods aren't cleared and laid (%s, %s)" % [Paths.at(w, wood), w.map.terrain_at(wood)]
	if not w.path_plans.has(Paths.index(w, run[0] + Vector2i(0, 1))):
		return "the stone plan with no stone at home went"
	return _problems(w)


func plans_save_and_load() -> String:
	var w := _world()
	var run := _grass_run(w, 3)
	w.path_plans[Paths.index(w, run[0])] = "earth_path"
	w.path_plans[Paths.index(w, run[1])] = "stone_path"
	w.path_held[Paths.index(w, run[2])] = ["earth_path", 1000, 420]
	var before := _form(w)
	var d := Codec.from_dict(JSON.parse_string(before), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	if w2.path_plans != w.path_plans or w2.path_held != w.path_held:
		return "plans %s / %s, held %s / %s" % [w2.path_plans, w.path_plans, w2.path_held, w.path_held]
	if _form(w2) != before:
		return "doesn't round-trip"
	var bare := _world()
	if Paths.save_form(bare).has("plan") or Paths.save_form(bare).has("held"):
		return "a world with none writes them"
	return ""


# --- the headship card -------------------------------------------------------------------------

## The player's village with an NPC at its head and the player the one the others think best of:
## [world, the head]. With `npc_best`, a housemate is thought better of than the player.
func _heads(npc_best := false) -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var home := ""   # (the village with the most grown folk: the player settles there)
	var most := -1
	for pl in w.map.places:
		var k: int = Places.members(w, String(pl.id)).filter(func(m): return Trouble._grown(w, defs, m)).size()
		if k > most:
			most = k
			home = String(pl.id)
	Strikeout._settle(w, defs, pc, home, Places.area(w, home), Vector2i(-1, -1))
	pc.born = mini(int(pc.born), w.time - 25 * Clock.year_seconds(defs.config.calendar))   # (grown: a fresh world's player may be under age)
	var grown: Array = Places.members(w, home).filter(func(m): return m.alive and m.kind == "person" and Trouble._grown(w, defs, m))
	if grown.size() < 3:
		return [w, null]
	var head = null
	for m in grown:
		if m != pc:
			head = m
			break
	Trouble.place_entity(w, home).ai["head"] = head.id
	var best = pc
	if npc_best:
		for m in grown:
			if m != pc and m != head:
				best = m
				break
	for m in grown:
		if m != best:
			Social.shift(w, m.id, best.id, 80.0 - Social.opinion(w, m.id, best.id))
	return [w, head]


func the_headship_card() -> String:
	var r := _heads()
	var w: World = r[0]
	var head = r[1]
	if head == null:
		return "too few at home"
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	if Trouble.decider(w, defs, home) != head or Trouble.successor(w, defs, home, head) != pc:
		return "set-up: head %s, successor %s" % [Trouble.decider(w, defs, home), Trouble.successor(w, defs, home, head)]
	if Trouble.step_down(w, defs, head, "old") != "":
		return "the step-down refused"
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != "headship":
		return "no headship petition: %s" % [p]
	if Trouble.decider(w, defs, home) != head:
		return "the player was made head without being asked"
	var words := Petitions.words(w, defs, p)
	var want := "%s would hand you the headship of %s." % [head.name, Places.label(w, home)]
	if words != want:
		return "words '%s', not '%s'" % [words, want]
	var ids: Array = Petitions.options(w, defs, p).map(func(o): return String(o.id))
	var labels: Array = Petitions.options(w, defs, p).map(func(o): return String(o.label))
	if ids != ["take", "other"] or labels != ["Take it", "Let someone else"]:
		return "options %s %s" % [ids, labels]
	if Petitions.lapse_words(p) == "":
		return "no lapse words"
	var why := Commands.apply(w, defs, {"type": "petition", "choice": "take"})
	if why != "" or Trouble.decider(w, defs, home) != pc:
		return "Take it: '%s', head %s" % [why, Trouble.decider(w, defs, home)]
	var ev: Dictionary = w.events[-1]
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "stepped_down":
			ev = w.events[i]
			break
	if ev.kind != "stepped_down" or int(ev.who[0]) != head.id or int(ev.who[1]) != pc.id:
		return "the stepping down isn't recorded: %s" % [ev]
	return _problems(w)


func letting_someone_else_take_it() -> String:
	var r := _heads()
	var w: World = r[0]
	var head = r[1]
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	Trouble.step_down(w, defs, head, "frail")
	var next = Trouble.successor(w, defs, home, head, pc)
	if next == null or next == pc:
		return "no one else"
	if Commands.apply(w, defs, {"type": "petition", "choice": "other"}) != "":
		return "Let someone else refused"
	if Trouble.decider(w, defs, home) != next:
		return "head %s, not the next by standing %s" % [Trouble.decider(w, defs, home), next]
	return ""


func a_lapse_lets_someone_else() -> String:
	var r := _heads()
	var w: World = r[0]
	var head = r[1]
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	Trouble.step_down(w, defs, head, "old")
	var p: Dictionary = Petitions.pending(w)
	if p.is_empty():
		return "not asked"
	w.time = int(p.until) + 1
	Petitions.hour(w, defs)
	var next = Trouble.decider(w, defs, home)
	if not Petitions.pending(w).is_empty() or next == pc or next == head:
		return "lapsed: head %s (the player %d, the old head %d)" % [next.id if next != null else -1, pc.id, head.id]
	return ""


func an_npc_successor_just_takes_it() -> String:
	var r := _heads(true)
	var w: World = r[0]
	var head = r[1]
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	var next = Trouble.successor(w, defs, home, head)
	if next == null or next == pc:
		return "set-up: the successor is %s" % [next]
	Trouble.step_down(w, defs, head, "old")
	if not Petitions.pending(w).is_empty() or Trouble.decider(w, defs, home) != next:
		return "an NPC successor waits on the player (%s)" % [Petitions.pending(w)]
	return ""


func held_while_another_waits() -> String:
	var r := _heads()
	var w: World = r[0]
	var head = r[1]
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	pc.ai["petition"] = {"kind": "fugitive", "nm": "Someone", "from": -1, "t": w.time, "until": w.time + 30 * Clock.HOUR}
	Trouble.step_down(w, defs, head, "old")
	if String(Petitions.pending(w).get("kind", "")) != "fugitive" or not pc.ai.has(Trouble.HEAD_ASK):
		return "not held behind the other petition: %s" % [pc.ai.get(Trouble.HEAD_ASK)]
	Commands.apply(w, defs, {"type": "petition", "choice": "refuse"})
	Petitions.hour(w, defs)
	if String(Petitions.pending(w).get("kind", "")) != "headship" or pc.ai.has(Trouble.HEAD_ASK):
		return "not asked once the slot was free: %s" % [Petitions.pending(w)]
	if Trouble.decider(w, defs, home) != head:
		return "the old head doesn't head it while the answer waits"
	return ""


# --- the empty villages grassed --------------------------------------------------------------

func empty_villages_grassed_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home: String = Places.home_id(w, pc)
	var empty = null
	var lived = null
	for pl in w.map.places:
		var n := 0
		var a: Rect2i = pl.area
		for y in range(a.position.y, a.end.y):
			for x in range(a.position.x, a.end.x):
				if w.map.in_bounds(Vector2i(x, y)) and w.map.terrain_at(Vector2i(x, y)) == "village_ground":
					n += 1
		if n < 20 or String(pl.id) == home:
			continue
		if empty == null:
			empty = pl
		elif lived == null:
			lived = pl
	if empty == null or lived == null:
		return "two villages with village earth"
	for m in Places.members(w, String(empty.id)):
		m.alive = false
	w._home_cache = {}
	var a: Rect2i = empty.area
	var built := Vector2i(-1, -1)
	var laid := Vector2i(-1, -1)
	var worn := Vector2i(-1, -1)
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var p := Vector2i(x, y)
			if not w.map.in_bounds(p):
				continue
			if w.map.terrain_at(p) == "village_ground":
				if w.structure_at(p) != null and built.x < 0:
					built = p
				elif w.structure_at(p) == null and laid.x < 0:
					laid = p
			elif w.map.terrain_at(p) == "grass" and w.structure_at(p) == null and worn.x < 0:
				worn = p
	if built.x < 0 or laid.x < 0 or worn.x < 0:
		return "set-up: %s %s %s" % [built, laid, worn]
	Paths.set_kind(w, defs, laid, "stone_path")
	Paths.set_kind(w, defs, worn, "worn_path")
	var d := Codec.to_dict(w, defs, "0.92.1")
	d.erase("grass093")
	var lived_before := _ground_of(w, lived)
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var left := 0
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var p := Vector2i(x, y)
			if w2.map.in_bounds(p) and w2.map.terrain_at(p) == "village_ground" and w2.structure_at(p) == null and Paths.at(w2, p) == "":
				left += 1
	if left > 0:
		return "%d tiles of open village earth left in the empty village" % left
	if w2.map.terrain_at(built) != "village_ground":
		return "the ground under a building was changed"
	if w2.map.terrain_at(laid) != "village_ground" or Paths.at(w2, laid) != "stone_path":
		return "a laid stone path (and the ground under it) wasn't kept"
	if Paths.at(w2, worn) != "":
		return "the trodden path is still there"
	if _ground_of(w2, lived) != lived_before:
		return "a village with people was changed"
	# once: the stamp, and a reload puts the ground back as worked ground
	var again := Codec.to_dict(w2, defs, "0.92.1")
	if not again.has("grass093"):
		return "no stamp written"
	var w3: World = Codec.from_dict(JSON.parse_string(JSON.stringify(again)), defs).world
	if _ground_of(w3, empty) != _ground_of(w2, empty):
		return "the grassed ground doesn't come back on a reload"
	if Regrass.grass_empty(w3, defs).size() != 0:
		return "a second pass finds more to do"
	# a 0.93 save without the stamp isn't touched
	var d93 := Codec.to_dict(w, defs, "0.93.0")
	d93.erase("grass093")
	var w4: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d93)), defs).world
	if w4.map.terrain_at(laid + Vector2i(0, 0)) != "village_ground" or _ground_of(w4, empty) != _ground_of(w, empty):
		return "a save from 0.93 on was grassed"
	return ""


func _ground_of(w: World, pl) -> Dictionary:
	var out := {}
	var a: Rect2i = pl.area
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p):
				var k: String = w.map.terrain_at(p) + "/" + Paths.at(w, p)
				out[k] = int(out.get(k, 0)) + 1
	return out


# --- the designer's world ------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var files := [playtest]
	var maps_dir := playtest.get_base_dir().path_join("maps")
	var live_cell := ""
	var dir := DirAccess.open(maps_dir)
	if dir != null:
		var names := Array(dir.get_files())
		names.sort()
		for f in names:
			if String(f).ends_with(".json"):
				files.append(maps_dir.path_join(f))
	var seen := {}
	for f in files:
		var raw = JSON.parse_string(FileAccess.get_file_as_string(f))
		if not raw is Dictionary:
			return "can't read %s" % f
		var cell := String(raw.get("cell", ""))
		if f == playtest:
			live_cell = cell
		elif cell == live_cell or seen.has(cell):
			continue   # (the live land's own copy)
		seen[cell] = true
		var before := {}
		var before_w: World = _bare_load(raw)
		var d := Codec.from_dict(raw, defs)
		if d.world == null:
			return "%s: %s" % [f, d.error]
		var w: World = d.world
		w._defs = defs
		var changed := []
		var total := 0
		for pl in w.map.places:
			var n := 0
			var a: Rect2i = pl.area
			for y in range(a.position.y, a.end.y):
				for x in range(a.position.x, a.end.x):
					var p := Vector2i(x, y)
					if w.map.in_bounds(p) and before_w.map.in_bounds(p) and (w.map.terrain_at(p) != before_w.map.terrain_at(p) or Paths.at(w, p) != Paths.at(before_w, p)):
						n += 1
			if n > 0:
				changed.append("%s %d" % [String(pl.get("label", pl.id)), n])
				total += n
			elif Places.members(w, String(pl.id)).is_empty() and false:
				pass
		print("  (land %s: %s; %d tiles)" % [cell, ", ".join(changed) if not changed.is_empty() else "nothing", total])
		for pl in w.map.places:
			var lived: bool = not Places.members(w, String(pl.id)).is_empty()
			if lived and changed.any(func(c): return String(c).begins_with(String(pl.get("label", pl.id)) + " ")):
				return "a village with people changed: %s" % pl.id
		var again := Codec.to_dict(w, defs, "0.93.0")
		if not again.has("grass093"):
			return "no stamp"
	return ""


## The world as it loads with the one-off left out (its stamp put on before loading).
func _bare_load(raw: Dictionary) -> World:
	var d: Dictionary = raw.duplicate(true)
	d["grass093"] = 1
	return Codec.from_dict(d, defs).world
