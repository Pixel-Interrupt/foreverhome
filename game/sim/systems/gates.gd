extends RefCounted
## 0.95 (the designer, 2026-12-19: "palisades and stone walls now block everyone's walking...
## a wooden gate and a stone gate, built on a wall tile or in a wall's line"): walls close their
## tiles to every walker (Map.walled, the route grid: Pathing; a step: Doors.wall_refusal), and a
## gate (`gate` in the data) opens its tile again to all but hostiles. This file keeps everyone
## from being walled in or out:
##  - `on_load`, once a land (stamp `gate095` on the homestead entity's `ai`, so both the whole
##    save and the sliced autosave carry it): a gate on every wall tile a road, a laid path, or a
##    ford runs over, and in every gap of up to GAP_MOST tiles between two stretches in one line
##    (a guard ring's gate, the road a village's walls were laid across: Layout.wall_site), each a
##    gate structure set down at once (wooden in a palisade's line, stone in a stone wall's);
##  - rings laid now (Mapgen's, Rings.ring) get their gate the same way (`fill_gaps`);
##  - `after_wall`: a village's own stretch of wall, built, has its gaps in line laid out as gate
##    plans the household builds (Priorities' standing plans); never at the player's home (theirs
##    to open where they like).
## Ties and cost: walls and gates are structures (World.index_structures builds the walled set as it
## builds bridges); the route grid is the shared one, patched in place. Nothing runs a tick: on
## load once, and when a wall is finished.

const Lazy := preload("res://sim/core/lazy.gd")

const STAMP := "gate095"
const GAP_MOST := 3
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## The gate kind for a wall kind: stone in stone, wooden otherwise.
static func gate_for(defs, wall_type: String) -> String:
	var t := wall_type
	var d: Dictionary = defs.get_def("structures", wall_type)
	if d.has("turned"):
		t = String(d.turned)
	var kind := "stone_gate" if t.begins_with("stone") else "wooden_gate"
	return kind if defs.has("structures", kind) else ""


## Once a land: gates where walls cross roads and paths, and in the gaps of walls in a line.
## Returns how many gates were set down.
static func on_load(world, defs) -> int:
	var home = world.entities.get(world.homestead)
	if home == null or int(home.ai.get(STAMP, 0)) == 1 or world.map == null:
		return 0
	home.ai[STAMP] = 1
	if not defs.has("structures", "wooden_gate"):
		return 0
	var n := crossings(world, defs) + fill_gaps(world, defs)
	if n > 0:
		world.index_structures(defs)
	return n


## A new world's land: nothing to convert (Mapgen laid its gates).
static func stamp(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[STAMP] = 1


## A gate on each wall tile a road, a laid path, or a ford runs over. Returns how many.
static func crossings(world, defs) -> int:
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	var m = world.map
	var n := 0
	for s in world.structures.duplicate():
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if not d.has("cover"):
			continue
		var fp: Array = d.footprint
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				if not m.in_bounds(p) or world.gate_at(p) != null or _has_gate(world, defs, p):
					continue
				var t := String(m.terrain_at(p))
				if t == "path" or t == "ford" or Paths.at(world, p) != "":
					_set_gate(world, defs, gate_for(defs, String(s.type)), p)
					n += 1
	return n


## Gates in every gap of up to GAP_MOST open tiles between two stretches of wall in one line (only
## stretches touching `area`, when given). `plans`: lay gate plans for the household to build
## rather than set gates down. Returns how many.
static func fill_gaps(world, defs, area := Rect2i(), plans := false, only = null) -> int:
	var m = world.map
	var n := 0
	var walls := []
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if d.has("cover") and (only == null or s == only):
			if area.size != Vector2i.ZERO and not area.grow(GAP_MOST + 1).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				continue
			walls.append(s)
	for s in walls:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var fp: Array = d.footprint
		var x0 := int(s.pos[0])
		var y0 := int(s.pos[1])
		var ends := []   # [the last tile, the way on]
		if int(fp[0]) >= int(fp[1]):
			ends = [[Vector2i(x0 + int(fp[0]) - 1, y0), Vector2i(1, 0)], [Vector2i(x0, y0), Vector2i(-1, 0)]]
		else:
			ends = [[Vector2i(x0, y0 + int(fp[1]) - 1), Vector2i(0, 1)], [Vector2i(x0, y0), Vector2i(0, -1)]]
		for e in ends:
			var gap := []
			var closed := false
			for k in range(1, GAP_MOST + 2):
				var p: Vector2i = e[0] + e[1] * k
				if m.walled(p) or world.gate_at(p) != null or _has_gate(world, defs, p) or _wall_at(world, defs, p):
					closed = true
					break
				gap.append(p)
			if not closed or gap.is_empty() or gap.size() > GAP_MOST:
				continue
			if not gap.all(func(p): return _open(world, defs, p)):
				continue
			for p in gap:
				if plans:
					var B = Lazy.l("res://sim/systems/building.gd")
					if B.placement_problem(world, defs, gate_for(defs, String(s.type)), p) == "":
						B.place(world, defs, gate_for(defs, String(s.type)), p)
						n += 1
				else:
					_set_gate(world, defs, gate_for(defs, String(s.type)), p)
					n += 1
	return n


## A wall's own tile (a structure with cover standing there, indexed or not).
static func _wall_at(world, defs, p: Vector2i) -> bool:
	var s = world.structure_at(p)
	return s != null and defs.get_def("structures", String(s.type)).has("cover")


static func _has_gate(world, defs, p: Vector2i) -> bool:
	for pl in world.plans:
		if int(pl.pos[0]) == p.x and int(pl.pos[1]) == p.y and bool(defs.get_def("structures", String(pl.type)).get("gate", false)):
			return true
	return false


## Open ground a gate may stand on: walkable, nothing standing or planned there.
static func _open(world, defs, p: Vector2i) -> bool:
	return world.map.walkable(p) and world.structure_at(p) == null and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) == null


static func _set_gate(world, defs, kind: String, p: Vector2i) -> void:
	if kind == "":
		return
	world.add_structure(defs, kind, p, 0.0, false)
	world._gate_at[p] = world.structures[-1]   # (indexed whole by the caller; seen at once by the next gap)


## 0.95: a village's stretch of wall just built: its gaps in line laid as gate plans for the household
## (Layout.wall_site leaves the road as the gap). Not at the player's home: the player opens theirs.
static func after_wall(world, defs, s: Dictionary) -> void:
	var sd: Dictionary = defs.get_def("structures", String(s.type))
	if not sd.has("cover") or sd.has("caps"):   # (1.5: a wall's post leaves no gap to gate)
		return
	var P = Lazy.l("res://sim/systems/places.gd")
	var pc = world.pc_entity() if world.entities.has(int(world.pc)) else null
	var home: String = P.home_id(world, pc) if pc != null else ""
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	if home != "" and P.on_outskirts(world, P.area(world, home), at):
		return
	fill_gaps(world, defs, Rect2i(), true, s)


## Every dwelling and store of each map place reachable on foot (a friend's way: walls shut, gates
## open) from the middle of its area: [[place, structure type, x, y], ...] of those not. For checks.
static func unreachable(world, defs) -> Array:
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	var P = Lazy.l("res://sim/systems/places.gd")
	var out := []
	for pl in world.map.places:
		var area: Rect2i = pl.area
		var mid := _free_near(world, area.get_center())
		if mid.x < 0:
			continue
		for s in P.in_area(world, area):
			var d: Dictionary = defs.get_def("structures", String(s.type))
			if int(d.get("capacity", 0)) <= 0 and not d.has("storage"):
				continue
			if bool(d.get("loose", false)):
				continue
			var spot := _beside(world, defs, s)
			if spot.x < 0:
				out.append([String(pl.id), String(s.type), int(s.pos[0]), int(s.pos[1])])
				continue
			if spot == mid:
				continue
			if Pathing.find(world.map, mid, spot).is_empty():
				out.append([String(pl.id), String(s.type), int(s.pos[0]), int(s.pos[1])])
	return out


static func _free_near(world, p: Vector2i) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if world.map.walkable(q) and not world.map.walled(q) and world.dwelling_at(q) == null:
					return q
	return Vector2i(-1, -1)


## A walkable, unwalled tile beside a structure's footprint, or (-1, -1).
static func _beside(world, defs, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	var r := Rect2i(int(s.pos[0]) - 1, int(s.pos[1]) - 1, int(fp[0]) + 2, int(fp[1]) + 2)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var q := Vector2i(x, y)
			if Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(q):
				continue
			if world.map.walkable(q) and not world.map.walled(q) and world.structure_at(q) == null:
				return q
	return Vector2i(-1, -1)
