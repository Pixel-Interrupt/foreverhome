extends SceneTree
## 0.62.1 (a trader's road): what a far trader's long way costs, on the player's world. The phone's
## worst frame of a night was one trader's act (690 ms: the whole way to their gate planned at once,
## a full-map search, again for each shut hut on it) and each hour of the road away 190-200 ms (the
## whole way searched again every hour). Three cases, each timed call by call:
##   depart   the trader at the player's home, their stay over, in the bubble: `Far.act` sets off for
##            the gate (the departure), then walks the way stage by stage as the bubble would (the
##            walk's end reached, or broken off every 40 tiles as a meal or a night breaks it)
##   arrive   the trader away (tier 2), from where the export has them, an hour at a time
##            (`Far.hour_away`) to the player's home
##   leave    the same away, from the player's home to their gate
## Prints per case: calls, mean, worst, the hours or stages taken and the tiles walked.
##   godot --headless --path game --script res://tools/bench_route0621.gd -- \
##       --world /abs/world14.json [--reps 2] [--budget-act 250 --budget-hour 120]
## With budgets it exits 1 when a worst call is over its budget (tools/check_route0621.gd uses the
## same cases). Runs on older builds too (no lie of the land there: `prewarm` is only what it was),
## for a before and after.

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const AI := preload("res://sim/systems/ai.gd")
const Far := preload("res://sim/systems/far.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")
const Lazy := preload("res://sim/core/lazy.gd")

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
	var reps := int(args.get("reps", "1"))
	var over := 0
	for rep in reps:
		for c in ["depart", "arrive", "leave"]:
			var r := run_case(file, c)
			if r.is_empty():
				print("%s: no far trader in this world" % c)
				continue
			print("%s: %d calls, mean %.1f ms, worst %.1f ms, first %.1f ms; %d %s, %d tiles walked, %s" % [c, r.calls, r.mean, r.worst, r.first,
					r.steps, "stages" if c == "depart" else "hours", r.tiles, "arrived" if r.arrived else "NOT ARRIVED"])
			var budget := float(args.get("budget-act" if c == "depart" else "budget-hour", "0"))
			if budget > 0.0 and r.worst > budget:
				print("  over budget (%.0f ms)" % budget)
				over += 1
			if budget > 0.0 and not r.arrived:
				over += 1
	quit(1 if over > 0 else 0)


## A world freshly read, its far trader set up for `which`; {} when the world has none.
static func setup(defs_, file: String, which: String) -> Dictionary:
	Pathing._grids.clear()
	var w = Store.read_world_file(file, defs_).world
	w._defs = defs_
	var tr = w.entities.get(int(w.far.get("trader", {}).get("id", -1)))
	if tr == null:
		return {}
	var pc = w.pc_entity()
	var home: String = Far._pc_home(w)
	var t: Dictionary = tr.ai.trader
	var at_home: int = t.stops.find(home)
	if at_home < 0:
		return {}
	var hstore = Far.Raids.store_in(w, Far.Places.area(w, home))
	var hspot: Vector2i = Far.Places.beside(w, defs_, hstore, pc.pos)
	w.time = Clock.day(w.time) * Clock.DAY + 10 * Clock.HOUR   # mid-morning: a day's walking ahead
	tr.action = null
	for n in tr.needs:
		tr.needs[n] = 100.0
	if which == "depart":
		pc.pos = hspot + Vector2i(2, 0) if w.map.walkable(hspot + Vector2i(2, 0)) else hspot
		tr.pos = hspot
		tr.tier = 1
		t.at = at_home
		t.stage = "staying"
		t.until = w.time - 1
		t.erase("waits")
	elif which == "arrive":
		t.at = at_home
		t.stage = "going"
		t.spot = [hspot.x, hspot.y]
		tr.tier = 2
		tr.t2 = {"activity": "travel"}
	else:
		var gate: Vector2i = Far.gate_pos(w, defs_, String(t.gate))
		tr.pos = hspot
		t.at = t.stops.size()
		t.stage = "leaving"
		t.spot = [gate.x, gate.y]
		tr.tier = 2
		tr.t2 = {"activity": "travel"}
		pc.pos = Vector2i(0, 0) if w.map.walkable(Vector2i(0, 0)) else w.map.spawn   # out of the way
	return {"world": w, "trader": tr}


## The case run through: {calls, mean, worst, first, steps, tiles, arrived}.
static func run_case(file: String, which: String) -> Dictionary:
	var defs_ := Defs.new()
	defs_.load_dir("res://data")
	var s := setup(defs_, file, which)
	if s.is_empty():
		return {}
	var w = s.world
	var tr = s.trader
	# the screen does the map's groundwork in idle frames before play (AI.prewarm)
	# and every script is loaded at boot (Lazy.warm), and the doors' answers have been asked before
	Lazy.warm()
	Pathing.grid(w.map)
	while AI.prewarm(w, defs_):
		pass
	var near: Vector2i = tr.pos
	for d in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, 0), Vector2i(0, -4)]:
		if w.map.walkable(tr.pos + d):
			near = tr.pos + d
			break
	Lazy.l("res://sim/systems/doors.gd").route(w, defs_, tr, tr.pos, near)
	var times := []
	var tiles := 0
	var arrived := false
	var steps := 0
	if which == "depart":
		var from: Vector2i = tr.pos
		var t0 := Time.get_ticks_usec()
		Far.act(w, defs_, tr)
		times.append((Time.get_ticks_usec() - t0) / 1000.0)
		var goal := Vector2i(int(tr.ai.trader.spot[0]), int(tr.ai.trader.spot[1]))
		while steps < 200:
			if tr.action == null or tr.action.get("type", "") != "walk" or tr.action.path.is_empty():
				break
			steps += 1
			# walk the stage, broken off every 40 tiles (a meal, a night: the walk_to comes again)
			var path: Array = tr.action.path
			var k := mini(40, path.size())
			var last = path[k - 1]
			tr.pos = Vector2i(int(last[0]), int(last[1]))
			tiles += k
			tr.action = null
			if (Vector2(goal) - Vector2(tr.pos)).length() <= Far.NEAR:
				arrived = true
				break
			t0 = Time.get_ticks_usec()
			Far.act(w, defs_, tr)
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
		tiles = tiles if from != tr.pos else 0
	else:
		while steps < 200:
			for n in tr.needs:
				tr.needs[n] = 100.0
			var was: Vector2i = tr.pos
			var t0 := Time.get_ticks_usec()
			Far.hour_away(w, defs_, tr)
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
			steps += 1
			tiles += maxi(absi(tr.pos.x - was.x), absi(tr.pos.y - was.y))
			var st: String = tr.ai.trader.stage
			if (which == "arrive" and st == "staying") or (which == "leave" and st == "gone"):
				arrived = true
				break
	var tot := 0.0
	var worst := 0.0
	for t in times:
		tot += t
		worst = maxf(worst, t)
	return {"calls": times.size(), "mean": tot / maxf(1, times.size()), "worst": worst, "first": times[0] if not times.is_empty() else 0.0,
			"steps": steps, "tiles": tiles, "arrived": arrived}
