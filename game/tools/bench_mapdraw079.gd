extends SceneTree
## 0.79 (perf079): what the map's frame costs, part by part, on this thread's processor time
## (steady on a shared machine where the wall clock is not). main.tscn on a world dir, time
## standing still; then MapView.refresh and MapFx's drawing called over and over, and the
## per-sprite helpers called for everyone the map shows, each timed on its own.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_mapdraw079.gd -- --world-dir DIR --no-title [--reps 200]

const Args := preload("res://tools/args.gd")
const Movement := preload("res://sim/systems/movement.gd")

var m
var n := 0
var done := false


static func cpu_ns() -> int:
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	return int(f.get_line().split(" ")[0]) if f != null else 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _time(label: String, reps: int, f: Callable) -> void:
	var c0 := cpu_ns()
	for i in reps:
		f.call()
	var dt := cpu_ns() - c0
	print("  %-28s %9.1f us a call (cpu)" % [label, dt / 1000.0 / reps])


func _process(_delta: float) -> bool:
	n += 1
	if done or m.world == null or m.hud == null or m._booting:
		return false
	if m._warming and n < 3000 or n < 60:
		return false
	done = true
	var reps := int(Args.parse().get("reps", "200"))
	var mv = m.map_view
	var w = m.world
	var shown := []
	for row in mv._sprite_list:
		if row[2]:
			shown.append(w.entities[row[0]])
	var people := shown.filter(func(e): return e.kind == "person")
	print("MAPDRAW %d rows, %d shown (%d people)" % [mv._sprite_list.size(), shown.size(), people.size()])
	if Args.parse().has("swap"):   # 0.79: the pieces of a prepared redraw taken in, each timed (wall clock: the renderer's side counts)
		_swap(mv)
		return false
	if not Args.parse().has("walk"):
		_time("draw_built", 5, func(): mv.draw_built())   # 0.79: the whole redraw of what is built (a walk's spikes)
		print("  (built children %d)" % mv._built.get_child_count())
	if Args.parse().has("walk"):   # 0.79: the player walked a tile every 6 frames (--walk frames, --to x,y: along a route), frame by real frame (the camera follows, frees happen), each whole frame timed; the slowest listed by part
		_walk(mv, w, int(Args.parse().get("walk", "240")), String(Args.parse().get("to", "")))
		return false
	_time("refresh", reps, func(): mv.refresh())
	_time("fx _process", reps, func(): mv._fx._process(0.016))
	var now := Time.get_ticks_msec()
	var spr: Sprite2D = mv._people[shown[0].id]
	_time("_in_sight", reps * 10, func(): mv._in_sight())
	_time("refresh_flags", reps, func(): mv.refresh_flags())
	_time("_step_arrows", reps, func(): mv._step_arrows())
	_time("_refresh_spent", reps, func(): mv._refresh_spent())
	_time("_refresh_paths", reps, func(): mv._refresh_paths())
	_time("_refresh_home_line", reps, func(): mv._refresh_home_line())
	_time("_built_signature", reps, func(): mv._built_signature())
	_time("paint_more", reps, func(): mv.paint_more())
	_time("_drawn_count", reps, func(): mv._drawn_count())
	_time("_intent_floaters", reps, func(): mv._intent_floaters())
	_time("_layout_labels+clip", reps, func(): mv._clip_names())
	_time("intents: bare loop", reps, func():
		for id in mv._people:
			var e = w.entities[id]
			if e.kind == "animal":
				continue)
	_time("intents: animal test", reps, func():
		for id in mv._people:
			var e = w.entities[id]
			if e.kind == "animal":
				if e.alive and e.tier == 1 and e.ai.has("asleep") and mv._people[id].visible:
					pass
				continue)
	var census := {"sleep": 0, "t1": 0, "far": 0, "dead": 0, "anim": 0}
	for id in mv._people:
		var e = w.entities[id]
		if e.kind == "animal":
			census.anim += 1
		elif not e.alive:
			census.dead += 1
		elif e.action != null and e.action.type == "sleep":
			census.sleep += 1
		elif e.tier == 1:
			census.t1 += 1
		else:
			census.far += 1
	print("  intents census %s" % [census])
	var per := reps * 5
	_time("each shown: step_fraction", per, func():
		for e in shown:
			Movement.step_fraction(w, m.defs, e))
	_time("each shown: _screen_at", per, func():
		for e in shown:
			mv._screen_at(e, 0.0))
	_time("each shown: facing", per, func():
		for e in shown:
			mv.facing(e))
	_time("each shown: _tint", per, func():
		for e in shown:
			mv._tint(e, now))
	_time("each shown: _step_life", per, func():
		for e in shown:
			mv._step_life(mv._people[e.id], e, now, false, 0.0))
	_time("each shown: _tent_door", per, func():
		for e in people:
			mv._tent_door(mv._people[e.id], e))
	_time("each shown: name_colour", per, func():
		for e in shown:
			mv.name_colour(e))
	_time("each shown: animal_step", per, func():
		for e in shown:
			if e.kind == "animal":
				mv.animal_step(e))
	_time("each shown: _dress_sprite", per, func():
		for e in people:
			mv._dress_sprite(mv._people[e.id], e))
	_time("each person: _doing_words", per, func():
		for e in people:
			mv._doing_words(e))
	_time("each shown: has/get meta", per, func():
		for e in shown:
			var s: Sprite2D = mv._people[e.id]
			if s.has_meta("base"):
				s.get_meta("base"))
	_time("each shown: get_node_or_null", per, func():
		for e in people:
			mv._people[e.id].get_node_or_null("TentFront"))
	quit(0)
	return true


func _walk(mv, w, frames: int, to_s: String) -> void:
	var Prof = preload("res://sim/core/prof.gd")
	var Pathing = preload("res://sim/systems/pathing.gd")
	var pc = w.pc_entity()
	var tv := to_s.split(",")
	var to: Vector2i = Vector2i(int(tv[0]), int(tv[1])) if tv.size() == 2 else pc.pos + Vector2i(80, 0)
	while not w.map.walkable(to) and to.x > pc.pos.x:
		to.x -= 1
	var path: Array = Pathing.find(w.map, pc.pos, to)
	print("WALK from %s to %s: %d tiles" % [pc.pos, to, path.size()])
	Prof.on = true
	var rows := []
	var total := 0
	var map_total := 0
	var last := cpu_ns()
	var before: Dictionary = Prof.acc.duplicate()
	for k in frames:
		if k % 6 == 0 and not path.is_empty():
			pc.pos = Vector2i(path[0])
			path.remove_at(0)
		await process_frame   # (main's own frame refreshes the map, and the frees of the last happen)
		var now := cpu_ns()
		var dt := now - last
		last = now
		total += dt
		var parts := {}
		var mapus := 0
		for key in Prof.acc:
			var d := int(Prof.acc[key]) - int(before.get(key, 0))
			if d > 0:
				parts[key] = d
				if String(key).begins_with("map "):
					mapus += d
		before = Prof.acc.duplicate()
		map_total += mapus
		rows.append([mapus, k, parts, pc.pos, dt])
	rows.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	print("WALK %d frames: frame cpu mean %.2f ms; the map's parts: mean %.2f ms, p50 %.2f, p95 %.2f, worst %.2f, over 15 ms %d" % [frames, total / 1e6 / frames, map_total / 1e3 / frames,
			int(rows[frames / 2][0]) / 1e3, int(rows[frames / 20][0]) / 1e3, int(rows[0][0]) / 1e3, rows.filter(func(r): return int(r[0]) > 15000).size()])
	for r in rows.slice(0, 8):
		var ks: Array = r[2].keys()
		ks.sort_custom(func(a, b): return int(r[2][a]) > int(r[2][b]))
		print("  frame %d at %s: map %.2f ms (frame %.1f): %s" % [r[1], r[3], int(r[0]) / 1e3, int(r[4]) / 1e6, ", ".join(ks.slice(0, 10).map(func(x): return "%s %.1f" % [x, int(r[2][x]) / 1000.0]))])
	quit(0)


func _swap(mv) -> void:
	var rect: Rect2i = mv._view_tiles().grow(mv.BUILT_AHEAD)
	for r in 3:
		var t0 := Time.get_ticks_usec()
		var node := Node2D.new()
		node.visible = false
		mv.add_child(node)
		var st: Dictionary = mv._built_begin(node, rect)
		mv._built_part(st, 1 << 30)
		var t1 := Time.get_ticks_usec()
		node.visible = true
		var t2 := Time.get_ticks_usec()
		node.visible = false
		var t3 := Time.get_ticks_usec()
		node.position = Vector2(1e7, 0)
		node.visible = true
		var t4 := Time.get_ticks_usec()
		node.position = Vector2.ZERO
		var t5 := Time.get_ticks_usec()
		node.position = Vector2(1e7, 0)
		var t6 := Time.get_ticks_usec()
		await process_frame
		var t7 := Time.get_ticks_usec()
		await process_frame
		var t8 := Time.get_ticks_usec()
		for c in node.get_children():
			c.free()
		var t9 := Time.get_ticks_usec()
		node.free()
		print("SWAP %d nodes: build %.1f ms, show %.1f, hide %.1f, show far %.1f, move in %.1f, move out %.1f, frame %.1f, frame %.1f, free %.1f" % [st.i, (t1 - t0) / 1e3, (t2 - t1) / 1e3,
				(t3 - t2) / 1e3, (t4 - t3) / 1e3, (t5 - t4) / 1e3, (t6 - t5) / 1e3, (t7 - t6) / 1e3, (t8 - t7) / 1e3, (t9 - t8) / 1e3])
		await process_frame
	quit(0)
