extends SceneTree
## 0.55 (speed for a bigger world): what a world costs the engine half, headless, on any build
## that has these calls (so a copy of an older game/ measures the before). Run on a copy of
## game/ whose map is bigger (scripts/make_big_map.py) for the 4x figures.
##   godot --headless --path COPY --script res://tools/bench_world055.gd -- --world WORLD.json [--changes 6]
## Prints: load; the route grid; a terrain change (rock quarried, then a route asked: the grid
## built again, or patched) and a bridge section built; then the screen's idle-frame groundwork
## (AI.prewarm) in its parts (the drink spots, each tag's spot mask, the lists by where people
## stand), each timed with the process's memory, and the call count and worst call.

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var t := Time.get_ticks_usec()
	var r: Dictionary = Store.read_world_file(String(args.get("world", "")), defs)
	var w = r.world
	if w == null:
		print("no world: %s" % r.error)
		quit(1)
		return
	w._defs = defs
	print("MAP %d x %d; LOAD %.0f ms; %d alive; %s" % [w.map.width, w.map.height, _ms(t), w.living_people().size(), _mem()])
	Pathing._grids.clear()
	t = Time.get_ticks_usec()
	Pathing.grid(w.map)
	print("ROUTES %.0f ms; %s" % [_ms(t), _mem()])
	var pc = w.pc_entity()
	var from: Vector2i = pc.pos
	t = Time.get_ticks_usec()
	var to := Vector2i(from.x + 30, from.y + 8)
	for k in 20:
		Pathing.find(w.map, from, to + Vector2i(k, 0))
	print("A ROUTE %.2f ms" % (_ms(t) / 20.0))
	# terrain changes: rock quarried to rubble, each followed by a route
	var rocks := []
	for d in range(1, 120):
		for y in range(from.y - d, from.y + d + 1):
			for x in range(from.x - d, from.x + d + 1):
				if maxi(absi(x - from.x), absi(y - from.y)) != d or rocks.size() >= int(args.get("changes", "6")):
					continue
				var p := Vector2i(x, y)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == "rock" and w.structure_at(p) == null:
					rocks.append(p)
	var times := []
	for p: Vector2i in rocks:
		t = Time.get_ticks_usec()
		Work.work_out(w, defs, p)
		Pathing.find(w.map, from, to)
		times.append(_ms(t))
	print("QUARRY + a route: %s ms (%d rocks); %s; grids kept %d" % [_list(times), rocks.size(), _mem(), Pathing._grids.size()])
	# a bridge section over the nearest water beside walkable ground
	var site := Vector2i(-1, -1)
	for d in range(1, 120):
		if site.x >= 0:
			break
		for y in range(from.y - d, from.y + d + 1):
			for x in range(from.x - d, from.x + d + 1):
				var p := Vector2i(x, y)
				if site.x < 0 and w.map.in_bounds(p) and w.map.terrain_at(p) == "stream" and w.map.walkable(p - Vector2i(1, 0)) and w.structure_at(p) == null:
					site = p
	if site.x >= 0:
		times = []
		for k in 3:
			var at := site + Vector2i(k, 0)
			if w.map.terrain_at(at) != "stream":
				break
			t = Time.get_ticks_usec()
			w.add_structure(defs, "timber_bridge", at, 0.0)["axis"] = "x"
			Pathing.find(w.map, from, to)
			times.append(_ms(t))
		print("BRIDGE section + a route: %s ms; %s" % [_list(times), _mem()])
	# the screen's groundwork, a call at a time as the idle frames make them
	var calls := 0
	var worst := 0.0
	var tot := 0.0
	var by := {}   # phase -> [ms, calls, worst]
	var order := []
	while true:
		var phase := _phase(w)
		var c0 := Time.get_ticks_usec()
		var more: bool = AI.prewarm(w, defs)
		var ms := _ms(c0)
		calls += 1
		tot += ms
		worst = maxf(worst, ms)
		if not by.has(phase):
			by[phase] = [0.0, 0, 0.0]
			order.append(phase)
		by[phase][0] += ms
		by[phase][1] += 1
		by[phase][2] = maxf(by[phase][2], ms)
		if not more:
			break
	var phases := []
	for ph in order:
		phases.append("%s %.0f ms in %d (worst %.1f)" % [ph, by[ph][0], by[ph][1], by[ph][2]])
	print("PREWARM %.0f ms in %d calls (worst %.1f ms); %s" % [tot, calls, worst, _mem()])
	print("  " + "; ".join(phases))
	print("  lists kept %d" % AI._candidates.size())
	quit(0)


func _phase(w) -> String:
	if not AI._drink_spots.has(w.map_id):
		return "drink"
	if w.map.has_method("warm_mask"):   # 0.55: the masks made a band of rows a call
		if not w.map._masks.has("\twalk") or not w.map._mask_rows.is_empty():
			return "masks"
		for tag in AI._gather_tags:
			if not w.map._masks.has(tag):
				return "masks"
		return "lists"
	for tag in AI._gather_tags:
		if w.map.spot_mask(tag).is_empty():
			return "masks"
	return "lists"


func _list(xs: Array) -> String:
	return ", ".join(xs.map(func(x): return "%.0f" % x))


func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0


func _mem() -> String:
	var st := FileAccess.open("/proc/self/status", FileAccess.READ)
	var out := ""
	while st != null and not st.eof_reached():
		var line := st.get_line()
		if line.begins_with("VmRSS:"):
			out = "rss " + line.substr(6).strip_edges()
	return out + ", static %d MB" % (OS.get_static_memory_usage() / 1048576)
