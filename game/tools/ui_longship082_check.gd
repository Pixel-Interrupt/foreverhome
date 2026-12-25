extends SceneTree
## 0.82 on the real screen (the designer: "I want the longship to be bigger - the one that can take
## three people. Make it three tiles long and pivot around the center tile. the other two tiles clip
## through everything, only the center tile actually has to go through the water. then people stand
## one on each tile."; sim/systems/rafts.gd `long`, `hull_tiles`, `face_of`; view/map_view.gd
## `_hull_under`, `seat_offset`; view/tile_art.gd `long_hull`):
##   1. Every facing's picture lies along its line: the most hull is drawn on the bow and stern tiles.
##   2. A longship on a mere dug in a fresh world: boarded, two more taken aboard.
##   3. Sailing east: the hull lies east-west about the helm, the helm on the centre, the crew on the
##      bow and the stern; the boat's own facing is east.
##   4. A turn to north: the hull swings round its centre (turned part way, the crew with it),
##      then lies north-south with the crew on the north and south tiles. 0.84 (boats; the designer:
##      "N/S/E/W only (diagonals break too often)"): a north-east heading still lies square.
##   5. A turn to the west: back across the mere to the bank it set out from, the bow over the land
##      while the centre is on the water.
##   6. Stepped off there: the moored boat keeps its facing, drawn over three tiles with its sail
##      furled; its bow and stern tiles find it as its centre does (tap and long press).
##   7. A save and a reload keep the facing (moored and ridden), whole numbers, the same form; a
##      longship from before has none and lies east-west.
## 0.82b (the lead, from the screenshots): the crew's feet on the drawn deck in all its facings (the
## diagonal's bow one stood half off the end, in the water); the mast and sail their own sprite among
## the riders (facing north or south the far one is drawn behind the sail, the near one in front);
## a turn never rotates the pixel art (a 90-degree turn shows the in-between facing's own picture).
##   8. Held still on the water, each of the 4 facings (0.84): every rider's feet on the hull's deck pixels;
##      north and south, the far rider before the sail and the helm and near rider after it.
##   9. A reversal part way (0.84; was a 90-degree turn): the in-between facing's own picture,
##      unturned, the crew between.
## Screenshots (east, each facing, north, turning, moored by the bank) to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_longship082_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Rafts := preload("res://sim/systems/rafts.gd")
const Building := preload("res://sim/systems/building.gd")
const Codec := preload("res://sim/save/codec.gd")
const TileArt := preload("res://view/tile_art.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Clock := preload("res://sim/core/clock.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")
const Places := preload("res://sim/systems/places.gd")

const T := 16.0
const HULL_FILL := ["8a5a2b", "6b4523", "a8743c", "5a3c20", "9a6834"]   # TileArt.HULL_PAL's h, H, l, d, t

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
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
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(2)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	var cam: Camera2D = m.map_view._camera   # and a close look, for the designer
	var z := cam.zoom
	cam.zoom = Vector2(5, 5)
	await _frames(2)
	root.get_texture().get_image().save_png(shots.path_join(name + "_close.png"))
	cam.zoom = z


func _feed(e) -> void:
	for id in m.defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _dry(w, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null \
			and not w.bridge_at(p) and Building.plan_at(w, m.defs, p) == null and w.map.place_at(p).is_empty() \
			and not w.map.places.any(func(pl): return Places.on_outskirts(w, pl.area, p))   # (0.91.1: a boat there is that village's: the world's start varies)


func _block(w, near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(0, 160, 3):
		for dy in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dy)) != r and r > 0:
					continue
				var o := near + Vector2i(dx, dy)
				var ok := true
				for y in range(o.y - 1, o.y + size.y + 1):
					for x in range(o.x - 1, o.x + size.x + 1):
						if not _dry(w, Vector2i(x, y)):
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return Vector2i(-1, -1)


## 1: the hull's own pixels (deck, gunwales, thwarts, planks: not the sail, the mast or the lines,
## which stand upright whatever the facing) on each of the 8 tiles round the centre.
func _tile_counts(img: Image) -> Dictionary:
	var out := {}
	for d: Vector2i in Rafts.DIRS8:
		var o := Vector2i(TileArt.HULL_PIVOT) - Vector2i(8, 8) + d * 16
		var c := 0
		for y in range(o.y, o.y + 16):
			for x in range(o.x, o.x + 16):
				if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
					continue
				var px := img.get_pixel(x, y)
				if px.a > 0.5 and px.to_html(false) in HULL_FILL:
					c += 1
		out[d] = c
	return out


func _near(a: Vector2, b: Vector2, tol := 0.6) -> bool:
	return a.distance_to(b) <= tol


func _seat_ok(mv, helm, crew: Array) -> String:
	var hull = mv.hull_sprite(helm.id)
	if hull == null or not hull.visible:
		return "no hull drawn"
	var f: Vector2i = hull.get_meta("face")
	var c: Vector2 = mv._pc.position
	if not _near(hull.position, c):
		return "the hull at %s, the helm at %s" % [hull.position, c]
	for i in crew.size():
		var want: Vector2 = c + TileArt.hull_seat(f, 1 if i == 0 else -1)
		var got: Vector2 = mv._people[crew[i].id].position
		if not _near(got, want, 1.0):
			return "%s drawn at %s, wanted %s (face %s, turning %s)" % [crew[i].name, got, want, f, hull.has_meta("turn")]
	return ""


## 0.82b, 8: a rider's feet (the opaque pixels of their picture's lowest row) on the hull's own
## opaque pixels, the middle one on its deck (deck, thwarts, gunwales or a shield on the rail).
const DECK := ["5a3c20", "9a6834", "a8743c", "b03a2e", "d6b25e", "8a5a2b"]   # HULL_PAL's d, t, l, r, y and h (a stem's foot)

func _feet(hull: Sprite2D, spr: Sprite2D) -> String:
	var img: Image = spr.texture.get_image()
	var hi: Image = hull.texture.get_image()
	var low := -1
	for y in range(img.get_height() - 1, -1, -1):
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				low = y
				break
		if low >= 0:
			break
	var on := 0
	var feet := []
	for x in img.get_width():
		if img.get_pixel(x, low).a <= 0.5:
			continue
		var tx: int = img.get_width() - 1 - x if spr.flip_h else x
		var at: Vector2 = spr.position + spr.offset + Vector2(tx + 0.5, low + 0.5) - Vector2(img.get_size()) * 0.5
		var q := Vector2i((at - hull.position - hull.offset).floor())
		var px := Color(0, 0, 0, 0)
		if q.x >= 0 and q.y >= 0 and q.x < hi.get_width() and q.y < hi.get_height():
			px = hi.get_pixel(q.x, q.y)
		feet.append(px)
		if px.a > 0.5:
			on += 1
	if feet.is_empty():
		return "no feet drawn"
	var mid: Color = feet[feet.size() / 2]
	if on < feet.size() or not (mid.to_html(false) in DECK):
		return "%d of %d foot pixels on the hull, the middle on %s" % [on, feet.size(), mid.to_html(false) if mid.a > 0.5 else "the water"]
	return ""


## 0.82b, 8: CanvasItems in the order they are drawn (all at z 0): depth first, a node's children
## shown behind it before it.
func _draw_order(n: Node, out: Array) -> void:
	var kids := n.get_children()
	for c in kids:
		if c is CanvasItem and c.show_behind_parent and c.visible:
			_draw_order(c, out)
	if n is CanvasItem:
		out.append(n)
	for c in kids:
		if not (c is CanvasItem and c.show_behind_parent) and (not (c is CanvasItem) or c.visible):
			_draw_order(c, out)


var turned := 0.0   # 0.82b: the most the hull or the rig was ever turned, on any frame watched


func _watch(mv, helm) -> void:
	var hs = mv.hull_sprite(helm.id)
	var rg = mv.hull_rig(helm.id)
	if hs != null:
		turned = maxf(turned, absf(hs.rotation))
	if rg != null:
		turned = maxf(turned, absf(rg.rotation))


## Time runs until `done` says so (or `most` frames): the crew kept fed.
func _sail_until(pc, crew: Array, done: Callable, most := 3000) -> bool:
	for i in most:
		await process_frame
		_watch(m.map_view, pc)
		_feed(pc)
		for c in crew:
			_feed(c)
		if done.call():
			return true
	return false


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var mv = m.map_view
	var pc = w.pc_entity()

	# 1. every facing's picture along its line
	var lines_ok := true
	var lines_why := ""
	for d: Vector2i in Rafts.DIRS8:
		var counts := _tile_counts(TileArt.long_hull(d, true).get_image())
		var off := 0   # the most on any tile off the line
		for t: Vector2i in counts:
			if t != d and t != -d:
				off = maxi(off, int(counts[t]))
		# (facing north or south, the upright sail hides most of the far end's hull: some still shows;
		# 0.84 (boats): the sail as wide as the hull is long hides nearly all of it)
		var least := 12 if d.x != 0 else 1
		if not (counts[d] >= least and counts[-d] >= least and counts[d] > off and counts[-d] > off and counts[d] + counts[-d] >= (100 if d.x != 0 else 90)):
			lines_ok = false
			lines_why += "%s: %s; " % [d, counts]
	check("1: every facing's hull lies on its line: more on the bow and stern tiles than on any other round it", lines_ok, lines_why)
	# 0.82b: the ridden picture is the bare hull (no mast, no sail) and the rig apart; together, the whole
	var split_why := ""
	var rig_img: Image = TileArt.long_rig(true).get_image()
	for d: Vector2i in Rafts.DIRS8:
		var bare: Image = TileArt.long_hull_bare(d).get_image()
		var whole: Image = TileArt.long_hull(d, true).get_image()
		var laid: Image = bare.duplicate()
		laid.blend_rect(rig_img, Rect2i(Vector2i.ZERO, TileArt.HULL_RIG_SIZE), TileArt.HULL_RIG_AT)
		if laid.get_data() != whole.get_data():
			split_why += "%s: bare + rig is not the whole; " % d
		for y in bare.get_height():
			for x in bare.get_width():
				var hx := bare.get_pixel(x, y).to_html(false)
				if bare.get_pixel(x, y).a > 0.5 and (hx == "5a3a1e" or hx == "ece2c8"):
					split_why += "%s: mast or sail at %d,%d; " % [d, x, y]
					break
	check("1: the bare hull has no mast or sail, and with the rig laid on it is the whole picture", split_why == "", split_why)

	# 2. a mere, a longship on its west bank, three aboard
	var size := Vector2i(18, 13)
	var o := _block(w, pc.pos + Vector2i(6, 0), size)
	check("2: dry ground for a mere", o.x >= 0)
	if o.x < 0:
		_end()
		return
	for y in range(2, 12):
		for x in range(2, 17):
			w.map.set_terrain(o + Vector2i(x, y), "stream")
	for y in range(-1, size.y + 1):
		for x in range(-1, size.x + 1):
			mv.repaint_tile(o + Vector2i(x, y))
	var bank := o + Vector2i(1, 10)
	w.add_structure(defs, "longship", bank)
	var moored = w.structure_at(bank)
	check("2: a longship built on the bank, three tiles long", moored != null and Rafts.long(defs, moored) and not moored.has("face")
			and Rafts.hull_tiles(defs, moored) == [bank, bank + Vector2i(1, 0), bank - Vector2i(1, 0)], "%s" % [moored])
	pc.pos = bank + Vector2i(-1, 0)
	pc.action = null
	_feed(pc)
	mv.refresh()
	m._refresh_hud()
	await _frames(10)
	var why: String = m._apply({"type": "board"})
	check("2: aboard at the helm", why == "" and Rafts.at_helm(pc), "%s (the bank %s, of '%s'; the player of '%s', at %s)" % [why, bank, Hospitality.place_of(w, moored), Places.home_id(w, pc), pc.pos])
	var crew := []
	var others := []
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and e.alive and e.combat.is_empty() and not e.ai.has("carrying") and not Rafts.aboard(e):
			others.append(e)
	others.sort_custom(func(a, b): return a.pos.distance_squared_to(pc.pos) < b.pos.distance_squared_to(pc.pos) if a.pos != null and b.pos != null else a.id < b.id)
	for e in others:
		if crew.size() >= 2:
			break
		e.tier = 1
		e.action = null
		e.pos = pc.pos + Vector2i(0, -1) if crew.is_empty() else pc.pos + Vector2i(-1, -1)
		if e.action != null and String(e.action.type) == "sleep":
			continue
		_feed(e)
		var said: String = Rafts.seat(w, defs, pc, e, false)
		if said == "":
			crew.append(e)
	check("2: two more aboard", crew.size() == 2 and Rafts.crew_ids(pc.ai.raft).size() == 2, "%d" % crew.size())
	if crew.size() < 2:
		_end()
		return
	mv.look_all()
	mv.refresh()
	await _frames(20)
	check("2: beached, the helm and crew drawn on its three tiles", _seat_ok(mv, pc, crew) == "", _seat_ok(mv, pc, crew))

	# 3. east
	why = m._apply({"type": "set_heading", "dx": 1, "dy": 0})
	check("3: set east", why == "", why)
	m._begin()
	var start: Vector2i = pc.pos
	await _sail_until(pc, crew, func(): return pc.pos.x >= start.x + 4)
	await _sail_until(pc, crew, func(): return pc.action != null and pc.action.has("sail") and _frac(pc) > 0.3, 300)
	var hull = mv.hull_sprite(pc.id)
	check("3: the hull drawn under the helm, lying east-west, bare (its rig apart)", hull != null and hull.visible and hull.get_meta("face") == Vector2i(1, 0)
			and hull.texture == TileArt.long_hull_bare(Vector2i(1, 0)) and hull.rotation == 0.0, "%s" % [hull.get_meta("face") if hull != null else null])
	var rig = mv.hull_rig(pc.id)
	check("3: its mast and sail drawn over its centre, set", rig != null and rig.visible and rig.texture == TileArt.long_rig(true) and _near(rig.position, mv._pc.position)
			and rig.get_parent() == mv._people_root, "%s" % [rig])
	check("3: the boat faces east", Rafts.face_of(pc.ai.raft) == Vector2i(1, 0) and pc.ai.raft.get("face") == [1, 0], "%s" % [pc.ai.raft.get("face")])
	check("3: its tiles: the centre, the bow east, the stern west", Rafts.hull_tiles(defs, pc.ai.raft, pc.pos) == [pc.pos, pc.pos + Vector2i(1, 0), pc.pos - Vector2i(1, 0)],
			"%s" % [Rafts.hull_tiles(defs, pc.ai.raft, pc.pos)])
	var seat := _seat_ok(mv, pc, crew)
	check("3: the helm on the centre, the crew on the bow and stern", seat == "", seat)
	check("3: the crew stand on the helm's tile in the simulation", crew[0].pos == pc.pos and crew[1].pos == pc.pos, "%s %s %s" % [crew[0].pos, crew[1].pos, pc.pos])
	# saved and loaded mid-voyage: the ridden facing comes back
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var pc2 = back.world.pc_entity() if back.world != null else null
	check("7: saved and loaded aboard, the facing kept (whole numbers)", pc2 != null and pc2.ai.raft.get("face") == [1, 0] and typeof(pc2.ai.raft.face[0]) == TYPE_INT,
			"%s" % [pc2.ai.raft.get("face") if pc2 != null else back.error])
	await _shot("longship_east")

	# 4. a turn to north (0.82b: a quarter turn swaps straight to the new picture, the crew slide
	# over; 0.84: square facings only, so a quarter turn is the smallest)
	var step0: float = mv.hull_step_ms
	mv.hull_step_ms = 400.0
	why = m._apply({"type": "set_heading", "dx": 0, "dy": -1})
	check("4: set north", why == "", why)
	var turning := ""
	var saw_turn: bool = await _sail_until(pc, crew, func():
		var hs = mv.hull_sprite(pc.id)
		return hs != null and hs.get_meta("face") == Vector2i(0, -1) and hs.has_meta("turn"), 600)
	if saw_turn:
		hull = mv.hull_sprite(pc.id)
		var got: Vector2 = mv._people[crew[0].id].position - mv._pc.position
		var a := TileArt.hull_seat(Vector2i(1, 0), 1)
		var b := TileArt.hull_seat(Vector2i(0, -1), 1)
		if hull.texture != TileArt.long_hull_bare(Vector2i(0, -1)) or hull.rotation != 0.0:
			turning = "the picture: north's own %s, turned %.2f" % [hull.texture == TileArt.long_hull_bare(Vector2i(0, -1)), hull.rotation]
		elif got.distance_to(a) + got.distance_to(b) > a.distance_to(b) + 1.5:
			turning = "the bow's one at %s, not between %s and %s" % [got, a, b]
	check("4: the hull swaps to the new facing's own picture, unturned, at once", saw_turn and turning == "", turning)
	var diag_from: Vector2i = pc.pos
	await _sail_until(pc, crew, func(): return pc.pos.y <= diag_from.y - 2)
	await _sail_until(pc, crew, func(): return _frac(pc) > 0.3 and not mv.hull_sprite(pc.id).has_meta("turn"), 300)
	mv.hull_step_ms = step0
	hull = mv.hull_sprite(pc.id)
	check("4: lying north-south", hull.get_meta("face") == Vector2i(0, -1) and Rafts.face_of(pc.ai.raft) == Vector2i(0, -1)
			and Rafts.hull_tiles(defs, pc.ai.raft, pc.pos) == [pc.pos, pc.pos + Vector2i(0, -1), pc.pos - Vector2i(0, -1)], "%s %s" % [hull.get_meta("face"), pc.ai.raft.get("face")])
	seat = _seat_ok(mv, pc, crew)
	check("4: the crew on the bow and stern", seat == "", seat)
	await _shot("longship_north")
	# 0.84: a north-east heading over open water steps on the corner, and still lies square
	why = m._apply({"type": "set_heading", "dx": 1, "dy": -1})
	var ne_from: Vector2i = pc.pos
	var corner_seen := [false]
	await _sail_until(pc, crew, func():
		var f := Rafts.face_of(pc.ai.raft)
		var hs = mv.hull_sprite(pc.id)
		if f.x != 0 and f.y != 0 or (hs != null and (hs.get_meta("face").x != 0 and hs.get_meta("face").y != 0)):
			corner_seen[0] = true
		return pc.pos.x >= ne_from.x + 1 and pc.pos.y <= ne_from.y - 1, 600)
	check("4: north-east over open water lies square, the sim and the picture", why == "" and not corner_seen[0] and pc.pos != ne_from, "%s %s" % [why, pc.pos])

	# 8. held still on the water: each facing in turn
	m.hud.hold_button.button_pressed = false
	pc.action = null
	await _frames(5)
	var at_rest: Vector2i = pc.pos
	var names := {Vector2i(1, 0): "e", Vector2i(0, 1): "s", Vector2i(-1, 0): "w", Vector2i(0, -1): "n"}
	for f: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:   # 0.84: square facings only
		pc.ai.raft["face"] = [f.x, f.y]
		mv.look_all()
		await _sail_until(pc, crew, func():
			var hs = mv.hull_sprite(pc.id)
			return hs != null and hs.get_meta("face") == f and not hs.has_meta("turn"), 300)
		await _frames(3)
		hull = mv.hull_sprite(pc.id)
		rig = mv.hull_rig(pc.id)
		seat = _seat_ok(mv, pc, crew)
		check("8 %s: the helm on the centre, the crew on the bow and stern" % names[f], pc.pos == at_rest and seat == "", seat)
		var feet := ""
		for r in [[pc.name, mv._pc], [crew[0].name, mv._people[crew[0].id]], [crew[1].name, mv._people[crew[1].id]]]:
			var fw := _feet(hull, r[1])
			if fw != "":
				feet += "%s: %s; " % [r[0], fw]
		check("8 %s: every rider's feet on the deck" % names[f], hull.texture == TileArt.long_hull_bare(f) and feet == "", feet)
		if f.x == 0:   # north or south: one of the crew behind the mast, one in front
			var order := []
			_draw_order(mv, order)
			var far_one = mv._people[crew[0 if f.y < 0 else 1].id]
			var near_one = mv._people[crew[1 if f.y < 0 else 0].id]
			var zs_ok: bool = rig.z_index == 0 and far_one.z_index == 0 and near_one.z_index == 0 and mv._pc.z_index == 0
			var i_far := order.find(far_one)
			var i_rig := order.find(rig)
			var i_helm := order.find(mv._pc)
			var i_near := order.find(near_one)
			check("8 %s: the far rider drawn behind the sail, the helm and the near rider in front of it" % names[f],
					zs_ok and i_far >= 0 and i_far < i_rig and i_rig < i_helm and i_rig < i_near, "far %d, sail %d, helm %d, near %d" % [i_far, i_rig, i_helm, i_near])
		await _shot("longship_face_" + names[f])

	# 9. a reversal (north to south) part way: the in-between facing's own picture (0.84: east; a
	# quarter turn, the smallest, swaps at once: step 4)
	mv.hull_step_ms = 1500.0
	pc.ai.raft["face"] = [0, 1]
	var mid_seen: bool = await _sail_until(pc, crew, func():
		var hs = mv.hull_sprite(pc.id)
		return hs != null and hs.get_meta("face") == Vector2i(0, 1) and mv.hull_shown_face(hs) == Vector2i(1, 0) \
				and (mv._people[crew[0].id].position - mv._pc.position).distance_to(TileArt.hull_seat(Vector2i(0, -1), 1)) > 2.0, 300)
	hull = mv.hull_sprite(pc.id)
	var mid_why := ""
	if mid_seen:
		var got: Vector2 = mv._people[crew[0].id].position - mv._pc.position
		if hull.texture != TileArt.long_hull_bare(Vector2i(1, 0)) or hull.rotation != 0.0:
			mid_why = "the picture is not east's own, unturned"
		elif got.distance_to(TileArt.hull_seat(Vector2i(0, -1), 1)) < 0.5 or got.distance_to(TileArt.hull_seat(Vector2i(0, 1), 1)) < 0.5:
			mid_why = "the bow's one not on its way round: %s" % got
	check("9: a reversal shows the facing between, its own picture, unturned, the crew on their way", mid_seen and mid_why == "", mid_why)
	if mid_seen:
		await _shot("longship_turning")
	await _sail_until(pc, crew, func(): return not mv.hull_sprite(pc.id).has_meta("turn"), 600)
	seat = _seat_ok(mv, pc, crew)
	check("9: and then lies south, the crew in their seats", mv.hull_shown_face(mv.hull_sprite(pc.id)) == Vector2i(0, 1) and seat == "", seat)
	mv.hull_step_ms = step0
	pc.ai.raft["face"] = [0, -1]
	await _sail_until(pc, crew, func(): return not mv.hull_sprite(pc.id).has_meta("turn") and mv.hull_sprite(pc.id).get_meta("face") == Vector2i(0, -1), 300)
	check("8, 9: no frame turned the hull's or the sail's picture", turned == 0.0, "%.3f" % turned)

	# 5. west, back to the bank
	why = m._apply({"type": "set_heading", "dx": -1, "dy": 0})
	check("5: set west", why == "", why)
	m._begin()
	var stopped: bool = await _sail_until(pc, crew, func(): return pc.action == null or not pc.action.has("sail"), 4000)
	await _frames(30)
	var c: Vector2i = pc.pos
	check("5: sailed back to the west shore", stopped and c.x == o.x + 2 and Rafts.water(w, c), "%s (shore x %d) %s" % [c, o.x + 2, pc.action])
	check("5: lying west, its bow over the land, its centre on the water", Rafts.face_of(pc.ai.raft) == Vector2i(-1, 0) and Rafts.water(w, c)
			and not Rafts.water(w, c + Vector2i(-1, 0)) and w.map.walkable(c + Vector2i(-1, 0)), "%s" % [pc.ai.raft.get("face")])
	seat = _seat_ok(mv, pc, crew)
	check("5: the bow's one drawn on the bank tile", seat == "" and _near(mv._people[crew[0].id].position, (Vector2(c + Vector2i(-1, 0)) + Vector2(0.5, 0.5)) * T, 1.0), seat)
	m.sheet.close()

	# 6. stepped off: moored by the bank, the bow over it
	why = m._apply({"type": "leave_raft"})
	check("6: stepped off onto the bank", why == "" and not Rafts.aboard(pc) and not Rafts.aboard(crew[0]) and not Rafts.aboard(crew[1]), why)
	var s = w.structure_at(c)
	check("6: moored where it floats, keeping its facing", s != null and String(s.type) == "longship" and s.get("face") == [-1, 0], "%s" % [s])
	check("6: the bow over the land, the centre on the water", s != null and Rafts.water(w, c) and not Rafts.water(w, Rafts.hull_tiles(defs, s)[1]), "")
	mv.refresh()
	await _frames(20)
	check("6: no hull left under the helm", mv.hull_sprite(pc.id) == null, "")
	var spr = mv._built_drawn.sprite_of.get(int(s.id)) if mv._built_drawn != null else null
	var winter: bool = Clock.season(w.time, defs.config.calendar) == "winter"
	check("6: drawn over three tiles, lying west, its sail furled", spr != null and _near(spr.position, (Vector2(c) + Vector2(0.5, 0.5)) * T - TileArt.HULL_PIVOT)
			and (spr.texture == TileArt.long_hull(Vector2i(-1, 0), false) or winter), "%s" % [spr.position if spr != null else null])
	var bow: Vector2i = c + Vector2i(-1, 0)
	var stern: Vector2i = c + Vector2i(1, 0)
	check("6: the bow and stern tiles find the boat", Rafts.hull_over(w, defs, bow) == s and Rafts.hull_over(w, defs, stern) == s
			and Rafts.hull_over(w, defs, c + Vector2i(0, -1)) == null, "")
	m._on_map_tapped(stern)
	await _frames(10)
	var txt: String = _all_text(m.sheet)
	check("6: a tap on the stern opens the longship", m.sheet.visible and txt.contains("Longship"), txt.left(200))
	m.sheet.close()
	m._open_inspect(stern)
	await _frames(10)
	txt = _all_text(m.sheet)
	check("6: a long press on the stern reads the longship", txt.contains("Longship"), txt.left(200))
	m.sheet.close()
	await _frames(10)
	mv.refresh()
	await _shot("longship_moored")

	# 7. saved and loaded, moored
	var d0: Dictionary = Codec.to_dict(w, defs, "t")
	back = Codec.from_dict(JSON.parse_string(Codec.to_json(d0)), defs)
	var s2 = back.world.structure_at(c) if back.world != null else null
	check("7: saved and loaded moored, the facing kept (whole numbers)", s2 != null and s2.get("face") == [-1, 0] and typeof(s2.face[0]) == TYPE_INT, "%s" % [s2])
	var d1: Dictionary = Codec.to_dict(back.world, defs, "t") if back.world != null else {}
	check("7: a reload writes the same structures", JSON.stringify(d0.structures) == JSON.stringify(d1.get("structures")), "")
	var old: Dictionary = JSON.parse_string(Codec.to_json(d0))
	for st in old.structures:
		if int(st.id) == int(s.id):
			st.erase("face")
	back = Codec.from_dict(old, defs)
	var s3 = back.world.structure_at(c) if back.world != null else null
	check("7: a longship from before has no facing and lies east-west", s3 != null and not s3.has("face") and Rafts.face_of(s3) == Vector2i(1, 0)
			and Rafts.hull_tiles(defs, s3) == [c, c + Vector2i(1, 0), c - Vector2i(1, 0)], "")
	_end()


func _frac(e) -> float:
	return Movement.step_fraction(m.world, m.defs, e)


func _all_text(node: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for ch in nd.get_children():
			stack.append(ch)
	return "\n".join(out)


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
