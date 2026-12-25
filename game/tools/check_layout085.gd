extends SceneTree
## 0.85 (layout): where villages build (systems/layout.gd, Priorities.site_for, Priorities.plan's
## walls). Headless: the checks, the numbers, and pictures of each village (a tile 8 px: the ground,
## every building filled with its group's colour, what this run raised outlined in white, walls red,
## the map's own area outlined) into --shots.
##   godot --headless --path game --script res://tools/check_layout085.gd -- [--shots /abs/dir]
##       [--tag after] [--seed 5] [--years 10] [--only name,name] [--measure]
## --measure prints the numbers and writes the pictures without failing (it runs on an older tree
## too, with systems/layout.gd copied in for the groups, for a before-and-after).
## Fresh: a made map (`--seed`) founded, then at each village a run of buildings planned one after
## another through Priorities.plan (each raised at once), then walls with word of a band to the west.
## Skipped: the hand-made map founded and `--years` (10) skipped, as the households built.
## Colours: home tan, food green, industry blue, military purple, no group grey, walls red.
## tests/test_layout085.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")

const RUN := ["hut", "field", "field", "granary", "hut", "forge", "workshop", "field", "armoury", "watchtower",
		"hut", "drying_rack", "smokehouse", "loom", "storehouse", "field", "root_cellar", "training_yard",
		"hut", "infirmary", "well", "archery_butts", "hut", "field", "stone_house"]
const WALLS := 4
const PX := 8
const GROUP_COLOURS := {"home": Color("#d8a860"), "food": Color("#6ab04c"), "industry": Color("#4a7fd0"),
		"military": Color("#9a5ac8"), "": Color("#909090")}
const TERRAIN := {"grass": Color("#8fb05a"), "meadow": Color("#a8bd62"), "forest": Color("#2f5a2a"), "berry_thicket": Color("#5a4a3a"),
		"reeds": Color("#6f8f6a"), "stream": Color("#3a6fb0"), "ford": Color("#7fa6d0"), "path": Color("#c8a46a"),
		"rock": Color("#6a6a6a"), "rubble": Color("#8a8070"), "ore_outcrop": Color("#a0582a"), "village_ground": Color("#e2d6a8"),
		"fescue_sown": Color("#9ab060"), "fescue": Color("#b0c070")}

var defs: Defs
var args := {}
var shots := ""
var tag := "after"
var Layout = null


func _initialize() -> void:
	args = Args.parse()
	shots = String(args.get("shots", ""))
	tag = String(args.get("tag", "after"))
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	Layout = load("res://sim/systems/layout.gd")
	var failed := 0
	var names := ["groups_come_from_the_data", "a_fresh_village_fills_in_and_clusters", "walls_go_across_the_roads",
			"site_for_is_still_the_old_scan", "a_skipped_world_builds_inside", "it_costs_little"]
	for name in names:
		if args.has("only") and not name in String(args.only).split(","):
			continue
		var t := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + " (%d ms)" % (Time.get_ticks_msec() - t))
		if msg != "" and not args.has("measure"):
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(made := true) -> World:
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-12T00:00:00Z", true, {"map": "made"} if made else {})
	w._defs = defs
	return w


## The villages of a world: map places with people living there (not the hermit's).
func _villages(w: World) -> Array:
	var out := []
	for p in w.map.places:
		if String(p.id) == "hermitage" or String(p.get("kind", "")) == "hermitage":
			continue
		if not Places.members(w, String(p.id)).is_empty():
			out.append(String(p.id))
	return out


func _base(w: World, pid: String) -> Rect2i:
	return Places.base_area(w, pid)


## Plans `type` at `pid` through Priorities.plan (the household's own path) and raises it at once.
func _raise(w: World, pid: String, type: String) -> Dictionary:
	var people: Array = Places.members(w, pid)
	if people.is_empty():
		return {}
	var e = people[0]
	var all := []
	for id in defs.listed("structures"):
		if bool(defs.get_def("structures", id).get("build", {}).get("plan", false)):
			all.append(id)
	e.ai["plans"] = all
	e.skills["construction"] = maxf(30.0, float(e.skills.get("construction", 0.0)))
	var n: int = w.plans.size()
	var why: String = Priorities.plan(w, defs, e, type)
	if why != "" or w.plans.size() <= n:
		return {}
	var pl: Dictionary = w.plans[-1]
	w.plans.erase(pl)
	return w.add_structure(defs, String(pl.type), Vector2i(int(pl.pos[0]), int(pl.pos[1])))


func _rect(s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


func _is_wall(type: String) -> bool:
	var d: Dictionary = defs.get_def("structures", type)
	return float(d.get("effects", {}).get("defence", 0.0)) > 0.0 or bool(d.get("gate", false))   # (0.95: a gate stands where a wall crosses a road, by design)


## The gap between two footprints (0: touching), as the king walks.
func _gap(a: Rect2i, b: Rect2i) -> int:
	var dx := maxi(0, maxi(a.position.x - b.end.x, b.position.x - a.end.x) + 1)
	var dy := maxi(0, maxi(a.position.y - b.end.y, b.position.y - a.end.y) + 1)
	return maxi(dx, dy) - 1 if maxi(dx, dy) > 0 else 0


## The numbers for a village: {inside, rim, out, same, other, n} over `which` (the structures to
## judge; their neighbours are every grouped building of the village).
func _measure(w: World, pid: String, which: Array) -> Dictionary:
	var base := _base(w, pid)
	var inner := base.grow(-2)
	var all: Array = Places.in_area(w, Places.area(w, pid)).filter(func(s): return Layout.group(defs, String(s.type)) != "")
	var m := {"inside": 0, "rim": 0, "out": 0, "same": 0.0, "same_n": 0, "other": 0.0, "other_n": 0, "n": 0}
	for s in which:
		var g: String = Layout.group(defs, String(s.type))
		if g == "":
			continue
		m.n += 1
		var r := _rect(s)
		var c := r.position + r.size / 2
		if inner.has_point(c):
			m.inside += 1
		elif base.has_point(c):
			m.rim += 1
		else:
			m.out += 1
		var best_same := 1 << 30
		var best_other := 1 << 30
		for o in all:
			if int(o.id) == int(s.id):
				continue
			var d := _gap(r, _rect(o))
			if Layout.group(defs, String(o.type)) == g:
				best_same = mini(best_same, d)
			else:
				best_other = mini(best_other, d)
		if best_same < (1 << 30):
			m.same += best_same
			m.same_n += 1
		if best_other < (1 << 30):
			m.other += best_other
			m.other_n += 1
	m["same_mean"] = m.same / maxf(1.0, m.same_n)
	m["other_mean"] = m.other / maxf(1.0, m.other_n)
	return m


func _line(pid: String, m: Dictionary) -> String:
	return "%s: %d buildings, inside %d, rim %d, outside the map's area %d; gap to the nearest of its group %.2f (%d), of another %.2f" \
			% [pid, m.n, m.inside, m.rim, m.out, m.same_mean, m.same_n, m.other_mean]


## Walls: [across a road with the road as the gap, elsewhere].
func _walls(w: World, which: Array) -> Array:
	var across := 0
	var other := 0
	for s in which:
		if not _is_wall(String(s.type)):
			continue
		var r := _rect(s)
		var ends := [r.position - Vector2i(0, 1), r.position + Vector2i(0, r.size.y)] if r.size.x == 1 \
				else [r.position - Vector2i(1, 0), r.position + Vector2i(r.size.x, 0)]
		if ends.any(func(p): return w.map.in_bounds(p) and w.map.terrain_at(p) == "path"):
			across += 1
		else:
			other += 1
	return [across, other]


func _shot(w: World, pid: String, name: String, new_ids: Dictionary) -> void:
	if shots == "":
		return
	var look := Places.area(w, pid).grow(10).intersection(Rect2i(0, 0, w.map.width, w.map.height))
	var img := Image.create_empty(look.size.x * PX, look.size.y * PX, false, Image.FORMAT_RGB8)
	for y in look.size.y:
		for x in look.size.x:
			var p := look.position + Vector2i(x, y)
			var c: Color = TERRAIN.get(w.map.terrain_at(p), Color.MAGENTA)
			if not w.paths.is_empty() and String(w.paths.get(p.y * w.map.width + p.x, "")) != "":
				c = c.lerp(Color("#a07848"), 0.5)
			img.fill_rect(Rect2i(x * PX, y * PX, PX, PX), c)
	var base := _base(w, pid)
	var bo := (base.position - look.position) * PX
	_outline(img, Rect2i(bo, base.size * PX), Color("#202020"))
	for s in Places.in_area(w, Places.area(w, pid)):
		var r := _rect(s)
		if not look.encloses(r):
			continue
		var g: String = Layout.group(defs, String(s.type))
		var col: Color = Color("#d03030") if _is_wall(String(s.type)) else GROUP_COLOURS.get(g, Color("#909090"))
		var px := Rect2i((r.position - look.position) * PX, r.size * PX)
		img.fill_rect(px.grow(-1), col)
		_outline(img, px.grow(-1), Color.WHITE if new_ids.has(int(s.id)) else Color("#303030"))
	img.save_png(shots.path_join("%s_%s_%s.png" % [name, pid, tag]))


func _outline(img: Image, r: Rect2i, c: Color) -> void:
	if r.size.x <= 0 or r.size.y <= 0:
		return
	img.fill_rect(Rect2i(r.position, Vector2i(r.size.x, 1)), c)
	img.fill_rect(Rect2i(r.position + Vector2i(0, r.size.y - 1), Vector2i(r.size.x, 1)), c)
	img.fill_rect(Rect2i(r.position, Vector2i(1, r.size.y)), c)
	img.fill_rect(Rect2i(r.position + Vector2i(r.size.x - 1, 0), Vector2i(1, r.size.y)), c)


# --- the checks --------------------------------------------------------------------------------

func groups_come_from_the_data() -> String:
	var want := {"hut": "home", "stone_house": "home", "field": "food", "granary": "food", "drying_rack": "food",
			"smokehouse": "food", "forge": "industry", "workshop": "industry", "loom": "industry",
			"armoury": "military", "watchtower": "military", "training_yard": "military", "archery_butts": "military",
			"palisade": "", "palisade_ns": "", "grave_marker": "", "standing_torch": ""}
	for t in want:
		if defs.has("structures", t) and Layout.group(defs, t) != want[t]:
			return "%s is in group \"%s\", not \"%s\"" % [t, Layout.group(defs, t), want[t]]
	var by := {}
	for id in defs.listed("structures"):
		var g: String = Layout.group(defs, id)
		if not by.has(g):
			by[g] = []
		by[g].append(id)
	for g in by:
		print("  %s: %s" % [g if g != "" else "(none)", ", ".join(PackedStringArray(by[g]))])
	return ""


func a_fresh_village_fills_in_and_clusters() -> String:
	var w := _world()
	var tot := {"n": 0, "inside": 0, "rim": 0, "out": 0, "same": 0.0, "same_n": 0, "other": 0.0, "other_n": 0}
	var raised := 0
	for pid in _villages(w):
		var new_ids := {}
		var made := []
		for type in RUN:
			if not defs.has("structures", type):
				continue
			var s := _raise(w, pid, type)
			if not s.is_empty():
				new_ids[int(s.id)] = true
				made.append(s)
		raised += made.size()
		var m := _measure(w, pid, made)
		print("  " + _line(pid, m))
		for k in ["n", "inside", "rim", "out", "same", "same_n", "other", "other_n"]:
			tot[k] += m[k]
		_shot(w, pid, "fresh", new_ids)
	var same := float(tot.same) / maxf(1.0, tot.same_n)
	var other := float(tot.other) / maxf(1.0, tot.other_n)
	var non_field: int = tot.n
	print("  ALL: %d raised, %d grouped: inside %d, rim %d, outside %d; nearest of its group %.2f, of another %.2f" % [raised, tot.n, tot.inside, tot.rim, tot.out, same, other])
	if tot.n < 20:
		return "only %d buildings raised" % tot.n
	if float(tot.inside) < 0.3 * non_field:
		return "only %d of %d inside the village" % [tot.inside, non_field]
	if same > other + 0.5:
		return "a building is no nearer its own group (%.2f) than another (%.2f)" % [same, other]
	return ""


func walls_go_across_the_roads() -> String:
	var w := _world()
	var done := 0
	var bad := []
	var first_ok := 0
	var with_roads := 0
	for pid in _villages(w):
		var home := Places.area(w, pid)
		var ex: Array = Layout.exits(w, home)
		var mid := home.get_center()
		var trouble := mid + Vector2i(-40, 0)
		# 0.94: a guard village is made inside a palisade ring with its gate: it wants no more
		var ringed := false
		for s0 in w.structures:
			if _is_wall(String(s0.type)) and home.grow(8).has_point(Vector2i(int(s0.pos[0]), int(s0.pos[1]))):
				ringed = true
				break
		if ringed:
			print("  %s: walled already (a guard village's ring)" % pid)
			continue
		for e in Places.members(w, pid):
			e.ai["news"] = [{"k": "band", "t": w.time, "x": trouble.x, "y": trouble.y, "p": "", "id": "band|layout"}]
		var new_ids := {}
		var made := []
		for i in WALLS + 2:   # (as the household wants them, warned: Buildings.want)
			var bw: Dictionary = Buildings.want(w, defs, pid, home, Places.members(w, pid), true)
			if bw.is_empty() or not _is_wall(String(bw.type)):
				break
			var s := _raise(w, pid, String(bw.type))
			if s.is_empty():
				break
			new_ids[int(s.id)] = true
			made.append(s)
		done += made.size()
		var aw := _walls(w, made)
		print("  %s: %d roads leave it, %d stretches: %d across a road, %d elsewhere%s" % [pid, ex.size(), made.size(), aw[0], aw[1],
				(": " + ", ".join(PackedStringArray(made.map(func(s): return "%s@%s" % [s.type, s.pos]))))])
		if ex.size() > 0:
			with_roads += 1
			if aw[1] > 0:
				bad.append(pid)
			# the first gate is on the road nearest the trouble (to the west)
			var near: Dictionary = ex[0]
			for e2 in ex:
				if (e2.at - trouble).length_squared() < (near.at - trouble).length_squared():
					near = e2
			if not made.is_empty() and (_rect(made[0]).get_center() - near.at).length() <= 10.0:
				first_ok += 1
		_shot(w, pid, "walls", new_ids)
	print("  %d stretches raised; %d villages with roads, the first gate toward the trouble at %d" % [done, with_roads, first_ok])
	if with_roads == 0:
		return "no village has a road leaving it"
	if not bad.is_empty():
		return "walls off the roads at %s" % [bad]
	if first_ok < with_roads:
		return "the first gate was toward the trouble at only %d of %d" % [first_ok, with_roads]
	return ""


## Priorities.site_for's corner sums pick what the tile-by-tile scan picks (check_snap047 holds it
## on more; here on the made map's villages, fresh and with a village grown).
func site_for_is_still_the_old_scan() -> String:
	var w := _world()
	var n := 0
	for round in 2:
		for pid in _villages(w):
			var home := Places.area(w, pid)
			for type in ["hut", "field", "forge", "drying_rack", "well", "training_yard"]:
				var fast: Vector2i = Priorities.site_for(w, defs, home, type)
				var slow: Vector2i = Priorities._site_for_slow(w, defs, home, type)
				n += 1
				if fast != slow:
					return "%s %s: %s, the old scan %s" % [pid, type, fast, slow]
			if round == 0:
				for type in RUN.slice(0, 8):
					_raise(w, pid, type)
	print("  %d sites compared" % n)
	return ""


func a_skipped_world_builds_inside() -> String:
	var w := _world(false)   # (the hand-made map: four places, a year in seconds; a made map's eleven villages take minutes a year)
	var before := {}
	for s in w.structures:
		before[int(s.id)] = true
	var years := int(args.get("years", "10"))
	var t := Time.get_ticks_msec()
	Skip.begin(w, defs)
	Skip.run(w, defs, years * Clock.year_days(defs.config.calendar))
	print("  %d years skipped in %d ms" % [years, Time.get_ticks_msec() - t])
	var tot := {"n": 0, "inside": 0, "rim": 0, "out": 0, "same": 0.0, "same_n": 0, "other": 0.0, "other_n": 0}
	var on_road := []
	for pid in _villages(w):
		var new_ids := {}
		var made := []
		for s in Places.in_area(w, Places.area(w, pid)):
			if not before.has(int(s.id)):
				new_ids[int(s.id)] = true
				made.append(s)
		for s in made:
			var r := _rect(s)
			for dy in r.size.y:
				for dx in r.size.x:
					if w.map.terrain_at(r.position + Vector2i(dx, dy)) == "path" and not _is_wall(String(s.type)) and not "%s@%s" % [s.type, s.pos] in on_road:
						on_road.append("%s@%s" % [s.type, s.pos])
		var m := _measure(w, pid, made)
		var aw := _walls(w, made)
		print("  " + _line(pid, m) + "; walls %d across a road, %d elsewhere" % aw)
		for k in ["n", "inside", "rim", "out", "same", "same_n", "other", "other_n"]:
			tot[k] += m[k]
		_shot(w, pid, "skipped", new_ids)
	var same := float(tot.same) / maxf(1.0, tot.same_n)
	var other := float(tot.other) / maxf(1.0, tot.other_n)
	print("  ALL: %d grouped built: inside %d, rim %d, outside %d; nearest of its group %.2f, of another %.2f" % [tot.n, tot.inside, tot.rim, tot.out, same, other])
	if not on_road.is_empty():
		return "built on a road: %s" % [on_road]
	return ""


## A site at a grown village: the cost of a call (only ever when a plan is chosen).
func it_costs_little() -> String:
	var w := _world()
	var vs := _villages(w)
	for type in RUN.slice(0, 12):
		_raise(w, vs[0], type)
	var home := Places.area(w, vs[0])
	var t := Time.get_ticks_usec()
	var k := 0
	for i in 5:
		for type in ["hut", "field", "forge", "armoury"]:
			Priorities.site_for(w, defs, home, type)
			k += 1
	var each := float(Time.get_ticks_usec() - t) / 1000.0 / k
	var t2 := Time.get_ticks_usec()
	var walls := 0
	for i in 5:
		Layout._wall_memo = {}
		walls += 1 if Layout.wall_site(w, defs, home, "palisade", Places.members(w, vs[0])).has("type") else 0
	var wall_each := float(Time.get_ticks_usec() - t2) / 1000.0 / 5.0
	print("  site_for %.2f ms a call at %s (%s), a wall's site %.2f ms" % [each, vs[0], home.size, wall_each])
	return ""
