extends RefCounted
## 0.47: the walk the speed work is measured and proved on (tools/bench_snap047.gd,
## tools/check_snap047.gd): a world (the player's day-6132 export with Garrick at the homestead,
## or a fresh one), a fixed route walked with the d-pad's one-tile `walk_dir` steps as the
## screen issues them (the next step when the last has landed), a tick at a time.

const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Needs := preload("res://sim/systems/needs.gd")

const EXPORT := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"
const HOMESTEAD := Vector2i(45, 123)

## Waypoints: round the homestead and out along the east road (loop); to Brackenford and back.
const ROUTES := {
	"loop": [Vector2i(45, 123), Vector2i(52, 133), Vector2i(60, 126), Vector2i(75, 124), Vector2i(105, 127),
			Vector2i(75, 124), Vector2i(58, 119), Vector2i(45, 123)],
	"brackenford": [Vector2i(45, 123), Vector2i(60, 126), Vector2i(75, 124), Vector2i(150, 127), Vector2i(200, 122),
			Vector2i(150, 127), Vector2i(75, 124), Vector2i(60, 126), Vector2i(45, 123)],
	"home": [Vector2i(45, 123), Vector2i(52, 133), Vector2i(58, 119), Vector2i(45, 123)],
}


static func has_export() -> bool:
	return FileAccess.file_exists(EXPORT)


## "playtest" (null without the export) or "fresh" (founded on `seed`). 0.72.1: `stay` leaves the
## player of a world file where the save has them (the "here" route walks round that spot).
static func world(defs, which: String, seed := 5, stay := false):
	var w
	if which == "playtest" or which.ends_with(".json"):   # 0.52 (mapsize052): or any world file, the player set down at the homestead likewise
		if which == "playtest" and not has_export():
			return null
		var r: Dictionary = Store.read_world_file(EXPORT if which == "playtest" else which, defs)
		if r.world == null:
			return null
		w = r.world
		w._defs = defs
		var pc = w.pc_entity()
		if not stay:
			pc.pos = HOMESTEAD
		pc.action = null
	else:
		w = World.new()
		w.found(defs, seed, "2026-11-19T00:00:00Z")
	return w


## The tiles of a route, from the first waypoint, by the shortest four-way way between each
## pair (the pad is four-way). Begins where the player stands.
static func route(w, name: String) -> Array:
	var at: Vector2i = w.pc_entity().pos
	var pts: Array = ROUTES[name] if name != "here" else _here(w, at)
	var out: Array = []
	for p in pts:
		out.append_array(_bfs(w.map, at, p))
		at = p
	return out


## 0.72.1: the phone driver's pattern round where the player stands (a 12-tile square, 40 tiles
## out and back, 30 down and back, a 25-tile square), each corner the nearest walkable tile.
const HERE := [Vector2i(12, 0), Vector2i(12, 12), Vector2i(0, 12), Vector2i(0, 0), Vector2i(40, 0), Vector2i(0, 0),
		Vector2i(0, 30), Vector2i(0, 0), Vector2i(0, -25), Vector2i(25, -25), Vector2i(25, 0), Vector2i(0, 0)]

static func _here(w, at: Vector2i) -> Array:
	var out := []
	for d in HERE:
		var best: Vector2i = at
		var bd := 1 << 30
		for r in range(0, 8):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var p: Vector2i = at + d + Vector2i(dx, dy)
					if maxi(absi(dx), absi(dy)) == r and w.map.walkable(p) and absi(dx) + absi(dy) < bd:
						bd = absi(dx) + absi(dy)
						best = p
			if bd < 1 << 30:
				break
		out.append(best)
	return out


static func _bfs(map, from: Vector2i, to: Vector2i) -> Array:
	if from == to:
		return []
	var prev := {from: from}
	var q := [from]
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		if c == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not prev.has(n) and map.walkable(n):
				prev[n] = c
				q.append(n)
	if not prev.has(to):
		return []
	var path := []
	var c: Vector2i = to
	while c != from:
		path.push_front(c)
		c = prev[c]
	return path


## Walks `route` for `ticks` ticks (a tick a frame, the screen's way; `skip_idle` when the player
## stands, as the screen's clock does). With `timed`, returns {ticks: [usec each], minute_us,
## minutes, steps}. The route repeats from where it began.
## 0.72.1: `split`, each step taken a part at a time (Sim.step_some with no budget: one part a
## call, as a frame with no room would take it), the walk otherwise the same: the same world as
## unsplit, if where frames break changes nothing.
static func walk(w, defs, route: Array, ticks: int, timed := false, split := false) -> Dictionary:
	var out := {"ticks": [], "begins": [], "minute_us": 0, "minutes": 0, "steps": 0, "at": 0, "t0": w.time}   # (0.55: each step's begin timed alone, the part the screen can't slice)
	var i := 0
	var last: Vector2i = w.pc_entity().pos
	for k in ticks:
		var pc = w.pc_entity()
		if pc.pos != last:
			out.steps += 1
			last = pc.pos
		if not route.is_empty() and pc.alive and pc.pos == route[i % route.size()]:
			i += 1
		var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
		if pc.alive and not route.is_empty() and (pc.action == null or (dir_walk and pc.action.path.is_empty())):
			var next: Vector2i = route[i % route.size()]
			var d: Vector2i = next - pc.pos
			if absi(d.x) + absi(d.y) != 1:
				var way := _bfs(w.map, pc.pos, next)   # put off the route (a fight, a collapse): back to it
				d = (way[0] - pc.pos) if not way.is_empty() else Vector2i(1, 0)
			Commands.apply(w, defs, {"type": "walk_dir", "dx": d.x, "dy": d.y})
		var before: Dictionary = Sim.PROF.duplicate() if Sim.profiling else {}
		var t0 := Time.get_ticks_usec() if timed else 0
		var minute: bool = (w.time + Sim.TICK) % Needs.EVERY == 0
		var st = Sim.step_begin(w, defs)   # (Sim.step, its two halves)
		var t_begin := Time.get_ticks_usec() - t0 if timed else 0
		if split:
			var sim_script: Object = load("res://sim/sim.gd")   # (as an Object: older builds' step_some has no frame_usec)
			while not sim_script.call("step_some", w, defs, st, 0, 1):
				out.parts = int(out.get("parts", 0)) + 1
		else:
			Sim.step_some(w, defs, st)
		if timed:
			var us := Time.get_ticks_usec() - t0
			out.begins.append(t_begin)
			if Sim.profiling and us > 100000:   # a slow tick: its costliest parts
				var parts := []
				for key in Sim.PROF:
					var dt: int = int(Sim.PROF[key]) - int(before.get(key, 0))
					if dt > 5000:
						parts.append([dt, key])
				parts.sort()
				parts.reverse()
				var words := PackedStringArray()
				for pp in parts.slice(0, 8):
					words.append("%s %.0f" % [pp[1], pp[0] / 1000.0])
				print("SLOW tick #%d (%02d:%02d) %.0f ms: %s" % [k, w.time % 86400 / 3600, w.time % 3600 / 60, us / 1000.0, ", ".join(words)])
			out.ticks.append(us)
			if minute:
				out.minute_us += us
				out.minutes += 1
	out.at = i % maxi(1, route.size())
	return out


## The sha256 of the world's saved form (less the save time). Quantizes the world, as a save does.
static func digest(w, defs) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "x")
	d.erase("saved_at_utc")
	return Codec.to_json(d).sha256_text()


static func census(w) -> String:
	var t1 := 0
	var t2 := 0
	var t3 := 0
	for e in w.living_people():
		if e.kind == "person" and e.alive:
			if e.tier == 1: t1 += 1
			elif e.tier == 2: t2 += 1
			else: t3 += 1   # 0.49: far, a day at a time
	return "day %d, %d alive (%d in the bubble, %d away, %d far)" % [w.time / 86400, t1 + t2 + t3, t1, t2, t3]


## 0.72.1: walks `route` for `frames` frames of the screen at 60 a second, a tick of game time a
## frame (the design's rate), the way view/main.gd runs them: a step begun and its turns taken a
## slice at a time (`slice` usec; `behind` usec while more than 60 ticks are owed), the pad's next
## step asked for only when no step is under way. With `defer`, a long turn or a step's start is
## left for the next frame as main does (Sim.step_some's frame_usec, its est_*). Returns
## {frames: [usec of simulation each frame], behind: ticks owed at the end, steps}.
static func walk_frames(w, defs, route: Array, frames: int, slice: int, behind: int, defer: bool) -> Dictionary:
	var out := {"frames": [], "behind": 0, "steps": 0, "at": 0}
	var i := 0
	var last: Vector2i = w.pc_entity().pos
	var run_to: int = w.time
	var step = null
	var est_min := 0
	var est_hour := 0
	var sim_script: Object = load("res://sim/sim.gd")   # (as an Object: older builds' step_some has no frame_usec)
	for f in frames:
		var pc = w.pc_entity()
		if pc.pos != last:
			out.steps += 1
			last = pc.pos
		if not route.is_empty() and pc.alive and pc.pos == route[i % route.size()]:
			i += 1
		var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
		if step == null and pc.alive and not route.is_empty() and (pc.action == null or (dir_walk and pc.action.path.is_empty())):
			var next: Vector2i = route[i % route.size()]
			var d: Vector2i = next - pc.pos
			if absi(d.x) + absi(d.y) != 1:
				var way := _bfs(w.map, pc.pos, next)
				d = (way[0] - pc.pos) if not way.is_empty() else Vector2i(1, 0)
			Commands.apply(w, defs, {"type": "walk_dir", "dx": d.x, "dy": d.y})
		run_to = mini(maxi(run_to, w.time) + Sim.TICK, w.time + 120 * Sim.TICK)
		if Sim.profiling:
			Sim.PROF.clear()
		var t0 := Time.get_ticks_usec()
		var sl: int = behind if run_to - w.time > 60 * Sim.TICK else slice
		while true:
			if step != null:
				var left: int = maxi(0, sl - (Time.get_ticks_usec() - t0))
				var whole: bool = sim_script.call("step_some", w, defs, step, left, sl) if defer else Sim.step_some(w, defs, step, left)   # (call: older builds' step_some has no frame_usec)
				if not whole:
					break
				step = null
			if w.time >= run_to:
				break
			if Time.get_ticks_usec() - t0 >= sl:
				break
			Sim.skip_idle(w, run_to)
			var nt: int = w.time + Sim.TICK
			var est: int = est_hour if nt % 3600 == 0 else (est_min if nt % 60 == 0 else 0)
			var used := Time.get_ticks_usec() - t0
			if defer and used >= 1000 and used + est > sl:
				break
			var tb := Time.get_ticks_usec()
			step = Sim.step_begin(w, defs)
			if nt % 3600 == 0:
				est_hour = (est_hour + Time.get_ticks_usec() - tb) / 2
			elif nt % 60 == 0:
				est_min = (est_min + Time.get_ticks_usec() - tb) / 2
		var us := Time.get_ticks_usec() - t0
		out.frames.append(us)
		if Sim.profiling and us > 16000:   # a frame over a refresh: what was in it
			var parts: Array = Sim.PROF.keys()
			parts.sort_custom(func(a, b): return int(Sim.PROF[a]) > int(Sim.PROF[b]))
			var words := PackedStringArray()
			for k in parts.slice(0, 5):
				words.append("%s %.1f" % [k, int(Sim.PROF[k]) / 1000.0])
			print("SLOW frame #%d (%02d:%02d) %.1f ms: %s" % [f, w.time % 86400 / 3600, w.time % 3600 / 60, us / 1000.0, ", ".join(words)])
	if step != null:
		Sim.step_some(w, defs, step)
	out.behind = (run_to - w.time) / Sim.TICK
	while w.time < run_to:   # 0.72.1: the ticks still owed, run (the digest is then of the same game time however far behind it ended)
		Sim.step(w, defs)
	out.at = i % maxi(1, route.size())
	return out
