extends SceneTree
## 0.50.3 (playtest: "Rabbits and deer teleport... slow them down and make the movement smoother";
## then "make sure 'no teleporting' applies to all animals"): every animal in the bubble, of every
## kind in data/animals, goes at most one tile a simulation step, whatever it is doing (wandering,
## bolting from a walker, prowling, a fight, following its people, a feral one lured or going back
## to its ground, a companion at heel, a bought or tamed one led home); the risen dead the same;
## prey goes about at a believable pace (no more tiles a minute than its roam_seconds give); a
## step's start is kept for the map to draw it (`ai.step_from`, `step_at`, `step_pace`); a tamed
## animal is not set down beside its tamer but walks over; nothing spawns in the player's view.
##   godot --headless --path game --script res://tools/check_animals0503.gd
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_animals0503.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Commands := preload("res://sim/core/commands.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	every_kind_steps_a_tile_at_a_time()
	a_tamed_animal_walks_over()
	penned_animals_mostly_stand()
	nothing_spawns_in_view()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _world(seed_n: int) -> World:
	var w := World.new()
	w.found(defs, seed_n, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


## A walkable open tile near `at` (no structure), searching outward.
func _open_near(w, at: Vector2i, r0 := 3) -> Vector2i:
	for r in range(r0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = at + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
					return p
	return at


func _all_kinds_around(w, pc) -> Dictionary:
	var made := {}   # kind -> [ids]
	var home := String(Livestock.place_of(w, pc)) if false else "homestead"
	var i := 0
	for kind in defs.ids("animals"):
		var d: Dictionary = defs.get_def("animals", kind)
		for n in 2:
			i += 1
			var spot := _open_near(w, pc.pos + Vector2i((i * 5) % 17 - 8, (i * 7) % 15 - 7), 2)
			var a = Animals.spawn_at(w, defs, kind, spot)
			if d.has("livestock"):
				if n == 0:
					a.owner = int(w.place_ids[home])   # kept: wanders at home, follows its people
				else:
					a.owner = -1                         # a feral one (Feral.ai_tick), its ground a way off
					a.ai["range"] = [spot.x + 14, spot.y]
					a.ai["herd"] = a.id
					a.name = "Feral " + String(d.label).to_lower()
				a.persistent = true
			made[kind] = made.get(kind, []) + [a.id]
	return made


func every_kind_steps_a_tile_at_a_time() -> void:
	var w := _world(7)
	w.time += 30 * Clock.DAY   # (late spring: the rabbits' and boars' season too; spawn_at ignores seasons)
	var pc = w.pc_entity()
	var made := _all_kinds_around(w, pc)
	# a companion at heel (the dog), led a way off; a hungry wolf; the player walking about,
	# carrying hay (a feral goat's lure) so prey bolts, ferals come over and the herd follows
	var dog = w.entities[made["dog"][0]]
	Inventory.add(pc.inventory, "dried_meat", 10)
	w.ledger_change("dried_meat", 10)
	for k in 4:
		dog.pos = _open_near(w, pc.pos + Vector2i(2, 0), 1)
		Commands.apply(w, defs, {"type": "toss_food", "target": dog.id})
		w.time += Companion.FEED_REST
	dog.pos = _open_near(w, pc.pos + Vector2i(9, 3), 1)
	if defs.has("items", "hay"):
		Inventory.add(pc.inventory, "hay", 4)
		w.ledger_change("hay", 4)
	for id in made.get("wolf", []):
		w.entities[id].needs["food"] = 5.0
	# a thrall at its master's heel: one of the risen dead moves the same way
	var thrall = null
	for o in w.living_people():
		if o.id != pc.id and o.tier == 1:
			thrall = o
			break
	if thrall != null:
		thrall.ai["undead"] = {"master": pc.id, "spell": "raise_thrall"}
		w.bonds.append({"id": w.new_id(), "type": "thrall", "a": thrall.id, "b": pc.id, "since": w.time, "state": {}})
		w.touch_bonds()
		thrall.action = null
		thrall.pos = _open_near(w, pc.pos + Vector2i(-8, 2), 1)
	var last := {}
	var moved := {}       # kind -> tiles moved
	var worst := {}       # kind -> the biggest step seen
	var per_minute := {}  # id -> [minute, tiles out of a fight]
	var too_fast := []
	var drawn_ok := true
	var legs := [Vector2i(14, 0), Vector2i(0, 10), Vector2i(-14, 0), Vector2i(0, -10)]
	var leg := 0
	var t_end: int = w.time + 3 * Clock.HOUR
	while w.time < t_end:
		if pc.action == null or pc.action.type != "walk":
			var to: Vector2i = _open_near(w, pc.pos + legs[leg % legs.size()], 0)
			leg += 1
			Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y})
		Sim.step(w, defs)
		for id in w.entity_ids():
			var e = w.entities[id]
			var watched: bool = e.kind == "animal" or (thrall != null and id == thrall.id)
			if not watched or not e.alive or e.pos == null or e.tier != 1:
				last.erase(id)
				continue
			var key: String = e.animal if e.kind == "animal" else "risen"
			if last.has(id):
				var dd: int = Combat.dist(last[id], e.pos)
				worst[key] = maxi(int(worst.get(key, 0)), dd)
				moved[key] = int(moved.get(key, 0)) + dd
				if dd == 1 and e.combat.is_empty() and e.kind == "animal":
					var m: int = w.time / 60
					var pm: Array = per_minute.get(id, [m, 0])
					if int(pm[0]) != m:
						pm = [m, 0]
					pm[1] = int(pm[1]) + 1
					per_minute[id] = pm
					var d: Dictionary = defs.get_def("animals", e.animal)
					if int(pm[1]) > Animals.tiles_a_minute(d):
						too_fast.append("%s %d tiles in a minute" % [e.animal, pm[1]])
				if dd == 1 and not e.ai.has("step_from"):
					drawn_ok = false
			last[id] = e.pos
	var bad := []
	for k in worst:
		if int(worst[k]) > 1:
			bad.append("%s %d" % [k, worst[k]])
	check("no animal (nor the risen dead) moves more than one tile a step", bad.is_empty(), str(bad))
	var still := []
	for kind in defs.ids("animals"):
		if int(moved.get(kind, 0)) == 0:
			still.append(kind)
	if thrall != null and int(moved.get("risen", 0)) == 0:
		still.append("risen")
	check("every kind in data/animals was seen moving (so the check means something)", still.is_empty(), "never moved: %s (moved %s)" % [still, moved])
	check("out of a fight none goes more tiles a minute than its pace going about", too_fast.is_empty(), str(too_fast.slice(0, 5)))
	check("every step keeps where it came from, for the map to draw it", drawn_ok)
	var rabbit: Dictionary = defs.get_def("animals", "rabbit")
	var deer: Dictionary = defs.get_def("animals", "deer")
	check("prey goes about at a believable pace: a rabbit and a deer two tiles a minute (the player walks one)",
			Animals.tiles_a_minute(rabbit) == 2 and Animals.tiles_a_minute(deer) == 2, "%d, %d" % [Animals.tiles_a_minute(rabbit), Animals.tiles_a_minute(deer)])
	check("in a fight they keep their old pace (walk_seconds): no easier escape",
			float(rabbit.walk_seconds) == 12.0 and float(deer.walk_seconds) == 15.0)


func a_tamed_animal_walks_over() -> void:
	var w := _world(7)
	var pc = w.pc_entity()
	pc.pos = _open_near(w, pc.pos + Vector2i(0, 30), 0)   # out of the home's area: it has a way to walk after them
	var spot := _open_near(w, pc.pos + Vector2i(5, 0), 0)
	var goat = Animals.spawn_at(w, defs, "goat", spot)
	goat.owner = -1   # nobody's: keeperless
	goat.persistent = true
	var won := false
	for i in 200:
		if Livestock.tame(w, defs, pc, goat):
			won = true
			break
	check("a keeperless goat can be tamed", won)
	if not won:
		return
	check("won, it isn't set down beside the tamer", goat.pos == spot, "%s -> %s" % [spot, goat.pos])
	check("it is led by them", int(goat.ai.get("led", -1)) == pc.id, str(goat.ai))
	var last: Vector2i = goat.pos
	var worst := 0
	for i in 12 * 10:
		Sim.step(w, defs)
		worst = maxi(worst, Combat.dist(last, goat.pos))
		last = goat.pos
	check("it walks over a tile at a time", worst <= 1, "a step of %d" % worst)
	check("and comes to the tamer", Combat.dist(goat.pos, pc.pos) <= 1, "%d tiles off" % Combat.dist(goat.pos, pc.pos))


## Playtest: "the hens and goats are kind of manic. once they're in their pen they should move a lot
## slower... or maybe not a LOT slower but less often": a single step now and then, glided slowly.
func penned_animals_mostly_stand() -> void:
	var w := _world(7)
	var pc = w.pc_entity()
	var pen = null
	for st in w.structures:
		if Livestock.is_pen(defs, st):
			pen = st
			break
	check("a pen on the map to test with", pen != null)
	if pen == null:
		return
	var at := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
	pc.pos = _open_near(w, at + Vector2i(0, 6), 0)
	var owner_place := String(w.map.place_at(at).get("id", "homestead"))
	var animals := []
	for kind in ["hen", "goat"]:
		var a = Animals.spawn_at(w, defs, kind, at)
		a.owner = int(w.place_ids.get(owner_place, w.place_ids["homestead"]))
		a.persistent = true
		a.needs["food"] = 100.0
		animals.append(a)
	var tiles := {}
	var worst := 0
	var slow_glide := true
	var last := {}
	for a in animals:
		last[a.id] = a.pos
	var t_end: int = w.time + Clock.HOUR
	while w.time < t_end:
		Sim.step(w, defs)
		for a in animals:
			if a.tier != 1 or Livestock.pen_at(w, defs, a.pos) == null:
				continue
			var dd: int = Combat.dist(last[a.id], a.pos)
			worst = maxi(worst, dd)
			tiles[a.animal] = int(tiles.get(a.animal, 0)) + dd
			if dd == 1 and int(a.ai.get("step_pace", 0)) < int(1.5 * float(defs.get_def("animals", a.animal).walk_seconds)) - Sim.TICK:
				slow_glide = false
			last[a.id] = a.pos
	check("penned, a hen and a goat take single steps", worst <= 1, "a step of %d" % worst)
	check("over an hour a penned hen moves no more than about 15 tiles (a step in 4-8 minutes)", int(tiles.get("hen", 0)) <= 15 and int(tiles.get("goat", 0)) <= 18,
			str(tiles))
	check("and it does move now and then", int(tiles.get("hen", 0)) + int(tiles.get("goat", 0)) > 0, str(tiles))
	check("each step is an unhurried glide (1.5 x its walk a tile)", slow_glide)


func nothing_spawns_in_view() -> void:
	var w := _world(11)
	var pc = w.pc_entity()
	var near := 0
	var made := 0
	for i in 200:
		for kind in ["rabbit", "deer", "wolf", "boar", "dog"]:
			for a in Animals.spawn_pack(w, defs, kind):
				made += 1
				if absi(a.pos.x - pc.pos.x) < Animals.UNSEEN_DX - 3 and absi(a.pos.y - pc.pos.y) < Animals.UNSEEN_DY - 3:
					near += 1
				Animals.remove(w, a)
	check("animals come into the world out of the player's view", made > 20 and near == 0, "%d of %d in view" % [near, made])
