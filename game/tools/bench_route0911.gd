extends SceneTree
## 0.91.1 (four-way walking): what the route searches cost on a world, for a before and after.
## A fixed set of searches on the world's map, the same for any build:
##   build    the route grid built whole (Pathing.build), and the lie of the land read whole
##   short    every living person in the bubble to tiles 2-12 away (an animal's step, a chore)
##   village  every living person in the bubble to tiles 13-60 away (across a village)
##   long     every living person to a tile 61-200 away, a walk's stage (Roads.stage)
## Targets are drawn from a seeded RNG among walkable tiles, so both builds search the same pairs.
## Prints per case: searches, found, mean and worst ms, mean tiles a route, total ms.
##   godot --headless --path game --script res://tools/bench_route0911.gd -- --world /abs/world.json [--reps 2]

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Roads := preload("res://sim/systems/roads.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var file := String(args.get("world", ""))
	if file == "" or not FileAccess.file_exists(file):
		print("no world (--world FILE)")
		quit(1)
		return
	var w = Store.read_world_file(file, defs).world
	w._defs = defs
	var m = w.map
	print("map %d x %d, diagonal mode %d" % [m.width, m.height, Pathing.build(m).diagonal_mode])
	for rep in int(args.get("reps", "1")):
		Pathing._grids.clear()
		var t0 := Time.get_ticks_usec()
		var g := Pathing.grid(m)
		var t1 := Time.get_ticks_usec()
		Roads.lie(m, g)
		var t2 := Time.get_ticks_usec()
		print("build: grid %.1f ms, lie %.1f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
		for c in [["short", 2, 12], ["village", 13, 60], ["long", 61, 200]]:
			_case(w, String(c[0]), int(c[1]), int(c[2]))
	quit(0)


func _case(w, name: String, lo: int, hi: int) -> void:
	var m = w.map
	var rng := RandomNumberGenerator.new()
	rng.seed = 911
	var froms := []
	for e in w.living_people():
		if e.pos != null and e.tier == 1:
			froms.append(e.pos)
	if name == "long":
		froms = []
		for e in w.living_people():
			if e.pos != null:
				froms.append(e.pos)
	var n := 0
	var found := 0
	var tiles := 0
	var total := 0
	var worst := 0
	for from: Vector2i in froms:
		for k in (6 if name != "long" else 2):
			var to := from
			for tries in 40:
				var d := rng.randi_range(lo, hi)
				var a := rng.randf() * TAU
				var p := from + Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
				if m.in_bounds(p) and m.walkable(p):
					to = p
					break
			if to == from:
				continue
			var t0 := Time.get_ticks_usec()
			var path: Array = Roads.stage(m, from, to) if name == "long" else Pathing.find(m, from, to)
			var dt := Time.get_ticks_usec() - t0
			n += 1
			total += dt
			worst = maxi(worst, dt)
			if not path.is_empty():
				found += 1
				tiles += path.size()
	print("%s: %d searches, %d found, mean %.2f ms, worst %.1f ms, %.1f tiles a route, total %.0f ms" % [name, n, found,
			total / 1000.0 / maxf(1, n), worst / 1000.0, float(tiles) / maxf(1, found), total / 1000.0])
