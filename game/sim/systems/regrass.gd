extends RefCounted
## 0.93: a one-off for the designer's world (the designer, 2026-12-17: empty villages still lay brown).
## On the first load of each land's world by a build from 0.93 (Codec.from_dict, a save from before
## 0.93 that has no `grass093` stamp: every save since carries it), every village on that map (a map
## place) with nobody living there has its brown ground turned to grass: the village earth (terrain
## `village_ground`, the map's village green) and the trodden paths feet wore (the worn kind of the
## paths layer, and their footfall). Kept as it is: a laid earth or stone path and the ground under
## it, and the ground under anything standing (buildings, fields, graves, ruins) or planned; the map's
## roads; any tile inside the area of a village someone still lives in. The ground is changed as
## worked ground is (`Map.set_terrain`, kept in the homestead entity's `ai.worked`, so a reload puts
## it back: Work.reapply_worked), with no event for it. The live land runs it at start-up; a land left
## frozen in the atlas runs it when it is next loaded (crossed back to), its first load by a 0.93
## build. Villages with people are untouched. Ties and cost: worked ground, the paths layer, Places'
## members; one pass over each empty village's area, once a land.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const FROM := "village_ground"
const TO := "grass"


## The empty villages' brown ground grassed: [[place id, its label, tiles changed], ...] for every
## village it changed anything in.
static func grass_empty(world, defs) -> Array:
	var out := []
	var m = world.map
	if m == null or m.places.is_empty() or m.terrain_ids.find(TO) < 0:
		return out
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Children = Lazy.l("res://sim/systems/children.gd")
	var worn := String(Paths.cfg(defs).worn)
	var lived := {}   # place id -> true: someone lives there
	for c in Children.all(world):
		if c.alive:
			lived[Places.home_id(world, c)] = true
	var kept_areas := []
	for pl in m.places:
		var pid := String(pl.id)
		if not Places.members(world, pid).filter(func(o): return o.alive).is_empty():
			lived[pid] = true
		if lived.has(pid):
			kept_areas.append(Rect2i(pl.area))
	var from_i: int = m.terrain_ids.find(FROM)
	var old_key: String = m.route_key()
	var changed := []
	var home = world.entities.get(world.homestead)
	var worked: Array = home.ai.get("worked", []) if home != null else []
	for pl in m.places:
		var pid := String(pl.id)
		if lived.has(pid):
			continue
		var a: Rect2i = Rect2i(pl.area).intersection(Rect2i(0, 0, m.width, m.height))
		var n := 0
		for y in range(a.position.y, a.end.y):
			for x in range(a.position.x, a.end.x):
				var p := Vector2i(x, y)
				if kept_areas.any(func(r: Rect2i): return r.has_point(p)):
					continue
				if world.structure_at(p) != null or Building.plan_at(world, defs, p) != null:
					continue
				var i: int = y * m.width + x
				var k = world.paths.get(i)
				if k != null and String(k) != worn:
					continue   # a laid path, and the ground under it
				var did := false
				if k != null:
					Paths.set_kind(world, defs, p, "")
					did = true
				world.trodden.erase(i)
				if world.footfall.has(i):
					world.footfall.erase(i)
				if from_i >= 0 and m.cells[i] == from_i:
					m.set_terrain(p, TO)
					worked.append("%d,%d,%s" % [x, y, TO])
					changed.append(p)
					did = true
				if did:
					n += 1
		if n > 0:
			out.append([pid, String(pl.get("label", pid)), n])
	if home != null and not changed.is_empty():
		home.ai["worked"] = worked
	if not changed.is_empty():
		Lazy.l("res://sim/systems/pathing.gd").patch_tiles(m, changed, old_key)
	return out
