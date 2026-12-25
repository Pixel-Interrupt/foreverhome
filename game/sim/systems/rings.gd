extends RefCounted
## 0.94 (the designer, 2026-12-19: "older saved worlds' guard villages get their palisade ring
## too, once"): a guard village of a map made before 0.94 is closed into the ring new maps lay
## (Mapgen's `_ring`): palisade round everything it has built but its fields, its sides whole
## three-tile stretches, one gate three tiles wide. Stretches already standing where a ring's
## stretch would go are kept and counted; of the rings a few tiles apart, the one with the fewest
## stretches that can't be walled, then the fewest to build, then the smallest, is laid. A stretch is
## never laid over anything standing or planned (a building, a field, a grave, a pile), and one that
## would is left open; a laid path or a ford under it counts against a ring, but a palisade is walked
## through out of a fight (0.50), so nothing laid is broken and nobody is walled in. Trees and
## thickets under a stretch are felled to grass, a stretch partly water or rock has those tiles made
## reeds or rubble and is walled, one all water or rock closes the ring of itself (the ground changed
## as worked ground is: `Work.work_out`, so a reload keeps it). The gate is where the map's road
## crosses the ring, else the side toward the village's fields. A guard village is one whose kind
## (the atlas's summary of the live map, else the kinds the map was made with) is guards.
## Run once a land: on loading a world whose cylinder is attached (Store._attach_atlas) and when a
## frozen land is made live again (Atlas.thaw), stamped `ring094` on the homestead entity; a map
## founded by this build is stamped as it is made (its rings are Mapgen's). No event: a quiet fix.
## Ties and cost: the map's places and kinds, structures and plans, the paths layer, worked ground,
## Cover's stretches (the walls raiders route round to the gate: Doors.route). Once a land, a few
## thousand candidate rings a guard village (~25 stretches each), then the walls added.

const Lazy := preload("res://sim/core/lazy.gd")
const Doors := preload("res://sim/systems/doors.gd")

const STAMP := "ring094"
const KIND := "guards"
const REACH := 6   # tiles a side may stand out from what it rings (as Mapgen's)

const OPEN := 0
const HOLE := 1      # something standing or planned on it: left open
const CLOSED := 2    # all water or rock: closed of itself
const MIXED := 3     # part water or rock: those tiles made walkable, and walled
const WALLED := 4    # a palisade already stands there, the same way


## Once a land: every guard village rung. [[place id, label, stretches laid, open, its rect], ...].
static func ensure(world, defs) -> Array:
	var home = world.entities.get(world.homestead)
	if home == null or int(home.ai.get(STAMP, 0)) == 1:
		return []
	home.ai[STAMP] = 1
	if not defs.has("structures", "palisade") or not defs.has("structures", "palisade_ns"):
		return []
	var out := []
	for pl in world.map.places:
		if kind_of(world, String(pl.id)) != KIND:
			continue
		var r := ring(world, defs, pl)
		if not r.is_empty():
			out.append([String(pl.id), String(pl.get("label", pl.id)), int(r.laid), int(r.holes), r.rect])
	if not out.is_empty():
		world.index_structures(defs)
	return out


## A new map founded by this build carries Mapgen's rings already.
static func stamp(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[STAMP] = 1


static func kind_of(world, pid: String) -> String:
	var kinds = {}
	if world.cell != "" and world.atlas.get("maps", {}).has(world.cell):
		kinds = world.atlas.maps[world.cell].get("kinds", {})
	if kinds.is_empty():
		kinds = world.made_kinds
	return String(kinds.get(pid, ""))


## One village rung: {laid, holes, rect, gate} or {} when no ring fits.
static func ring(world, defs, pl: Dictionary) -> Dictionary:
	var m = world.map
	var base: Rect2i = Rect2i(pl.get("base", pl.area))
	var box := Rect2i(base.get_center(), Vector2i.ONE).grow(4)
	var fields := []
	for s in world.structures:
		var sr := Doors.rect(defs, s)
		if not base.grow(2).intersects(sr):
			continue
		var ty := String(s.type)
		if ty == "field":
			fields.append(sr.get_center())
			continue
		if _left_out(defs, ty):
			continue
		box = box.merge(sr)
	var taken := _taken(world, defs)
	var paths: Dictionary = world.paths
	var lim := base.grow(REACH + 2)
	var best := Rect2i()
	var best_bad := 1 << 30
	for l in range(1, REACH + 1):
		for rr in range(1, REACH + 1):
			var x0 := box.position.x - l
			var wd := box.end.x + rr - x0
			if wd % 3 != 0:
				continue
			for t in range(1, REACH + 1):
				for b in range(1, REACH + 1):
					var y0 := box.position.y - t
					var ht := box.end.y + b - y0
					if (ht - 2) % 3 != 0:
						continue
					var r := Rect2i(x0, y0, wd, ht)
					if not lim.encloses(r) or r.position.x < 1 or r.position.y < 1 or r.end.x >= m.width - 1 or r.end.y >= m.height - 1:
						continue
					var nh := 0
					var build := 0
					var crossed := 0
					var gate_ok := false
					for seg in segments(r):
						var st := _state(world, defs, seg, taken)
						if st == HOLE:
							nh += 1
						elif st == OPEN or st == MIXED:
							build += 1
							if st == OPEN:
								gate_ok = true
							for p in seg[2]:
								if paths.has(p.y * m.width + p.x) or m.terrain_at(p) == "ford":
									crossed += 1
					if not gate_ok:
						continue
					var bad := nh * 100000 + crossed * 1000 + build * 10 + wd + ht
					if bad < best_bad:
						best_bad = bad
						best = r
	if best.size == Vector2i.ZERO:
		return {}
	var segs := segments(best)
	var toward := Vector2(base.get_center())
	if not fields.is_empty():
		var sum := Vector2.ZERO
		for f in fields:
			sum += Vector2(f)
		toward = sum / fields.size()
		toward = Vector2(base.get_center()) + (toward - Vector2(base.get_center())).normalized() * 40.0
	var gate := -1
	var road_gate := -1
	var gd := INF
	for i in segs.size():
		if _state(world, defs, segs[i], taken) != OPEN:
			continue
		for p in segs[i][2]:
			if road_gate < 0 and (m.terrain_at(p) == "path" or paths.has(p.y * m.width + p.x)):
				road_gate = i
		var d := Vector2(segs[i][2][1]).distance_to(toward)
		if d < gd:
			gd = d
			gate = i
	if road_gate >= 0:
		gate = road_gate
	var laid := 0
	var holes := 0
	for i in segs.size():
		if i == gate:
			continue
		var st := _state(world, defs, segs[i], taken)
		if st == HOLE:
			holes += 1
		if st != OPEN and st != MIXED:
			continue
		var Work = Lazy.l("res://sim/systems/work.gd")
		for p in segs[i][2]:
			var tid := String(m.terrain_at(p))
			if tid == "forest" or tid == "berry_thicket":
				Work.work_out(world, defs, p, "grass")
			elif tid == "stream":
				Work.work_out(world, defs, p, "reeds")
			elif tid == "rock":
				Work.work_out(world, defs, p, "rubble")
		world.add_structure(defs, String(segs[i][0]), segs[i][1], 0.0, false)
		laid += 1
	if gate >= 0 and defs.has("structures", "wooden_gate"):   # 0.95: the gate is a gate now (walls block walking)
		for p in segs[gate][2]:
			if m.walkable(p) and taken.get(p.y * m.width + p.x) == null:
				world.add_structure(defs, "wooden_gate", p, 0.0, false)
	return {"laid": laid, "holes": holes, "rect": best, "gate": segs[gate][2] if gate >= 0 else []}


## The stretches of a ring round r: [type, pos, tiles] each (Mapgen's order).
static func segments(r: Rect2i) -> Array:
	var out := []
	for y in [r.position.y, r.end.y - 1]:
		for x in range(r.position.x, r.end.x, 3):
			out.append(["palisade", Vector2i(x, y), [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 2, y)]])
	for x in [r.position.x, r.end.x - 1]:
		for y in range(r.position.y + 1, r.end.y - 1, 3):
			out.append(["palisade_ns", Vector2i(x, y), [Vector2i(x, y), Vector2i(x, y + 1), Vector2i(x, y + 2)]])
	return out


## What isn't rung: walls themselves, graves, ruins and sites, piles, plantings, boats, tents,
## bridges and lamps.
static func _left_out(defs, t: String) -> bool:
	var d: Dictionary = defs.get_def("structures", t)
	if d.has("cover") or d.has("finds") or d.has("grows") or d.has("raft") or d.has("tent") or d.has("lamp"):
		return true
	if bool(d.get("loose", false)) or bool(d.get("bridge", false)) or bool(d.get("grave", false)) or bool(d.get("ground_mark", false)):   # (0.96: a burial ground's marker)
		return true
	return t.begins_with("grave") or t == "ruin"


## Every tile something stands on or is planned on: tile index -> the structure (or plan) there.
static func _taken(world, defs) -> Dictionary:
	var out := {}
	var w: int = world.map.width
	for list in [world.structures, world.plans]:
		for s in list:
			var r := Doors.rect(defs, s)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					out[y * w + x] = s
	return out


static func _state(world, defs, seg: Array, taken: Dictionary) -> int:
	var m = world.map
	var natural := 0
	var walled := 0
	for p in seg[2]:
		var s = taken.get(p.y * m.width + p.x)
		if s != null:
			var st := String(s.type)
			if st == String(seg[0]) and Vector2i(int(s.pos[0]), int(s.pos[1])) == seg[1] and not s.has("delivered"):
				walled += 1
				continue
			return HOLE
		if not m.walkable(p):
			natural += 1
	if walled == seg[2].size():
		return WALLED
	if walled > 0:
		return HOLE
	return OPEN if natural == 0 else (CLOSED if natural == seg[2].size() else MIXED)
