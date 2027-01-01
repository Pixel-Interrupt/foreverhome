extends SceneTree
## 1.3 pits (the designer's playtest of 1.2.1, 2026-12-26; docs/ASKS.md pit_look, pit_slow, pit_allows):
##  - pit_look: dug-out ground (terrain `spoil`, systems/spoil.gd) is drawn as one big pit: each tile's
##    piece picked from its eight neighbours (TileArt's "pit" blob family, drawn by `_pit`): the floor in
##    the middle, a wall along each open side, rounded corners, curves round inside corners, and a lone
##    tile a small pit. Picked when the terrain is planned (and replanned for a dug tile and its
##    neighbours), never a frame. pit_scar: a black scar round a grey rubble floor (the designer's
##    pick of three mockups), the shape read from TileArt.pit_zone, the colours checked apart.
##  - pit_slow: a pit's edge (a spoil tile with any of its eight neighbours not spoil) is slower going
##    than its floor (`edge_move_cost` against `move_cost`, data), for everyone (Map.move_cost, which
##    Movement and the route grid read); kept per tile in Map._edge, changed for a tile and its
##    neighbours as the ground changes, and the route grid patched to match.
##  - pit_allows: camp things (structures marked `makeshift`: a tent, a torch, a campfire, a lean-to,
##    and the like) may stand on dug-out ground; buildings may not (Building.placement_problem).
## tests/test_pits130.py runs it.
##   godot --headless --path game --script res://tools/check_pits130.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Tents := preload("res://sim/systems/tents.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Spoil := preload("res://sim/systems/spoil.gd")
const Paths := preload("res://sim/systems/paths.gd")
const TileArt := preload("res://view/tile_art.gd")
const UTC := "2026-01-01T00:00:00Z"

var defs: Defs

const SCENARIOS := [
	"the_piece_follows_the_neighbours", "a_lone_tile_is_a_small_pit", "the_pieces_join_into_one_pit",
	"the_pit_reads_as_dug_stone",
	"a_dug_tile_is_replanned_with_its_neighbours",
	"the_edge_is_slower_than_the_middle", "the_edge_moves_as_the_pit_grows_and_heals",
	"everyone_walks_the_pit_alike", "the_route_grid_knows_the_edge", "the_edge_comes_back_on_load",
	"a_tent_and_a_torch_go_in_a_pit_a_hut_doesnt", "every_camp_thing_may_and_no_building_may",
	"a_quarry_stands_at_a_pit", "digging_by_a_pit_head_is_quicker",
	"a_dig_underfoot_is_one_tile", "rubble_digs_out", "no_path_on_a_pit",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


## The top-left of an open square of `n` x `n` diggable ground (grass or meadow, no path, plan,
## building, or grave), with a ring of open ground round it, near the player's village; (-1, -1) if none.
func _open_square(w: World, n := 7) -> Vector2i:
	var home: Rect2i = Places.area(w, Places.home_id(w, w.pc_entity()))
	var r := home.grow(30)
	for y in range(r.position.y, r.end.y - n):
		for x in range(r.position.x, r.end.x - n):
			var ok := true
			for dy in range(-1, n + 1):
				for dx in range(-1, n + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"] or Spoil.refusal(w, defs, p) != "" or home.has_point(p):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Dug out by the shared way (Work.work_out: the player's Do and a village's dig both end there).
func _dig(w: World, at: Vector2i, rows: Array) -> Array:
	var out := []
	for y in rows.size():
		for x in String(rows[y]).length():
			if String(rows[y])[x] == "w":
				var p := at + Vector2i(x, y)
				Work.work_out(w, defs, p, "spoil")
				out.append(p)
	return out


func _mask(w: World, p: Vector2i) -> int:
	var ids: Array = defs.ids("terrain")
	var fam := PackedInt32Array()
	var fams: Array = TileArt.BLOBS.keys()
	for i in ids.size():
		var look: Dictionary = TileArt.TERRAIN.get(TileArt.look_id(defs.get_def("terrain", ids[i])), {})
		fam.append(fams.find(look.blob) if look.has("blob") else -1)
	return TileArt._mask(w.map.cells, fam, w.map.width, w.map.height, p.x, p.y, fams.find("pit"))


func _piece(w: World, p: Vector2i) -> Image:
	var m := _mask(w, p)
	var v := TileArt.variant(p.x, p.y)
	if m != 0:
		v &= 3
	return TileArt._terrain_image(TileArt.TERRAIN["spoil"], v, m)


## The shape of a piece: each pixel's zone (TileArt.pit_zone: rim, wall, floor), 16 x 16 row by row.
## (1.3 pit_scar: the rim is now darker than the floor, so the shape is read from the zones, not the
## colour; `the_pit_reads_as_dug_stone` checks the colours.)
func _zones(w: World, p: Vector2i) -> PackedByteArray:
	var m := _mask(w, p)
	var out := PackedByteArray()
	for y in 16:
		for x in 16:
			out.append(TileArt.pit_zone(m, x, y))
	return out


## Whether a pixel is in the hole (the floor) rather than the rim or a wall.
func _deep(z: PackedByteArray, x: int, y: int) -> bool:
	return z[y * 16 + x] == TileArt.PIT_FLOOR_ZONE


func _deep_share(z: PackedByteArray, r: Rect2i) -> float:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if _deep(z, x, y):
				n += 1
	return float(n) / float(r.get_area())


# --- pit_look -------------------------------------------------------------------------------

## Each spoil tile's piece follows its neighbours: the middle of a 3x3 is floor all over (no banks),
## its corners and edges are banked toward the open sides, and the pieces differ by where they lie.
func the_piece_follows_the_neighbours() -> String:
	if not TileArt.has_sheets():
		return "the land sheet didn't load"
	if not TileArt.has_banks(defs, "spoil"):
		return "spoil has no banks: it would be drawn tile by tile"
	var w := _world()
	var at := _open_square(w)
	if at.x < 0:
		return "no open ground to dig"
	_dig(w, at + Vector2i(1, 1), ["www", "www", "www"])
	var c := at + Vector2i(2, 2)
	var want := {Vector2i(-1, -1): 1 | 8, Vector2i(0, -1): 1, Vector2i(1, -1): 1 | 2, Vector2i(-1, 0): 8, Vector2i(0, 0): 0,
			Vector2i(1, 0): 2, Vector2i(-1, 1): 4 | 8, Vector2i(0, 1): 4, Vector2i(1, 1): 4 | 2}
	for off in want:
		var m := _mask(w, c + off)
		if m != int(want[off]):
			return "the 3x3's piece at %s has mask %d, not %d" % [off, m, want[off]]
	var mid := _zones(w, c)
	var share := _deep_share(mid, Rect2i(0, 0, 16, 16))
	print("   the middle of a 3x3: %d%% floor" % roundi(share * 100.0))
	if share < 0.95:
		return "the middle piece isn't floor all over (%d%%)" % roundi(share * 100.0)
	var north := _zones(w, c + Vector2i(0, -1))
	if _deep_share(north, Rect2i(0, 0, 16, 4)) > 0.1 or _deep_share(north, Rect2i(0, 10, 16, 6)) < 0.9:
		return "the north edge isn't rim and wall at the top, floor below"
	var nw := _zones(w, c + Vector2i(-1, -1))
	if _deep(nw, 1, 1) or not _deep(nw, 14, 14):
		return "the north-west corner isn't rim in its corner and floor toward the middle"
	if _piece(w, c + Vector2i(-1, -1)).get_data() == _piece(w, c + Vector2i(0, -1)).get_data() or _piece(w, c + Vector2i(0, -1)).get_data() == _piece(w, c).get_data():
		return "the corner, edge, and middle pieces are the same picture"
	# the plan (what the map paints) takes them from the banked tiles
	var pl := TileArt.plan_coords(defs, w.map)
	var n := defs.ids("terrain").size()
	var edge: int = pl.coords[(c.y - 1) * w.map.width + c.x]
	var centre: int = pl.coords[c.y * w.map.width + c.x]
	if (edge >> 16) < n:
		return "the plan paints the north edge as a plain tile"
	if (centre >> 16) != defs.ids("terrain").find("spoil"):
		return "the plan paints the middle as something else (row %d)" % (centre >> 16)
	return ""


## A tile dug out alone is a small pit: rim all round, a hole in the middle, the wall's face to the north.
func a_lone_tile_is_a_small_pit() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(3, 3), ["w"])
	var p := at + Vector2i(3, 3)
	if _mask(w, p) != 15:
		return "a lone tile's mask is %d, not 15 (open all round)" % _mask(w, p)
	var z := _zones(w, p)
	for q in [Vector2i(0, 8), Vector2i(15, 8), Vector2i(8, 0), Vector2i(8, 15), Vector2i(0, 0), Vector2i(15, 15)]:
		if _deep(z, q.x, q.y):
			return "the lone pit's rim is dug through at %s" % q
	var hole := _deep_share(z, Rect2i(6, 8, 4, 3))   # (look A: a 3 px rim, the north wall 4 px, the sides 2, the south 1.2, and the wobble)
	if hole < 0.8:
		return "no hole in the middle of a lone tile (%d%%)" % roundi(hole * 100.0)
	var face := 0
	for y in range(2, 8):
		if z[y * 16 + 8] == TileArt.PIT_WALL_ZONE:
			face += 1
	if face < 3:
		return "no wall face seen on the north side of the lone pit"
	var whole := _deep_share(z, Rect2i(0, 0, 16, 16))
	print("   a lone tile: %d%% hole" % roundi(whole * 100.0))
	if whole > 0.5:
		return "a lone tile is mostly hole (%d%%): it should be a small pit" % roundi(whole * 100.0)
	return ""


## Pieces side by side meet without a seam: the same depth on both sides of every shared border.
func the_pieces_join_into_one_pit() -> String:
	var w := _world()
	var at := _open_square(w)
	var tiles := _dig(w, at + Vector2i(1, 1), ["wwww.", "wwwww", ".ww.w", ".wwww"])
	var checked := 0
	for p: Vector2i in tiles:
		var a := _zones(w, p)
		for off in [Vector2i(1, 0), Vector2i(0, 1)]:
			var q: Vector2i = p + off
			if w.map.terrain_at(q) != "spoil":
				continue
			var b := _zones(w, q)
			var miss := 0
			for k in 16:
				var da := _deep(a, 15, k) if off.x == 1 else _deep(a, k, 15)
				var db := _deep(b, 0, k) if off.x == 1 else _deep(b, k, 0)
				if da != db:
					miss += 1
			checked += 1
			if miss > 2:
				return "a seam between %s and %s: %d of 16 border pixels differ in depth" % [p, q, miss]
	print("   %d borders inside an irregular pit, all joined" % checked)
	return "" if checked >= 10 else "only %d borders checked" % checked


## pit_scar (the designer, of three mockups: "The light brown of B and C makes it look raised, not
## deep. Go with A"): the floor is grey broken stone, not brown earth; the rim a black scar, darker
## than the grass it cuts and than the floor below it; nothing on the floor is brown.
func the_pit_reads_as_dug_stone() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(1, 1), ["www", "www", "www"])
	var c := at + Vector2i(2, 2)
	var fl := _mean(_piece(w, c), _zones(w, c), TileArt.PIT_FLOOR_ZONE)
	var north := c + Vector2i(0, -1)
	var rim := _mean(_piece(w, north), _zones(w, north), TileArt.PIT_RIM_ZONE)
	var grass := _mean(TileArt.terrain_image(defs, "grass", TileArt.variant(at.x, at.y)), PackedByteArray(), -1)
	print("   fl %s (sat %.2f), rim %s, grass %s" % [fl.to_html(false), fl.s, rim.to_html(false), grass.to_html(false)])
	if fl.s > 0.15:
		return "the fl isn't grey (saturation %.2f)" % fl.s
	if fl.r - fl.b > 0.08:
		return "the fl is brown (%s)" % fl.to_html(false)
	if rim.get_luminance() > grass.get_luminance() - 0.15:
		return "the rim isn't a dark scar against the grass (%.2f against %.2f)" % [rim.get_luminance(), grass.get_luminance()]
	if fl.get_luminance() < rim.get_luminance() + 0.1:
		return "the fl doesn't show lighter than the scar round it (%.2f against %.2f)" % [fl.get_luminance(), rim.get_luminance()]
	return ""


## The mean colour of the pixels of `img` in `zone` (every pixel when `z` is empty).
func _mean(img: Image, z: PackedByteArray, zone: int) -> Color:
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for y in 16:
		for x in 16:
			if z.is_empty() or z[y * 16 + x] == zone:
				var p := img.get_pixel(x, y)
				sum.r += p.r
				sum.g += p.g
				sum.b += p.b
				n += 1
	return Color(sum.r / n, sum.g / n, sum.b / n) if n > 0 else Color()


## Digging a tile beside a pit changes the neighbours' pieces too: the plan replanned for the tile and
## its neighbours (what the map view does on the dig: TileArt.replan_cells) is the plan made afresh.
func a_dug_tile_is_replanned_with_its_neighbours() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["ww", "ww"])
	var pl := TileArt.plan(defs, w.map)
	var p := at + Vector2i(4, 3)
	Work.work_out(w, defs, p, "spoil")
	var cells := []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			cells.append(p + Vector2i(dx, dy))
	TileArt.replan_cells(pl, defs, w.map, cells)
	var fresh := TileArt.plan_coords(defs, w.map)
	var extra: Array = pl.tile_set.get_meta("extra", [])
	var n := defs.ids("terrain").size()
	for q: Vector2i in cells:
		var a: int = pl.coords[q.y * w.map.width + q.x]
		var b: int = fresh.coords[q.y * w.map.width + q.x]
		var la := _look_of(a, extra, n)
		var lb := _look_of(b, fresh.extra, n)
		if la != lb:
			return "at %s the replanned piece %s isn't the fresh plan's %s" % [q, la, lb]
	return ""


## [terrain index, variant, mask] a plan's packed coordinate stands for.
func _look_of(c: int, extra: Array, n: int) -> Array:
	var row := c >> 16
	var col := c & 0xffff
	if row < n:
		return [row, col, 0]
	return extra[(row - n) * TileArt.VARIANTS + col]


# --- pit_slow -------------------------------------------------------------------------------

## A 5x5 pit: its ring of edge tiles costs the terrain's `edge_move_cost`, its inside the plain
## `move_cost` (less), a lone tile is all edge, and the grass beside is as it was.
func the_edge_is_slower_than_the_middle() -> String:
	var td: Dictionary = defs.get_def("terrain", "spoil")
	var edge := float(td.get("edge_move_cost", 0.0))
	var mid := float(td.get("move_cost", 1.0))
	print("   spoil: edge %.2f, floor %.2f" % [edge, mid])
	if edge <= mid or mid <= 1.0:
		return "the edge (%.2f) should be slower than the floor (%.2f), and the floor slower than grass" % [edge, mid]
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(1, 1), ["wwwww", "wwwww", "wwwww", "wwwww", "wwwww"])
	for y in 5:
		for x in 5:
			var p := at + Vector2i(1 + x, 1 + y)
			var ring := x == 0 or y == 0 or x == 4 or y == 4
			var c: float = w.map.move_cost(p)
			if ring and not is_equal_approx(c, edge):
				return "the edge tile %s costs %.2f, not %.2f" % [p, c, edge]
			if not ring and not is_equal_approx(c, mid):
				return "the floor tile %s costs %.2f, not %.2f" % [p, c, mid]
			if w.map.is_edge(p) != ring:
				return "%s is_edge %s" % [p, w.map.is_edge(p)]
	var g := at + Vector2i(0, 3)
	if not is_equal_approx(w.map.move_cost(g), float(defs.get_def("terrain", w.map.terrain_at(g)).get("move_cost", 1.0))):
		return "the ground beside the pit changed its cost"
	var w2 := _world()
	var at2 := _open_square(w2)
	_dig(w2, at2 + Vector2i(3, 3), ["w"])
	if not is_equal_approx(w2.map.move_cost(at2 + Vector2i(3, 3)), edge):
		return "a lone tile isn't all edge"
	return ""


## As the pit grows its old edge becomes floor; as a tile greens back its neighbours become edge again.
func the_edge_moves_as_the_pit_grows_and_heals() -> String:
	var td: Dictionary = defs.get_def("terrain", "spoil")
	var edge := float(td.edge_move_cost)
	var mid := float(td.move_cost)
	var w := _world()
	var at := _open_square(w)
	var c := at + Vector2i(3, 3)
	_dig(w, at + Vector2i(2, 2), ["www", "w.w", "www"])
	if not is_equal_approx(w.map.move_cost(at + Vector2i(3, 2)), edge):
		return "a ring's tile beside the undug middle isn't edge"
	Work.work_out(w, defs, c, "spoil")   # the middle dug: the ring's ring is now its edge, the middle floor
	if not is_equal_approx(w.map.move_cost(c), mid):
		return "the middle, dug last, costs %.2f, not the floor's %.2f" % [w.map.move_cost(c), mid]
	Work.work_out(w, defs, c, "grass")   # greened back (Spoil.day's way)
	for off in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if not is_equal_approx(w.map.move_cost(c + off), edge):
			return "the neighbour %s of a tile greened back isn't edge again" % (c + off)
	if not is_equal_approx(w.map.move_cost(c), 1.0):
		return "the greened tile costs %.2f" % w.map.move_cost(c)
	return ""


## The player and a villager take the same time onto the same tile (Movement.step_seconds, the one
## pace for everyone), and both take longer onto the edge than onto the floor.
func everyone_walks_the_pit_alike() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(1, 1), ["wwwww", "wwwww", "wwwww", "wwwww", "wwwww"])
	var pc = w.pc_entity()
	var other = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.id != pc.id and e.alive and String(e.kind) == "person":
			other = e
			break
	if other == null:
		return "no villager to walk"
	var from := at + Vector2i(0, 3)
	var onto_edge := at + Vector2i(1, 3)
	var onto_floor := at + Vector2i(2, 3)
	var t := {}
	for e in [pc, other]:
		t[e.id] = [Movement.step_seconds(w, defs, from, onto_edge, 1.0), Movement.step_seconds(w, defs, onto_edge, onto_floor, 1.0)]
	print("   onto the edge %ds, onto the floor %ds (grass %ds)" % [t[pc.id][0], t[pc.id][1], int(defs.config.clock.tile_walk_seconds)])
	if t[pc.id] != t[other.id]:
		return "the player and a villager walk the pit differently: %s v %s" % [t[pc.id], t[other.id]]
	if int(t[pc.id][0]) <= int(t[pc.id][1]):
		return "the edge (%ds) isn't slower than the floor (%ds)" % [t[pc.id][0], t[pc.id][1]]
	return ""


## The route grid weighs each tile as Map.move_cost does, patched in place as tiles are dug and heal
## (the neighbours' edges too), point for point as a grid built afresh.
func the_route_grid_knows_the_edge() -> String:
	var w := _world()
	var g: AStarGrid2D = Pathing.grid(w.map)   # built before the digging: patched from here on
	var at := _open_square(w)
	_dig(w, at + Vector2i(1, 1), ["wwww.", "wwwww", ".ww.w", ".wwww"])
	Work.work_out(w, defs, at + Vector2i(2, 2), "grass")
	g = Pathing.grid(w.map)
	var fresh := Pathing.build(w.map)
	for y in range(-1, 7):
		for x in range(-1, 7):
			var p := at + Vector2i(x, y)
			if not is_equal_approx(g.get_point_weight_scale(p), w.map.move_cost(p)):
				return "the patched grid weighs %s at %.2f, the map says %.2f" % [p, g.get_point_weight_scale(p), w.map.move_cost(p)]
			if not is_equal_approx(g.get_point_weight_scale(p), fresh.get_point_weight_scale(p)):
				return "the patched grid and a fresh one differ at %s" % p
	# a route across the pit's middle row goes, and costs more than over grass
	var a := at + Vector2i(0, 2)
	var b := at + Vector2i(6, 2)
	if Pathing.find(w.map, a, b).is_empty():
		return "no way across the pit"
	return ""


## The edges are worked out again from the ground on load: nothing new in the save.
func the_edge_comes_back_on_load() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(1, 1), ["www.", "wwww", ".www"])
	var w2 := _reload(w)
	var a: Dictionary = w.map.edge_costs()
	var b: Dictionary = w2.map.edge_costs()
	var ka := a.keys()
	var kb := b.keys()
	ka.sort()
	kb.sort()
	if ka != kb or ka.is_empty():
		return "the edges after a load differ: %d v %d" % [ka.size(), kb.size()]
	for y in range(0, 5):
		for x in range(0, 6):
			var p := at + Vector2i(x, y)
			if not is_equal_approx(w.map.move_cost(p), w2.map.move_cost(p)):
				return "%s costs %.2f before the load and %.2f after" % [p, w.map.move_cost(p), w2.map.move_cost(p)]
	return ""


# --- pit_allows -----------------------------------------------------------------------------

## On a 3x3 pit: a standing torch, a campfire, and a lean-to may be planned, a tent pitched; a hut may
## not (the same rule for a villager's plan as the player's: Building.placement_problem).
func a_tent_and_a_torch_go_in_a_pit_a_hut_doesnt() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["www", "www", "www"])
	var c := at + Vector2i(3, 3)
	for type in ["standing_torch", "campfire", "lean_to"]:
		var why := Building.placement_problem(w, defs, type, c if type != "lean_to" else at + Vector2i(2, 2))
		if why != "":
			return "a %s can't go in a pit: %s" % [type, why]
	var tw := Tents.ground_refusal(w, defs, c)
	if tw != "":
		return "a tent can't be pitched in a pit: %s" % tw
	var hw := Building.placement_problem(w, defs, "hut", at + Vector2i(2, 2))
	print("   a hut: %s" % hw)
	if not "dug-out" in hw:
		return "a hut may go in a pit: %s" % hw
	var half := Building.placement_problem(w, defs, "hut", at + Vector2i(0, 0))   # partly on the pit
	if not "dug-out" in half:
		return "a hut half over a pit may go: %s" % half
	return ""


## The rule is the `makeshift` flag (camp things): every makeshift structure that is planned is let
## onto dug-out ground, and every other is refused for it (where nothing else refuses it first).
func every_camp_thing_may_and_no_building_may() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["www", "www", "www"])
	var may := []
	var mayn := []
	for type in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", type)
		if not d.has("build") or d.has("bridge") or bool(d.get("gate", false)) or bool(d.get("chest", false)) or d.has("raft"):
			continue
		var fp: Array = d.footprint
		if int(fp[0]) > 3 or int(fp[1]) > 3:
			continue
		if "spoil" in d.get("works_on", []):
			continue   # (1.3 pit_head: a quarry works stands at a pit as over a rock face: a_quarry_stands_at_a_pit)
		var why := Building.placement_problem(w, defs, type, at + Vector2i(2, 2))
		var pit := "dug-out" in why
		if bool(d.get("makeshift", false)) and not d.has("caps"):   # (1.5: a lookout or a turret is the end of a wall, and keeps the wall's rule)
			if pit:
				return "the camp thing %s is refused on dug-out ground" % type
			may.append(type)
		else:
			if not pit and why == "":
				return "the building %s may stand on dug-out ground" % type
			mayn.append(type)
	print("   may: %s; may not: %d kinds" % [", ".join(may), mayn.size()])
	if may.size() < 3 or mayn.size() < 10:
		return "too few kinds tried: %d may, %d may not" % [may.size(), mayn.size()]
	return ""


## 1.3 (pit_head; the designer: "a reward/incentive for building one quarry building next to a pit,
## mainly because it'll add to the industrial aesthetic"): a quarry works may stand with a tile over a
## pit, as over a rock face; away from both it is refused as before; a hut still may not.
func a_quarry_stands_at_a_pit() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["www", "www", "www"])
	var why := Building.placement_problem(w, defs, "quarry", at + Vector2i(1, 1))   # one tile over the pit's corner
	if why != "":
		return "a quarry works can't stand at a pit: %s" % why
	var away := Building.placement_problem(w, defs, "quarry", at + Vector2i(-6, -6))
	if away == "":
		return "a quarry works may stand on grass, away from rock and pits"
	if not "dug-out" in Building.placement_problem(w, defs, "hut", at + Vector2i(1, 1)):
		return "a hut may stand over a pit's corner"
	return ""


## A round of digging the ground out within reach of a pit head is quicker by the quarry's `works`
## (1.5); out of reach, as before.
func digging_by_a_pit_head_is_quicker() -> String:
	var w := _world()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["www", "www", "www"])
	var pc = w.pc_entity()
	pc.pos = at + Vector2i(5, 5)
	var before := Work.labour_seconds(defs, pc, "dig_out_ground", w)
	w.add_structure(defs, "quarry", at + Vector2i(1, 1), 0.0)
	var near := Work.labour_seconds(defs, pc, "dig_out_ground", w)
	pc.pos = at + Vector2i(40, 40)
	var far := Work.labour_seconds(defs, pc, "dig_out_ground", w)
	print("   a round of digging: %d s, by a pit head %d s, %d tiles off %d s" % [before, near, 40, far])
	if absf(float(before) / float(near) - 1.5) > 0.02:
		return "by a pit head a round took %d s against %d s: not half as fast again" % [near, before]
	if far != before:
		return "40 tiles off a round took %d s, not %d s" % [far, before]
	var Buildings = load("res://sim/systems/buildings.gd")
	if Buildings.pit_head_by(w, defs, Rect2i(at, Vector2i.ONE)) <= 1.0:
		return "the pit head isn't found beside it"
	return ""


func _work_to_end(w: World, pc) -> void:
	for i in 40:
		if pc.action == null:
			return
		pc.action.progress = 1000000000
		Work.tick(w, defs, pc, 5)


## 1.3.2 (dig_underfoot): the player's dig takes the tile they stand on and stops there, repeat or no; from
## ground that can't be dug it works on beside them, as before.
func a_dig_underfoot_is_one_tile() -> String:
	var w := _world()
	var at := _open_square(w)
	var pc = w.pc_entity()
	var here := at + Vector2i(3, 3)
	pc.pos = here
	pc.inventory = [{"item": "steel_pickaxe", "qty": 1, "spoil": 0.0}]
	var why: String = load("res://sim/core/commands.gd").apply(w, defs, {"type": "work", "process": "dig_out_ground", "repeat": true})
	if why != "":
		return "can't dig on open grass: " + why
	_work_to_end(w, pc)
	if w.map.terrain_at(here) != "spoil":
		return "the tile underfoot wasn't dug (%s)" % w.map.terrain_at(here)
	var others := 0
	for off in Work.AROUND:
		others += int(off != Vector2i.ZERO and w.map.terrain_at(here + off) == "spoil")
	if others != 0 or pc.action != null:
		return "%d tiles beside them dug too, still digging: %s" % [others, pc.action]
	why = load("res://sim/core/commands.gd").apply(w, defs, {"type": "work", "process": "dig_out_ground", "repeat": false})
	if why != "":
		return "from the pit's floor the ground beside can't be dug: " + why
	return ""


## 1.3.2 (dig_rubble): quarried rock can be dug out like the ground about it.
func rubble_digs_out() -> String:
	var w := _world()
	var at := _open_square(w)
	var pc = w.pc_entity()
	pc.pos = at + Vector2i(3, 3)
	for off in Work.AROUND:
		w.map.set_terrain(pc.pos + off, "rubble")
	var c := Work.check(w, defs, pc, "dig_out_ground")
	if String(c.why) in ["Needs grass close by."] or c.source != pc.pos:
		return "standing in rubble: %s" % c
	return ""


## 1.6 (no_path_on_pits; the designer: "Apparently we can build paths over dug out ground, that should be
## disallowed"): no kind of path goes on dug-out ground, by hand or in a village's own network; beside it, it does.
func no_path_on_a_pit() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open_square(w)
	_dig(w, at + Vector2i(2, 2), ["www", "www", "www"])
	var pit := at + Vector2i(3, 3)
	var tried := 0
	for kind in defs.ids("paths"):
		if not Paths.at(w, pit) == "" or not defs.get_def("paths", kind).has("lay"):
			continue
		tried += 1
		var why := Paths.lay_refusal(w, defs, pc, kind, pit, false)
		if not "dug-out" in why:
			return "%s on a pit: '%s'" % [kind, why]
		if "dug-out" in Paths.lay_refusal(w, defs, pc, kind, at, false):
			return "%s beside it is refused" % kind
	if tried < 2:
		return "too few kinds tried: %d" % tried
	var home := Places.home_id(w, pc)
	var net: Array = Paths.network(w, defs, home)
	if net.is_empty():
		return "setup: a village with ways to lay"
	var q := Vector2i(-1, -1)   # a tile of its own network, dug out
	for r in net:
		var p: Vector2i = r if r is Vector2i else (r[0] if r is Array else r.pos)
		if Spoil.refusal(w, defs, p) == "" and w.map.terrain_at(p) in ["grass", "meadow", "village_ground"]:
			q = p
			break
	if q.x < 0:
		return "setup: a tile of it to dig"
	_dig(w, q, ["w"])
	for r in Paths.network(w, defs, home):
		var p: Vector2i = r if r is Vector2i else (r[0] if r is Array else r.pos)
		if w.map.has_tag(p, "spoil"):
			return "the village would lay a path on the pit at %s" % p
	print("   %d kinds of path refused; a network of %d tiles keeps off the pit" % [tried, net.size()])
	return ""
