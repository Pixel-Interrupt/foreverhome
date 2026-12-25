extends SceneTree
## 0.55 (F): the screen's groundwork made lazily and near people first (AI.prewarm; the spot
## masks a block at a time, Map.spot_mask_in; the drink spots a square at a time,
## AI._drink_square) gives the same answers as the whole-map caches did: the drink spot from
## every fifth tile is the 0.29 list's nearest-and-earliest; every block of every gathering tag's
## spot mask is the whole mask's; a search's list is the one the walk mask's scan makes; a world
## run with the groundwork done between its steps runs exactly as one without it.
## tests/test_prewarm055.py runs it:
##   godot --headless --path game --script res://tools/check_prewarm055.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Land := preload("res://sim/systems/land.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only: String = Args.parse().get("only", "")
	var failed := 0
	for name in ["drink_spots_by_square_are_the_list", "spot_mask_blocks_are_the_whole_mask", "a_search_lists_what_the_scan_lists",
			"the_ground_is_held_at_the_first_groundwork", "groundwork_is_for_those_near_first", "a_world_runs_the_same_with_it_or_without"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _clear() -> void:
	AI._candidates.clear()
	AI._drink_spots.clear()
	AI._drink_cells.clear()
	AI._drink_warm.clear()


func _world(p_seed := 5, with_people := true) -> World:
	_clear()
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	return w


## The 0.29 whole-map spot mask, worked out the old way from the tag and walk masks.
func _whole_spot_mask(m, tag: String) -> PackedByteArray:
	var mask: PackedByteArray = m.tag_mask(tag)
	var walk: PackedByteArray = m.walk_mask()
	var out := PackedByteArray()
	out.resize(m.cells.size())
	var w: int = m.width
	for y in m.height:
		for x in w:
			if walk[y * w + x] == 0:
				continue
			var hit := false
			for yy in range(maxi(0, y - 1), mini(m.height - 1, y + 1) + 1):
				for xx in range(maxi(0, x - 1), mini(w - 1, x + 1) + 1):
					if mask[yy * w + xx] != 0:
						hit = true
			if hit:
				out[y * w + x] = 1
	return out


## 0.29's _list_tag_spots over the walk mask (no spot mask), for comparison.
func _scan_list(w, from: Vector2i, tag: String, radius: int) -> Array:
	var out := []
	var m = w.map
	var mask: PackedByteArray = m.tag_mask(tag)
	var walk: PackedByteArray = m.walk_mask()
	for r in range(0, radius):
		for dy in range(-r, r + 1):
			var y := from.y + dy
			if y < 0 or y >= m.height:
				continue
			for dx in range(-r, r + 1):
				if absi(dy) != r and absi(dx) != r:
					continue
				var x := from.x + dx
				if x < 0 or x >= m.width or walk[y * m.width + x] == 0:
					continue
				var tagged := []
				for off in Work.AROUND:
					var q: Vector2i = Vector2i(x, y) + off
					if m.in_bounds(q) and mask[q.y * m.width + q.x] != 0:
						tagged.append(q)
				if not tagged.is_empty():
					out.append([Vector2i(x, y), tagged])
	return out


func drink_spots_by_square_are_the_list() -> String:
	var w := _world(5, false)
	var spots: Array = AI.all_drink_spots(w, defs)
	if spots.size() < 500:
		return "the map's drink spots: %d" % spots.size()
	var n := 0
	for y in range(0, w.map.height, 5):
		for x in range(0, w.map.width, 5):
			var from := Vector2i(x, y)
			var best := Vector2i(-1, -1)
			var best_d := 1e9
			for p in spots:   # the 0.48 scan: the nearest, the earliest among equals
				var d: float = absi(p.x - from.x) + absi(p.y - from.y)
				if d < best_d:
					best = p
					best_d = d
			var got := AI.nearest_drink_spot(w, defs, from)
			if got != best:
				return "from %s: %s by squares, %s by the list" % [from, got, best]
			n += 1
	# squares made only as searched: a search near water makes few
	_clear()
	AI.nearest_drink_spot(w, defs, w.pc_entity().pos)
	var made: int = AI._drink_cells[w.map_id].size()
	var all := ((w.map.width + 15) / 16) * ((w.map.height + 15) / 16)
	if made * 4 > all:
		return "one search near home made %d of %d squares" % [made, all]
	return ""


func spot_mask_blocks_are_the_whole_mask() -> String:
	var w := _world(5, false)
	var m = w.map
	AI.prewarm(w, defs)   # (the gathering tags)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for tag in AI._gather_tags:
		var whole := _whole_spot_mask(m, tag)
		var bw: int = (m.width + 15) / 16
		var bh: int = (m.height + 15) / 16
		var order := range(bw * bh)
		for i in range(order.size() - 1, 0, -1):   # in no particular order
			var j := rng.randi_range(0, i)
			var t = order[i]
			order[i] = order[j]
			order[j] = t
		var got := PackedByteArray()
		for b in order:
			got = m.spot_mask_in(tag, Rect2i((b % bw) * 16, (b / bw) * 16, 1, 1))
		if got != whole:
			return "%s: the blocks made one by one differ from the whole mask" % tag
		if m.spot_mask(tag) != whole:
			return "%s: the mask whole once every block is made" % tag
	# the land's squares count the same as the whole mask says
	var tag := "forest"
	var c := Land.cell_size(defs)
	for cxy in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(16, 1), Vector2i(13, 5)]:
		var cell: int = cxy.y * Land.STRIDE + cxy.x   # (0.56: a square's key is row x STRIDE + column)
		var x0: int = cxy.x * c
		var y0: int = cxy.y * c
		var n := 0
		var whole := _whole_spot_mask(m, tag)
		for y in range(y0, mini(m.height, y0 + c)):
			for x in range(x0, mini(m.width, x0 + c)):
				n += whole[y * m.width + x]
		if Land._count(w, defs, tag, cell, {}) != n:
			return "the land's square %d counts %d, the whole mask %d" % [cell, Land._count(w, defs, tag, cell, {}), n]
	return ""


func a_search_lists_what_the_scan_lists() -> String:
	var w := _world(5, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	AI.prewarm(w, defs)
	for k in 60:
		var from := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		var tag: String = AI._gather_tags[k % AI._gather_tags.size()]
		var radius: int = [AI.NEAR, AI.FAR_NEAR, 8][k % 3]
		var got: Array = AI._list_tag_spots(w, from, tag, radius)
		var want := _scan_list(w, from, tag, radius)
		if got != want:
			return "%s from %s within %d: %d listed, the scan %d" % [tag, from, radius, got.size(), want.size()]
	return ""


## The masks read the ground as the first groundwork found it, as 0.29's prewarm, which made
## them all there and then, did: a rock quarried after it is still rock to the masks.
func the_ground_is_held_at_the_first_groundwork() -> String:
	var w := _world(5, false)
	var m = w.map
	var before: PackedByteArray = m.cells.duplicate()
	AI.prewarm(w, defs)
	var rock := Vector2i(-1, -1)
	for i in m.cells.size():
		if m.terrain_ids[m.cells[i]] == "rock":
			rock = Vector2i(i % m.width, i / m.width)
			break
	Work.work_out(w, defs, rock)
	if m.terrain_at(rock) != "rubble":
		return "the rock is rubble now"
	var walk: PackedByteArray = m.walk_mask()
	if walk[rock.y * m.width + rock.x] != 0:
		return "the walk mask reads the ground as held (the rock unwalkable)"
	var per := PackedByteArray()
	for ok in m.walkable_by_terrain():
		per.append(1 if ok else 0)
	for i in before.size():
		if walk[i] != per[before[i]]:
			return "the walk mask is the held ground's at %d" % i
	return ""


func groundwork_is_for_those_near_first() -> String:
	var w := _world(5, true)
	var calls := 0
	while AI.prewarm(w, defs) and calls < 100000:
		calls += 1
	var pc = w.pc_entity()
	for e in w.living_people():
		if e.pos == null:
			continue
		var far: bool = e.tier >= 2 and maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) > AI.WARM_FAR
		for tag in AI._gather_tags:
			var key := "%s|%s|%d,%d|%d" % [w.map_id, tag, e.pos.x / 8, e.pos.y / 8, AI.NEAR]
			if not far and not AI._candidates.has(key):
				return "%s (tier %d) has no list for %s" % [e.name, e.tier, tag]
	var bw: int = (w.map.width + 15) / 16
	var bh: int = (w.map.height + 15) / 16
	var made: int = bw * bh - w.map._spot_done["forest"].count(0)
	if made >= bw * bh:
		return "the whole forest mask was made (%d blocks)" % made
	return ""


## The same world stepped a day twice: once with the groundwork done between steps (as the
## screen does in idle frames), once with none and the caches emptied. The saves are the same.
func a_world_runs_the_same_with_it_or_without() -> String:
	var digests := []
	for warm in [true, false]:
		var w := _world(5, true)
		w.checks = false
		var step := 0
		var end: int = w.time + 86400
		while w.time < end:
			Sim.step(w, defs)
			step += 1
			if warm and step % 7 == 0:
				for k in 5:
					AI.prewarm(w, defs)
		var d: Dictionary = Codec.to_dict(w, defs, "t")
		d.erase("saved_at_utc")   # (the clock on the wall)
		var text := JSON.stringify(d, " ", true)
		if Args.parse().has("dump"):
			var f := FileAccess.open(String(Args.parse()["dump"]) + ("_warm" if warm else "_cold") + ".json", FileAccess.WRITE)
			f.store_string(text)
			f.close()
		digests.append(text.md5_text())
	if digests[0] != digests[1]:
		return "a day with the groundwork and without differ: %s" % [digests]
	return ""
