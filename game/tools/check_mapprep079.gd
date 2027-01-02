extends SceneTree
## 0.79 (perf079): the redraw of what is built made ahead while walking (MapView `_prep_step`)
## is what a whole redraw makes. main.tscn on a world dir, time standing still; the player is
## walked along a route a tile every 6 frames (twice the pad's pace). Each time a prepared
## redraw is taken in, its nodes are compared, one by one and in order, with a whole redraw of
## the same rect made there and then (`_built_begin` + `_built_part`: draw_built's own code):
## the kind of node, texture, place, colour, scale, a light's reach and colour; and its lights'
## lists. Also: the view never reached the drawn rect's edge (no whole redraw at the edge was
## needed while walking), and a prepared redraw is dropped when a structure is added mid-way.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/check_mapprep079.gd -- --world-dir DIR --no-title [--to x,y] [--frames 600]
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Args := preload("res://tools/args.gd")
const Pathing := preload("res://sim/systems/pathing.gd")

var m
var n := 0
var started := false
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if started or m.world == null or m.hud == null or m._booting or (m._warming and n < 3000) or n < 60:
		return false
	started = true
	_run()
	return false


static func _form(node: Node) -> Array:
	var out := []
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Sprite2D:
			out.append(["S", c.texture.get_instance_id() if c.texture != null else 0, c.position, c.modulate, c.scale, c.centered])
		elif c is PointLight2D:
			out.append(["L", c.texture_scale, c.position, c.color])
		else:
			out.append(["?", c.get_class()])
	return out


static func _lights_form(lights: Array) -> Array:
	return lights.map(func(p): return [p[0].id, p[1].position])


func _whole(mv, rect: Rect2i) -> Array:
	var node := Node2D.new()
	var st: Dictionary = mv._built_begin(node, rect)
	mv._built_part(st, 1 << 30)
	var f := [_form(node), _lights_form(st.lights), st.share_lights.map(func(x): return [x[0].id, x[1], x[2]]), st.light_at]
	node.free()
	return f


func _run() -> void:
	var w = m.world
	var mv = m.map_view
	var pc = w.pc_entity()
	var args := Args.parse()
	var tv := String(args.get("to", "")).split(",")
	var to: Vector2i = Vector2i(int(tv[0]), int(tv[1])) if tv.size() == 2 else pc.pos + Vector2i(80, 0)
	while not w.map.walkable(to) and to.x > pc.pos.x:
		to.x -= 1
	var path: Array = Pathing.find(w.map, pc.pos, to)
	var frames := int(args.get("frames", "600"))
	# (In the village, where much is built.) A structure added while a redraw is being prepared: it is dropped, not taken in stale.
	mv._prep_drop()
	var view: Rect2i = mv._view_tiles()
	mv._built_rect = view.grow(mv.BUILT_SLACK + mv.PREP_AHEAD - 1)   # (as if the walk had just come near enough)
	mv._prep_step(view, 1)   # (one node: under way)
	var began = mv._prep
	check("a redraw begins near the edge", began != null and not began.node.visible, str(began != null))
	w.add_structure(m.defs, "campfire", view.get_center())
	mv._prep_step(view, 1)
	check("a structure added mid-way drops it", mv._prep == null and mv._built != began.node if began != null else false, "prep %s" % [mv._prep != null])
	mv.draw_built()   # (as it was, for the walk)
	await process_frame
	print("walking from %s to %s: %d tiles" % [pc.pos, to, path.size()])
	var shown = mv._built
	var rect: Rect2i = mv._built_rect
	var swaps := 0
	var edges := 0
	var same := 0
	var diffs := []
	for k in frames:
		if k % 6 == 0 and not path.is_empty():
			pc.pos = Vector2i(path[0])
			path.remove_at(0)
		await process_frame
		if mv._built != shown:
			swaps += 1
			var have := [_form(mv._built), _lights_form(mv._lights), mv._share_lights.map(func(x): return [x[0].id, x[1], x[2]]), mv._light_at]
			var want := _whole(mv, mv._built_rect)
			if have == want:
				same += 1
			else:
				diffs.append("swap %d at %s: %d nodes against %d" % [swaps, pc.pos, have[0].size(), want[0].size()])
			if mv._built_sig != mv._built_signature():
				diffs.append("swap %d: signature" % swaps)
			shown = mv._built
		elif mv._built_rect != rect:
			edges += 1
		rect = mv._built_rect
	check("prepared redraws were taken in while walking", swaps >= 2, "%d swaps" % swaps)
	check("each is what a whole redraw of its rect makes", same == swaps and diffs.is_empty(), "; ".join(diffs))
	check("the view never reached the edge (no whole redraw while walking)", edges == 0, "%d edge redraws" % edges)
	check("the old nodes are let go", mv.get_children().filter(func(c): return c is Node2D and not c.visible and c != mv._built and c.get_child_count() > 0).size() <= 1 and mv._old_built.size() <= 1, "%d old" % mv._old_built.size())

	# 0.79: a change (a fire lit or out, a plan's labour) is drawn into its own sprite, not redrawn
	# whole, and the picture is what a whole redraw makes.
	var st0 = mv._built_drawn
	var fire = null
	for sid in st0.sprite_of:
		var sx = w.structures.filter(func(x): return x.id == sid)
		if not sx.is_empty() and m.defs.get_def("structures", sx[0].type).has("burns"):
			fire = sx[0]
			break
	if fire == null:   # (none in sight: one made beside the player)
		fire = w.add_structure(m.defs, "campfire", pc.pos + Vector2i(1, 1))
		mv._sig_key = []
		for i in 200:   # (1.7: shown at once, and the whole made again behind it)
			await process_frame
			if i > 1 and mv._owed == 0:
				break
		st0 = mv._built_drawn
	fire["fuel"] = 0.0 if float(fire.get("fuel", 0.0)) > 0.0 else 5.0
	for pl in w.plans:
		pl.labour = float(pl.labour) + 700.0   # (a step of the signature's)
	mv._sig_key = []   # (looked at on the next frame)
	await process_frame
	check("a fire lit or out and plans worked on are drawn into their own sprites", is_same(mv._built_drawn, st0), "redrawn whole")
	var want_now := _whole(mv, mv._built_rect)
	check("...and the picture is what a whole redraw makes", _form(mv._built) == want_now[0], "%d nodes against %d" % [_form(mv._built).size(), want_now[0].size()])
	check("...and the signature is the world's", mv._built_sig == mv._built_signature(), "")
	# 1.7 (village_stutter): something built is shown the next frame, on the picture as it is, and the whole made
	# again a slice a frame; then it is what a whole redraw makes. Taken down, it is gone the next frame.
	# (a made world has few things in sight: some three slices' worth of fires, so that the whole takes more than a frame)
	for k in 3 * mv.PREP_NODES:
		w.add_structure(m.defs, "campfire", pc.pos + Vector2i(4 + k % 20, 4 + k / 20))
	mv._sig_key = []
	for i in 400:
		await process_frame
		if i > 5 and mv._owed == 0 and mv._prep == null and mv._built_rect.encloses(mv._view_tiles().grow(mv.BUILT_SLACK + mv.PREP_AHEAD)):
			break
	var old = mv._built
	var at: Vector2i = pc.pos + Vector2i(2, 2)
	var made = w.add_structure(m.defs, "campfire", at)
	mv._sig_key = []
	await process_frame
	check("something built is shown at once, without the whole drawn again", mv._built == old and mv._owed == 1 and mv._built_drawn.sprite_of.has(made.id), "owed %d" % mv._owed)
	var most := 0
	for i in 200:
		if mv._owed == 0:
			break
		if mv._prep != null:
			var n0: int = mv._prep.node.get_child_count()
			var pr = mv._prep
			await process_frame
			most = maxi(most, pr.node.get_child_count() - n0 if is_instance_valid(pr.node) and mv._prep == pr else 0)
		else:
			await process_frame
	want_now = _whole(mv, mv._built_rect)
	check("...then the whole is made again behind it, a slice a frame", mv._owed == 0 and mv._built != old and most <= mv.PREP_NODES + 2, "owed %d, %d in a frame" % [mv._owed, most])
	check("...and is what a whole redraw makes", _form(mv._built) == want_now[0], "%d nodes against %d" % [_form(mv._built).size(), want_now[0].size()])
	old = mv._built
	w.structures.erase(made)
	w.index_structures(m.defs)
	mv._sig_key = []
	await process_frame
	check("something taken down is gone at once", mv._built == old and not mv._built_drawn.sprite_of[made.id].visible, "")
	for i in 200:
		await process_frame
		if mv._owed == 0:
			break
	# (what each costs, for the record: a change drawn in, and the whole redraw it replaces)
	fire["fuel"] = 0.0 if float(fire.get("fuel", 0.0)) > 0.0 else 5.0
	var tp := Time.get_ticks_usec()
	var sig_now = mv._built_signature()
	var patched: bool = mv._built_patch(sig_now)
	var t_patch := Time.get_ticks_usec() - tp
	tp = Time.get_ticks_usec()
	mv.draw_built()
	var t_whole := Time.get_ticks_usec() - tp
	print("TIMING a change drawn in (signature included) %.1f ms (%s), the whole redraw %.1f ms" % [t_patch / 1000.0, patched, t_whole / 1000.0])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
