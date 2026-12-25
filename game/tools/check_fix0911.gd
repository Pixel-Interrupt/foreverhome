extends SceneTree
## 0.91.1, five fixes from the designer's playtest (tests/test_fix0911.py runs it, an item at a time):
##   move:     everyone walks four ways (Pathing's grid, the lie of the land, animals, ferals,
##             livestock, children, a fight's fall-back and step round a foe, flight): no step on
##             the corner, and the same ground is reached as before.
##   forge:    a forge nobody works at banks down (Fire: a tenth of its fuel), lit and warm, and
##             burns at the full rate only while work at it runs (playtest: "I fed the forge with
##             like a week's worth of firewood and it went out in a matter of hours").
##   trees:    a building laid on trees takes the felling and grubbing too, clears the ground as it
##             goes up and leaves the wood beside it; nothing is gathered under a standing building.
##   firewood: cutting wood starts on a full pack; what won't fit goes on a pile at the feet.
##   carcass:  carcasses rot by size (a rabbit in hours, a wolf within the day); a hunter who follows
##             the Quiet or the Green (or of a village of the woods) buries the kill at once.
##   godot --headless --path game --script res://tools/check_fix0911.gd -- [--item move] [--only name]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Roads := preload("res://sim/systems/roads.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Children := preload("res://sim/systems/children.gd")
const Team := preload("res://sim/systems/team.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs

const ITEMS := {
	"move": ["routes_go_four_ways", "the_same_ground_is_reached", "a_walk_goes_four_ways", "beasts_step_four_ways",
			"a_fight_steps_four_ways", "flight_widens_the_gap"],
	"forge": ["a_forge_left_alone_banks_down", "work_at_the_forge_burns_full", "the_day_step_burns_banked",
			"a_campfire_burns_as_before", "stoked_is_saved"],
	"trees": ["a_plan_on_trees_takes_longer", "finishing_clears_the_ground_and_piles_the_wood",
			"nothing_is_gathered_under_a_building", "a_plan_is_saved_with_its_trees", "villagers_build_on_open_ground_first"],
	"firewood": ["a_full_pack_still_cuts_firewood", "a_villager_too", "other_gathering_still_refuses", "quarried_stone_piles_too"],
	"carcass": ["carcasses_rot_by_size", "a_follower_of_the_quiet_buries_the_kill", "others_leave_it_lying"],
}


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact burn rates
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var a := Args.parse()
	var item := String(a.get("item", ""))
	var only := String(a.get("only", ""))
	var names := []
	for k in ITEMS:
		if item == "" or item == k:
			names.append_array(ITEMS[k])
	if only != "":
		names = names.filter(func(x): return x == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7, people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w._defs = defs
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 400 * Clock.DAY   # (no offers in the way)
	_season(w, 1, 4, 10)
	return w


func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Whether every step of `path` (tiles after `from`) is one tile square to the last.
func _four_ways(from: Vector2i, path: Array) -> String:
	var at := from
	for p in path:
		var q := Vector2i(int(p[0]), int(p[1])) if p is Array else Vector2i(p)
		if absi(q.x - at.x) + absi(q.y - at.y) != 1:
			return "%s -> %s" % [at, q]
		at = q
	return ""


## Walkable tiles round the spawn, a seeded spread.
func _tiles(w: World, n: int, reach: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	var tries := 0
	while out.size() < n and tries < n * 50:
		tries += 1
		var p: Vector2i = w.map.spawn + Vector2i(rng.randi_range(-reach, reach), rng.randi_range(-reach, reach))
		if w.map.in_bounds(p) and w.map.walkable(p):
			out.append(p)
	return out


## A walkable tile next to a tile tagged `tag`, nearest the spawn, nothing standing there.
func _beside_tag(w: World, tag: String, from := Vector2i(-1, -1)) -> Vector2i:
	var c: Vector2i = w.map.spawn if from.x < 0 else from
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = c + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.map.has_tag(p, tag):
					continue
				for st in Combat.WAYS:
					if w.map.in_bounds(p + st) and w.map.has_tag(p + st, tag):
						return p
	return Vector2i(-1, -1)


## The top-left of a `n` x `n` square of forest, nothing on it, a hut may be laid there.
func _forest_site(w: World, n: int) -> Vector2i:
	var c: Vector2i = w.map.spawn
	for r in range(4, 150):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = c + Vector2i(dx, dy)
				var ok := true
				for yy in range(-1, n + 1):
					for xx in range(-1, n + 1):
						var q := p + Vector2i(xx, yy)
						if not w.map.in_bounds(q) or w.map.terrain_at(q) != "forest" or w.structure_at(q) != null:
							ok = false
				if ok and Building.placement_problem(w, defs, "hut", p) == "":
					return p
	return Vector2i(-1, -1)


func _fill_pack(w: World, e, pid: String) -> void:
	var d: Dictionary = defs.get_def("processes", pid)
	var n := 0
	while not Work.pack_full(defs, e, d) and n < 400:
		Inventory.add(e.inventory, "stone", 1)
		w.ledger_change("stone", 1)
		n += 1


func _piles_round(w: World, at: Vector2i) -> Array:
	var out := []
	for s in w.structures:
		if Commands.is_loose(defs, s) and s.has("storage") and Combat.dist(Vector2i(s.pos[0], s.pos[1]), at) <= 2:
			out.append(s)
	return out


# --- move ------------------------------------------------------------------------------------------

func routes_go_four_ways() -> String:
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var pts := _tiles(w, 40, 40, rng)
	var found := 0
	for i in range(0, pts.size() - 1, 2):
		var path := Pathing.find(w.map, pts[i], pts[i + 1])
		if path.is_empty():
			continue
		found += 1
		var bad := _four_ways(pts[i], path)
		if bad != "":
			return "a route steps on the corner: %s" % bad
	if found < 10:
		return "routes found: %d" % found
	# a long way, stage by stage (the lie of the land)
	var a: Vector2i = w.map.spawn
	var far := Places_area_centre(w, "eastmere")
	var at := a
	for k in 12:
		var st := Roads.stage(w.map, at, far)
		if st.is_empty():
			break
		var bad := _four_ways(at, st)
		if bad != "":
			return "a long road steps on the corner: %s" % bad
		at = Vector2i(st[-1])
	if at == a:
		return "no long road found"
	return ""


func Places_area_centre(w: World, pid: String) -> Vector2i:
	var area: Rect2i = preload("res://sim/systems/places.gd").area(w, pid)
	var c := area.get_center()
	for r in 10:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := c + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p):
					return p
	return c


## No-corner-cutting eight ways reached exactly what four ways reach: the same answer.
func the_same_ground_is_reached() -> String:
	var w := _world()
	var g8 := AStarGrid2D.new()
	var g4: AStarGrid2D = Pathing.grid(w.map)
	g8.region = g4.region
	g8.cell_size = Vector2(1, 1)
	g8.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g8.update()
	for y in range(g4.region.position.y, g4.region.end.y):
		for x in range(g4.region.position.x, g4.region.end.x):
			var p := Vector2i(x, y)
			if g4.is_point_solid(p):
				g8.set_point_solid(p, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var pts := _tiles(w, 60, 90, rng)
	for i in range(0, pts.size() - 1, 2):
		var a: bool = not g4.get_id_path(pts[i], pts[i + 1]).is_empty()
		var b: bool = not g8.get_id_path(pts[i], pts[i + 1]).is_empty()
		if a != b:
			return "%s to %s: four ways %s, eight ways %s" % [pts[i], pts[i + 1], a, b]
	return ""


func a_walk_goes_four_ways() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var to := Vector2i(205, 122)
	var why := _go(w, {"type": "walk_to", "x": to.x, "y": to.y})
	if why != "":
		return "walk_to: %s" % why
	var bad := _four_ways(pc.pos, pc.action.path)
	if bad != "":
		return "the player's route steps on the corner: %s" % bad
	# and everyone else's walks over two hours of the homestead's day
	for i in 24 * 12:
		Sim.run(w, defs, 25)
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "person" and e.alive and e.tier == 1 and e.action != null and e.action.get("type", "") == "walk" and e.action.has("path") and not e.action.has("dir"):
				var b := _four_ways(e.pos, e.action.path)
				if b != "":
					return "%s's route steps on the corner: %s" % [e.name, b]
	return ""


## A beast's minute of going (the trail it lays, from where it stood) is all square steps.
func _trail_of(w: World, e, f: Callable) -> String:
	var start: Vector2i = e.pos
	e.ai["trail"] = []
	f.call()
	var t: Array = e.ai.get("trail", [])
	e.ai.erase("trail")
	var bad := _four_ways(start, t)
	return bad


func beasts_step_four_ways() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var spot := _beside_tag(w, "meadow")
	var deer = Animals.spawn_at(w, defs, "deer", spot)
	for i in 60:
		deer.pos = spot
		var b := _trail_of(w, deer, func(): Animals._wander(w, deer, 4))
		if b != "":
			return "a wandering deer stepped on the corner: %s" % b
	for to in [spot + Vector2i(7, 5), spot + Vector2i(-6, 9), spot + Vector2i(3, -8)]:
		deer.pos = spot
		var b := _trail_of(w, deer, func(): Feral._step_toward(w, deer, to, 6))
		if b != "":
			return "a feral's step home went on the corner: %s" % b
		if deer.pos == spot:
			return "a feral's step home went nowhere (toward %s)" % to
		deer.pos = spot
		b = _trail_of(w, deer, func(): Livestock._amble_to(w, deer, to, 6))
		if b != "":
			return "livestock ambling went on the corner: %s" % b
	for st in Children.STEPS:
		if absi(st.x) + absi(st.y) != 1:
			return "a child's steps include %s" % st
	# a minute of a startled deer's running (from the player close by)
	deer.pos = spot
	pc.pos = spot + Vector2i(2, 2)
	pc.action = {"type": "walk", "path": [], "progress": 0}
	deer.ai["trail"] = []
	Animals.ai_tick(w, defs, deer)   # (the minute's first step is taken at once, the rest wait in the trail)
	var run := [deer.pos] + Array(deer.ai.get("trail", []))
	deer.ai.erase("trail")
	var b2 := _four_ways(spot, run) if deer.pos != spot else ""
	if b2 != "":
		return "a running deer stepped on the corner: %s" % b2
	return ""


func a_fight_steps_four_ways() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var at := _beside_tag(w, "meadow")
	pc.pos = at
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(1, 1))
	wolf.combat = {"target": pc.id}
	var p := Team.past_foe(w, pc, at + Vector2i(1, 1), at + Vector2i(3, 3))
	if p.x >= 0 and absi(p.x - at.x) + absi(p.y - at.y) != 1:
		return "round a foe on the corner: %s" % [p - at]
	var tile := Combat.refuge_step_tile(w, defs, pc)
	if tile.x >= 0 and absi(tile.x - at.x) + absi(tile.y - at.y) != 1:
		return "toward a refuge on the corner: %s" % [tile - at]
	return ""


## A runner's first step from a threat on the corner is a square one that widens the gap.
func flight_widens_the_gap() -> String:
	var w := _world(7, false)
	var at := _beside_tag(w, "meadow")
	var deer = Animals.spawn_at(w, defs, "deer", at)
	for from in [at + Vector2i(4, 0), at + Vector2i(0, -5), at + Vector2i(3, 3), at + Vector2i(-4, 2)]:
		deer.pos = at
		var n := Combat.flee_step_tile(w, deer, from)
		if n.x < 0:
			continue
		if absi(n.x - at.x) + absi(n.y - at.y) != 1:
			return "a flight stepped on the corner: %s" % [n - at]
		if (Vector2(n) - Vector2(from)).length() <= (Vector2(at) - Vector2(from)).length():
			return "a flight from %s didn't widen the gap (stepped %s)" % [from - at, n - at]
	return ""


# --- forge -----------------------------------------------------------------------------------------

func _forge(w: World, fuel: float) -> Dictionary:
	var at := _beside_tag(w, "meadow")
	for r in 30:
		var p := at + Vector2i(r, 0)
		var ok := true
		for yy in 2:
			for xx in 2:
				var q := p + Vector2i(xx, yy)
				if not w.map.walkable(q) or w.structure_at(q) != null:
					ok = false
		if ok:
			return w.add_structure(defs, "forge", p, fuel)
	return {}


func a_forge_left_alone_banks_down() -> String:
	var w := _world(7, false)
	var f := _forge(w, 40.0)   # the designer's ten firewood
	if f.is_empty():
		return "no ground for a forge"
	var banked := float(defs.get_def("structures", "forge").burns.get("banked_per_hour", 0.0))
	if banked <= 0.0 or banked > 0.25 * 0.2:
		return "the forge banks to a small burn in the data (%.3f an hour)" % banked
	Sim.run(w, defs, 40 * Clock.HOUR)
	if not Fire.lit(f):
		return "forty hours alone and it's out (fuel %.2f)" % float(f.get("fuel", 0.0))
	if float(f.fuel) < 40.0 - 40.0 * banked - 0.05:
		return "forty hours banked took %.2f hours of fuel (want %.2f)" % [40.0 - float(f.fuel), 40.0 * banked]
	if Fire.lit_near(w, defs, Vector2i(f.pos[0], f.pos[1]) + Vector2i(-1, 0)) == null:
		return "a banked forge is lit to cook on"
	if absf(Fire.hours_left(defs, f, w) - float(f.fuel) / banked) > 0.01:
		return "the hours left are read at the banked rate"
	return ""


func work_at_the_forge_burns_full() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var f := _forge(w, 10.0)
	if f.is_empty():
		return "no ground for a forge"
	pc.pos = Vector2i(f.pos[0], f.pos[1]) + Vector2i(-1, 0)
	var pid := ""
	for id in defs.ids("processes"):
		if String(defs.get_def("processes", id).get("requires", {}).get("station", "")) == "forge":
			pid = String(id)
			break
	if pid == "":
		return "no forge work in the data"
	Work._stoke(w, defs, pc, pid)
	if int(f.get(Fire.STOKED, 0)) <= w.time:
		return "work at the forge stokes it"
	var before := float(f.fuel)
	Fire.tick(w, defs, Clock.MINUTE * 5)
	var took := before - float(f.fuel)
	if absf(took - 0.25 * 5.0 / 60.0) > 1e-6:
		return "stoked, five minutes took %.4f (want %.4f)" % [took, 0.25 * 5.0 / 60.0]
	# not station work: no stoke
	f.erase(Fire.STOKED)
	Work._stoke(w, defs, pc, "chop_firewood")
	if f.has(Fire.STOKED):
		return "chopping wood beside it doesn't stoke it"
	return ""


func the_day_step_burns_banked() -> String:
	var w := _world(7, false)
	var f := _forge(w, 40.0)
	if f.is_empty():
		return "no ground for a forge"
	var day := Fire.burn_for(w, defs, f, 24.0)
	var banked := float(defs.get_def("structures", "forge").burns.banked_per_hour)
	if absf(day - 24.0 * banked) > 1e-6:
		return "a day banked burns %.3f (want %.3f)" % [day, 24.0 * banked]
	f[Fire.STOKED] = w.time + 3 * Clock.HOUR
	day = Fire.burn_for(w, defs, f, 24.0)
	if absf(day - (3.0 * 0.25 + 21.0 * banked)) > 1e-6:
		return "three hours stoked then banked burns %.3f" % day
	f.erase(Fire.STOKED)
	f.fuel = 5.0
	Fire.burn_working(w, defs, f, 2.0)
	if absf(float(f.fuel) - (5.0 - 2.0 * (0.25 - banked))) > 1e-6:
		return "two hours' work in the day step take the full burn's difference: %.3f" % float(f.fuel)
	return ""


func a_campfire_burns_as_before() -> String:
	var w := _world(7, false)
	for s in w.structures:
		if s.type == "campfire":
			s.fuel = 10.0
			var rate := float(defs.get_def("structures", "campfire").burns.fuel_per_hour)
			if absf(Fire.burn_for(w, defs, s, 4.0) - 4.0 * rate) > 1e-9 or absf(Fire.rate(w, defs, s) - rate) > 1e-9:
				return "a campfire burns its own rate"
			return ""
	return "no campfire on the map"


func stoked_is_saved() -> String:
	var w := _world(7, false)
	var f := _forge(w, 12.0)
	f[Fire.STOKED] = w.time + 600
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	if w2 == null:
		return "load: %s" % [r]
	for s in w2.structures:
		if int(s.id) == int(f.id):
			return "" if int(s.get(Fire.STOKED, 0)) == w.time + 600 else "stoked: %s" % [s.get(Fire.STOKED)]
	return "the forge is gone after a load"


# --- trees -----------------------------------------------------------------------------------------

func a_plan_on_trees_takes_longer() -> String:
	var w := _world()
	var site := _forest_site(w, 3)
	if site.x < 0:
		return "no forest for a hut"
	var gw := Building.ground_work(w, defs, "hut", site)
	var per := int(defs.get_def("processes", "fell_timber").labour_minutes) + int(defs.get_def("processes", "grub_stumps").labour_minutes)
	if int(gw.tiles) != 9 or int(gw.minutes) != 9 * per:
		return "nine trees under a hut: %s (want 9 tiles, %d minutes)" % [gw, 9 * per]
	var why := Building.place(w, defs, "hut", site, w.pc)
	if why != "":
		return "laid on trees: %s" % why
	var plan: Dictionary = w.plans[-1]
	var base := float(defs.get_def("structures", "hut").build.labour_hours)
	if absf(Building.labour_of(defs, plan) - (base + 9.0 * per / 60.0)) > 1e-6:
		return "its labour %.2f h (want %.2f)" % [Building.labour_of(defs, plan), base + 9.0 * per / 60.0]
	# on open ground: as it always was
	var open := Vector2i(-1, -1)
	for r in range(3, 60):
		var p: Vector2i = w.map.spawn + Vector2i(r, r)
		if Building.placement_problem(w, defs, "hut", p) == "" and int(Building.ground_work(w, defs, "hut", p).tiles) == 0:
			open = p
			break
	if open.x >= 0:
		Building.place(w, defs, "hut", open, w.pc)
		var p2: Dictionary = w.plans[-1]
		if p2.has(Building.TREES) or absf(Building.labour_of(defs, p2) - base) > 1e-6:
			return "a hut on open ground takes its own hours"
	# a field never on woods; a bridge or a planting isn't asked
	if int(Building.ground_work(w, defs, "young_tree" if defs.has("structures", "young_tree") else "pile", site).tiles) != 0:
		return "a planting doesn't clear the trees"
	return ""


func finishing_clears_the_ground_and_piles_the_wood() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var site := _forest_site(w, 3)
	if site.x < 0:
		return "no forest for a hut"
	Building.place(w, defs, "hut", site, w.pc)
	var plan: Dictionary = w.plans[-1]
	pc.pos = site + Vector2i(-1, 1)
	var ledger_poles := int(w.ledger.get("poles", 0))
	var ledger_wood := int(w.ledger.get("firewood", 0))
	var n := 0
	while not Building.add_labour(w, defs, pc, plan, 4 * Clock.HOUR) and n < 200:
		n += 1
	for dy in 3:
		for dx in 3:
			var t := w.map.terrain_at(site + Vector2i(dx, dy))
			if t != "grass":
				return "under the hut is %s" % t
	var poles := 0
	var wood := 0
	for s in _piles_round(w, site + Vector2i(1, 1)):
		poles += Inventory.count(s.storage, "poles")
		wood += Inventory.count(s.storage, "firewood")
	if poles != 27 or wood != 9 * (4 + 3):
		return "the wood beside it: %d poles, %d firewood (want 27, 63)" % [poles, wood]
	if int(w.ledger.get("poles", 0)) - ledger_poles != 27 or int(w.ledger.get("firewood", 0)) - ledger_wood != 63:   # (nothing was delivered: the hut's own poles aren't taken)
		return "the ledger enters the wood (poles %+d, firewood %+d)" % [int(w.ledger.get("poles", 0)) - ledger_poles, int(w.ledger.get("firewood", 0)) - ledger_wood]
	var built := _events(w, "built")
	if built.is_empty() or int(built[-1].data.get("cleared", 0)) != 9:
		return "the built event says it cleared nine"
	return ""


func nothing_is_gathered_under_a_building() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var site := _forest_site(w, 3)
	if site.x < 0:
		return "no forest for a hut"
	var s: Dictionary = w.add_structure(defs, "hut", site, 0.0)   # an older world's hut on the woods
	var mid := site + Vector2i(1, 1)
	pc.pos = mid
	var c := Work.check(w, defs, pc, "chop_firewood")
	if c.why == "":
		return "firewood cut from under the hut (source %s)" % [c.source]
	var req: Dictionary = defs.get_def("processes", "chop_firewood").requires
	if Work.source_ok(w, req, mid, "chop_firewood"):
		return "the ground under the hut is a source"
	if not Work.source_ok(w, req, site + Vector2i(-1, -1), "chop_firewood"):
		return "the woods beside it still are"
	if w.map.terrain_at(mid) != "forest":
		return "the old hut's woods are left as they were"
	pc.pos = site + Vector2i(-1, 1)
	c = Work.check(w, defs, pc, "chop_firewood")
	if c.why != "" or c.source == null or Rect2i(site, Vector2i(3, 3)).has_point(c.source):
		return "beside it, the woods outside are cut (%s, %s)" % [c.why, c.source]
	if s.is_empty():
		return "no hut"
	return ""


func a_plan_is_saved_with_its_trees() -> String:
	var w := _world()
	var site := _forest_site(w, 3)
	Building.place(w, defs, "hut", site, w.pc)
	var want := int(w.plans[-1].get(Building.TREES, 0))
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	if w2 == null:
		return "load: %s" % [r]
	var got := int(w2.plans[-1].get(Building.TREES, -1))
	return "" if want > 0 and got == want else "trees %d after a load (was %d)" % [got, want]


func villagers_build_on_open_ground_first() -> String:
	var w := _world()
	var P = preload("res://sim/systems/priorities.gd")
	var home: Rect2i = preload("res://sim/systems/places.gd").area(w, "homestead")
	var at: Vector2i = P.site_for(w, defs, home, "hut")
	if at.x < 0:
		return ""   # no room at all: nothing to say
	var gw := Building.ground_work(w, defs, "hut", at)
	# is there open ground for one anywhere in the area?
	var open := false
	for y in range(home.position.y + 1, home.end.y - 3):
		for x in range(home.position.x + 1, home.end.x - 3):
			var p := Vector2i(x, y)
			if Building.placement_problem(w, defs, "hut", p) == "" and int(Building.ground_work(w, defs, "hut", p).tiles) == 0:
				open = true
	if open and int(gw.tiles) > 4:
		return "with open ground about, the household's hut went on %d tiles of trees" % int(gw.tiles)
	return ""


# --- firewood --------------------------------------------------------------------------------------

func a_full_pack_still_cuts_firewood() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.pos = _beside_tag(w, "forest")
	_fill_pack(w, pc, "chop_firewood")
	while Inventory.room_for(defs, pc, "firewood") > 0:
		Inventory.add(pc.inventory, "stone", 1)
		w.ledger_change("stone", 1)
	var c := Work.check(w, defs, pc, "chop_firewood")
	if c.why != "":
		return "refused with a full pack: %s" % c.why
	var why := _go(w, {"type": "work", "process": "chop_firewood", "repeat": false})
	if why != "":
		return "work: %s" % why
	Sim.run(w, defs, 75 * Clock.MINUTE)
	var wood := 0
	for s in _piles_round(w, pc.pos):
		wood += Inventory.count(s.storage, "firewood")
	if wood <= 0:
		return "no firewood on a pile at their feet (pack %d)" % Inventory.count(pc.inventory, "firewood")
	return ""


## 0.99 (playtest: "quarry stone with an empty pack and I get 'pack is too full'": a round of stone
## is 18 kg and more, so a second never fitted): stone and ore are stacked where they are dug, as wood is.
func quarried_stone_piles_too() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.pos = _beside_tag(w, "rock")
	if pc.pos.x < 0:
		return "no rock"
	pc.inventory.clear()
	while Inventory.room_for(defs, pc, "stone") > 2:   # (a round already in the pack, nearly no room for another)
		Inventory.add(pc.inventory, "stone", 1)
		w.ledger_change("stone", 1)
	var c := Work.check(w, defs, pc, "quarry_stone")
	if c.why != "":
		return "refused with the pack nearly full of stone: %s" % c.why
	var why := _go(w, {"type": "work", "process": "quarry_stone", "repeat": false})
	if why != "":
		return "work: %s" % why
	Sim.run(w, defs, 3 * Clock.HOUR)
	var piled := 0
	for s in _piles_round(w, pc.pos):
		piled += Inventory.count(s.storage, "stone")
	if piled <= 0:
		return "no stone on a pile at their feet (pack %d)" % Inventory.count(pc.inventory, "stone")
	for pid in ["pick_rubble", "mine_ore", "mine_silver"]:
		if not bool(defs.get_def("processes", pid).get("piles_when_full", false)):
			return "%s piles when full too" % pid
	return ""


func a_villager_too() -> String:
	var w := _world()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc:
			e.pos = _beside_tag(w, "forest")
			_fill_pack(w, e, "chop_firewood")
			var c := Work.check(w, defs, e, "chop_firewood")
			return "" if c.why == "" else "a villager refused: %s" % c.why
	return "nobody else"


func other_gathering_still_refuses() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.pos = _beside_tag(w, "berries")
	if pc.pos.x < 0:
		return "no berries"
	var pid := ""
	for id in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", id)
		if String(d.get("kind", "")) == "gather" and String(d.get("requires", {}).get("terrain_tag", "")) == "berries" and not d.get("requires", {}).has("tool_any") and not d.get("outputs", []).is_empty():
			pid = String(id)
			break
	_fill_pack(w, pc, pid)
	var c := Work.check(w, defs, pc, pid)
	return "" if c.why.contains("too full") else "%s with a full pack: %s" % [pid, c.why]


# --- carcass ---------------------------------------------------------------------------------------

func _dead(w: World, kind: String, at: Vector2i):
	var a = Animals.spawn_at(w, defs, kind, at)
	a.alive = false
	a.died = w.time
	a.cause = "wounds"
	return a


func carcasses_rot_by_size() -> String:
	var w := _world(7, false)
	var at := _beside_tag(w, "meadow")
	var rabbit = _dead(w, "rabbit", at)
	var deer = _dead(w, "deer", at + Vector2i(1, 0))
	var wolf = _dead(w, "wolf", at + Vector2i(2, 0))
	var t0 := w.time
	var want := {"rabbit": [2, 4], "deer": [9, 12], "wolf": [17, 19]}
	for h in range(1, 25):
		w.time = t0 + h * Clock.HOUR
		Animals.purge(w, defs)
		for a in [rabbit, deer, wolf]:
			var lo: int = want[a.animal][0]
			var hi: int = want[a.animal][1]
			var there: bool = w.entities.has(a.id)
			if h <= lo and not there:
				return "a %s's carcass gone after %d h" % [a.animal, h]
			if h >= hi and there:
				return "a %s's carcass still lies after %d h" % [a.animal, h]
	return ""


func _kill_beside(w: World, god: String):
	var pc = w.pc_entity()
	var at := _beside_tag(w, "meadow")
	pc.pos = at
	if god != "":
		pc.ai["faith"] = {"g": god, "f": 0}
	var rabbit = Animals.spawn_at(w, defs, "rabbit", at + Vector2i(1, 0))
	Combat._kill(w, defs, pc, rabbit)
	Sim.run(w, defs, 2 * Clock.MINUTE)
	return rabbit


func a_follower_of_the_quiet_buries_the_kill() -> String:
	for god in ["quiet", "green"]:
		var w := _world(7, false)
		var rabbit = _kill_beside(w, god)
		if w.entities.has(rabbit.id):
			return "a follower of %s left the rabbit lying" % god
		var ev := _events(w, "buried_animal")
		if ev.size() != 1 or int(ev[0].who[0]) != w.pc or not bool(ev[0].data.get("at_once", false)) or String(ev[0].data.animal) != "rabbit":
			return "buried_animal: %s" % [ev]
		if _events(w, "hunted").size() != 1:
			return "the kill is hunted as before"
	return ""


func others_leave_it_lying() -> String:
	var w := _world(7, false)
	var rabbit = _kill_beside(w, "anvil")
	if not w.entities.has(rabbit.id) or rabbit.alive:
		return "a follower of the Anvil's kill lies there"
	if not _events(w, "buried_animal").is_empty():
		return "nobody buried it"
	return ""
