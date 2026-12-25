extends SceneTree
## 0.96: the burial ground shown and movable (sim/systems/graves.gd, the marker and move_graves), and
## Oaksingers' forest paths (sim/systems/paths.gd, sings_way / sing_aside).
## A: a ground chosen gets its marker on its middle (never a grave's slot; at founding any ground
## already chosen is marked); an older world's grounds are marked once on load, behind `mark096`;
## the marker is no building (not of the village, not taken down, picked up, or burned); the head
## moves the ground (0.97: a plan worked to its end; the graves and the buried with it, the marker, the plans on them); a non-head
## and bad ground are refused, in the sim; a reload goes on the same; the designer's world gets a
## marker on every ground and one ground moved once by its head.
## B: an oaksinger lays a forest path through living woods by singing (no felling, no wood, no
## covenant broken; the tile forest floor); laid as you walk the same; someone who can't sing still
## has to fell; a villager oaksinger lays a planned forest path through the woods by singing, with
## no axe; a woods village with an oaksinger routes its forest paths through the trees, and only its
## singers take those tiles.
## tests/test_burial096.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...`; `-- --playtest <world.json>` (its atlas.json and maps/ beside it).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Building := preload("res://sim/systems/building.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Work := preload("res://sim/systems/work.gd")
const Store := preload("res://sim/save/store.gd")

var defs: Defs
var playtest := ""
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = ProjectSettings.globalize_path("user://check_burial096")
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["a_chosen_ground_gets_its_marker", "founding_marks_a_ground_already_chosen", "older_worlds_marked_once_on_load",
			"the_marker_is_no_building", "the_head_moves_the_ground", "refused_in_the_sim", "a_reload_goes_on_the_same",
			"an_oaksinger_sings_a_forest_path", "laid_as_you_walk_too", "a_forest_path_sings_a_sapling_aside", "a_non_singer_still_fells",
			"a_villager_sings_a_planned_way", "a_woods_village_sings_its_own_ways", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


## The hand-made map (the homestead: the player, Hale, and Tamsin), as check_grave045's, in summer.
func _world_a(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


## Where two forms first differ (for the messages).
func _diff(a: String, b: String) -> String:
	for i in mini(a.length(), b.length()):
		if a[i] != b[i]:
			return "at %d: ...%s... | ...%s..." % [i, a.substr(maxi(0, i - 160), 240), b.substr(maxi(0, i - 160), 240)]
	return "lengths %d / %d" % [a.length(), b.length()]


func _run(w: World, seconds: int) -> void:
	var stop := w.time + seconds
	while w.time < stop:
		Sim.step(w, defs)


func _pe(w: World, place: String):
	return w.entities.get(int(w.place_ids.get(place, -1)))


func _markers(w: World) -> Array:
	return w.structures.filter(func(s): return String(s.type) == Graves.MARKER)


func _graves(w: World) -> Array:
	return w.structures.filter(func(s): return Graves.is_grave(defs, s))


## The player's home with a burial ground: one of its villagers buried in it (the day step's way: a
## housemate lives on to see to it), and `n` - 1 more stones raised in its next slots.
func _ground_with_dead(w: World, n: int) -> String:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	for m in Places.members(w, home).duplicate():
		if m.id != w.pc and m.alive and m.kind == "person":
			Needs.die(w, defs, m, "food")
			break
	w.time += Graves.BURY_AFTER_DAYS * Clock.DAY
	w.skipping = true
	Graves.day(w, defs)
	w.skipping = false
	for k in n - 1:
		var at := Graves.ground_slot(w, defs, home)
		if at.x >= 0:
			w.add_structure(defs, "headstone", at)
	return home


## The player made head of their home.
func _make_head(w: World, home: String) -> void:
	var pc = w.pc_entity()
	_pe(w, home).ai["head"] = pc.id


## A tile for the home's marker the ground may move to ("" refusal), nearest the home's middle first, or (-1, -1).
func _good_spot(w: World, home: String) -> Vector2i:
	var pe = _pe(w, home)
	var c := Places.area(w, home).get_center()
	var cur := Graves.marker_tile(pe)
	for r in range(4, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := c + Vector2i(dx, dy)
				if (t - cur).length() < 3.0:
					continue
				if Graves.site_refusal(w, defs, home, t) == "":
					return t
	return Vector2i(-1, -1)


func a_chosen_ground_gets_its_marker() -> String:
	var w := _world_a()
	if not _markers(w).is_empty():
		return "a new world has %d markers before any ground" % _markers(w).size()
	var home := _ground_with_dead(w, 2)
	var pe = _pe(w, home)
	if not pe.ai.has("graves_rows"):
		return "no ground chosen"
	var mk = Graves.marker_of(w, home)
	if mk == null or _markers(w).size() != 1:
		return "%d markers, of %s: %s" % [_markers(w).size(), home, mk]
	var t := Graves.marker_tile(pe)
	if Vector2i(int(mk.pos[0]), int(mk.pos[1])) != t or w.structure_at(t) != mk:
		return "the marker at %s, the middle %s" % [mk.pos, t]
	var r := Graves.ground_rect(pe)
	if r.get_center() != t and r.get_center() != t + Vector2i(1, 1):
		print("  (middle %s, the block %s)" % [t, r])
	if t in Graves.slots(pe):
		return "the marker's tile %s is a grave's slot" % t
	for rows in [1, 2, 3, 4, 5, 12]:   # never a slot, whatever the rows
		pe.ai["graves_rows"] = rows
		if Graves.marker_tile(pe) in Graves.slots(pe) or not Graves.ground_rect(pe).has_point(Graves.marker_tile(pe)):
			return "%d rows: the middle %s is a slot or outside" % [rows, Graves.marker_tile(pe)]
	pe.ai["graves_rows"] = Graves.BLOCK_ROWS
	if _graves(w).size() != 2:
		return "%d graves" % _graves(w).size()
	# fill the block: the marker's tile is never taken, and a full ground's next block takes the marker
	var free: int = int(Graves.ground_counts(w, defs, home)[1])
	if free != Graves.COLS * Graves.BLOCK_ROWS - 2:
		return "free %d" % free
	for k in free:
		var at := Graves.ground_slot(w, defs, home)
		if at.x < 0 or at == t:
			return "slot %d at %s (marker %s)" % [k, at, t]
		w.add_structure(defs, "grave_marker", at)
	var old := Graves.ground_rect(pe)
	var nxt := Graves.ground_slot(w, defs, home)
	if nxt.x < 0:
		print("  (no room for a second block)")
		return ""
	mk = Graves.marker_of(w, home)
	if Graves.ground_rect(pe) == old or mk == null or Vector2i(int(mk.pos[0]), int(mk.pos[1])) != Graves.marker_tile(pe) or _markers(w).size() != 1:
		return "a full ground's next block: marker %s, middle %s, %d markers" % [mk, Graves.marker_tile(pe), _markers(w).size()]
	print("  (%s: marker at %s; the next block's at %s)" % [home, t, Graves.marker_tile(pe)])
	return ""


func founding_marks_a_ground_already_chosen() -> String:
	var w := _world_a()
	var home := Places.home_id(w, w.pc_entity())
	var g := Graves.choose_ground(w, defs, home)
	if g.is_empty():
		return "no ground to choose"
	var pe = _pe(w, home)
	pe.ai["graves_at"] = [g.at.x, g.at.y]
	pe.ai["graves_rows"] = int(g.rows)
	pe.ai["graves_dir"] = int(g.dir)
	if Graves.mark_all(w, defs) != 1 or Graves.marker_of(w, home) == null:
		return "mark_all set none"
	if Graves.mark_all(w, defs) != 0 or _markers(w).size() != 1:
		return "mark_all again set another"
	return ""


func older_worlds_marked_once_on_load() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 2)
	var mk = Graves.marker_of(w, home)
	if mk == null:
		return "no marker"
	w.structures.erase(mk)   # as a world from before markers
	w.index_structures(defs)
	var d := Codec.to_dict(w, defs, "0.95.0")
	if not d.has("mark096"):
		return "Codec.to_dict writes no mark096"
	d.erase("mark096")
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	if _markers(w2).size() != 1 or Graves.marker_of(w2, home) == null:
		return "loaded: %d markers" % _markers(w2).size()
	var w3 := _reload(w2)
	if _markers(w3).size() != 1:
		return "reloaded: %d markers" % _markers(w3).size()
	if _form(w2) != _form(w3):
		return "the reload differs: " + _diff(_form(w2), _form(w3))
	# stamped: a marker gone is not put back on load (once, as the rule is)
	var m3 = Graves.marker_of(w3, home)
	w3.structures.erase(m3)
	w3.index_structures(defs)
	var w4 := _reload(w3)
	if not _markers(w4).is_empty():
		return "stamped, a marker was set again"
	return ""


func the_marker_is_no_building() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 1)
	var mk = Graves.marker_of(w, home)
	var t := Vector2i(int(mk.pos[0]), int(mk.pos[1]))
	if not Places.grows(defs, Graves.MARKER).is_empty():
		return "Places.grows counts it"
	if Graves.village(w, defs, home).has_point(t):
		return "the village takes it in (%s)" % Graves.village(w, defs, home)
	var pc = w.pc_entity()
	pc.pos = t + Vector2i(1, 0)
	var dw: String = Dismantle.refusal(w, defs, pc, mk)
	var dt: String = Dismantle.dismantle(w, defs, pc, mk)
	if dt == "" or Graves.marker_of(w, home) == null:
		return "taken down (%s / %s)" % [dw, dt]
	if Graves.pick_up(w, defs, pc, mk) == "" or Graves.marker_of(w, home) == null:
		return "picked up"
	if not "ground_mark" in Burning.NOT_BURNABLE:
		return "burnable"
	if Building.placement_problem(w, defs, "campfire", t + Vector2i(0, 1)) == "":
		return "a campfire beside the marker is allowed"
	if Graves.is_grave(defs, mk) or not Graves.is_marker(defs, mk):
		return "is_grave / is_marker wrong"
	return ""


func the_head_moves_the_ground() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 2)
	_make_head(w, home)
	var pc = w.pc_entity()
	if Places.head_of(w, defs, home) != pc:
		return "the player isn't head"
	var pe = _pe(w, home)
	var before := {}
	for s in _graves(w):
		before[int(s.id)] = Vector2i(int(s.pos[0]), int(s.pos[1]))
	var buried := w.entity_ids().filter(func(id): return not w.entities[id].alive and w.entities[id].ai.has("grave") and int(w.entities[id].ai.grave) > 0)
	if buried.size() != 1:
		return "%d buried" % buried.size()
	var old_rect := Graves.ground_rect(pe)
	var spot := _good_spot(w, home)
	if spot.x < 0:
		return "no spot to move it to"
	var why := Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y})
	if why != "":
		return "refused: " + why
	if Graves.ground_rect(pe) != old_rect or Graves.move_plan_of(w, home) == null:   # 0.97: a plan first, worked like building
		return "moved at once, or no plan (ground %s, was %s)" % [Graves.ground_rect(pe), old_rect]
	why = _finish_move(w, home, pc)
	if why != "":
		return why
	var by := Graves.ground_rect(pe).position - old_rect.position
	if Graves.marker_tile(pe) != spot or Graves.ground_rect(pe).size != old_rect.size:
		return "the ground's middle %s, wanted %s" % [Graves.marker_tile(pe), spot]
	for s in _graves(w):
		if Vector2i(int(s.pos[0]), int(s.pos[1])) != before[int(s.id)] + by:
			return "grave %d at %s, was %s, by %s" % [s.id, s.pos, before[int(s.id)], by]
	for id in buried:
		var g = Graves.grave_of(w, w.entities[id])
		if g == null or not Graves.ground_rect(pe).has_point(Vector2i(int(g.pos[0]), int(g.pos[1]))):
			return "%s's grave not in the new ground" % w.entities[id].name
	var mk = Graves.marker_of(w, home)
	if mk == null or Vector2i(int(mk.pos[0]), int(mk.pos[1])) != spot or w.structure_at(spot) != mk or _markers(w).size() != 1:
		return "the marker %s" % [mk]
	for p in before.values():
		var s = w.structure_at(p)
		if s != null and Graves.is_grave(defs, s) and not Graves.ground_rect(pe).has_point(p):
			return "a grave left at %s" % p
	var ev = w.events[-1] if not w.events.is_empty() else {}
	var found := false
	for e in w.events:
		if e.kind == "graves_moved" and int(e.data.get("by", -1)) == pc.id and int(e.data.get("graves", 0)) == 2:
			found = true
	if not found:
		return "no graves_moved event (last %s)" % [ev]
	# the next burial goes into the moved ground
	var at := Graves.ground_slot(w, defs, home)
	if at.x < 0 or not Graves.ground_rect(pe).has_point(at) or at == spot:
		return "the next slot %s" % at
	print("  (%s: moved by %s to %s; area %s, village %s, ground was %s)" % [home, by, spot, Places.area(w, home), Graves.village(w, defs, home), old_rect])
	return ""


## 0.97: the move's plan worked to its end by `who` (an hour's labour at a time).
func _finish_move(w: World, home: String, who) -> String:
	var pl = Graves.move_plan_of(w, home)
	if pl == null:
		return "no move plan"
	for k in 200:
		if Graves.move_plan_of(w, home) == null:
			return ""
		Building.add_labour(w, defs, who, pl, Clock.HOUR)
	return "the move's plan never finished"


func refused_in_the_sim() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 1)
	var pc = w.pc_entity()
	var pe = _pe(w, home)
	var other = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.alive and m.kind == "person":
			other = m
			break
	pe.ai["head"] = other.id
	var spot := _good_spot(w, home)
	var why := Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y})
	if not why.begins_with("Only the head of"):
		return "a non-head: '%s'" % why
	_make_head(w, home)
	var c := Places.area(w, home).get_center()
	why = Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": c.x, "y": c.y})
	if why == "" or not (why.contains("village") or why.contains("in the way") or why.contains("open ground")):
		return "in the middle of the village: '%s'" % why
	var water := Vector2i(-1, -1)
	for y in range(c.y - 16, c.y + 17):
		for x in range(c.x - 16, c.x + 17):
			var p := Vector2i(x, y)
			if water.x < 0 and w.map.in_bounds(p) and (w.map.has_tag(p, "water") or w.map.has_tag(p, "forest")) and not Graves.block_at(pe, p).grow(Graves.MARGIN).intersects(Graves.village(w, defs, home)):
				water = p
	if water.x >= 0:
		why = Graves.site_refusal(w, defs, home, water)
		if why == "":
			return "on water or woods at %s: allowed" % water
		print("  (water or woods at %s: %s)" % [water, why])
	var far := Places.area(w, home).get_center() + Vector2i(60, 0)
	why = Graves.site_refusal(w, defs, home, far)
	if why == "":
		return "far away allowed"
	var none := ""
	for pl in w.map.places:
		var ope = _pe(w, String(pl.id))
		if ope != null and not ope.ai.has("graves_rows"):
			none = String(pl.id)
			break
	if none != "":
		why = Graves.move_refusal(w, defs, pc, none, spot)
		if not why.contains("no burial ground"):
			return "a place with no ground: '%s'" % why
	return ""


func a_reload_goes_on_the_same() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 2)
	_make_head(w, home)
	var spot := _good_spot(w, home)
	if Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y}) != "":
		return "refused"
	var w2 := _reload(w)
	if _form(w) != _form(w2):
		return "the reloaded form differs: " + _diff(_form(w), _form(w2))
	_run(w, 2 * Clock.HOUR)
	_run(w2, 2 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "the forms went on differently"
	for ww in [w, w2]:   # 0.97: the move is a plan; worked to its end in both, alike
		var why := _finish_move(ww, home, ww.pc_entity())
		if why != "":
			return why
	if _form(w) != _form(w2):
		return "the finished moves differ: " + _diff(_form(w), _form(w2))
	var mk = Graves.marker_of(w2, home)
	if mk == null or Vector2i(int(mk.pos[0]), int(mk.pos[1])) != spot:
		return "the reloaded marker %s" % [mk]
	return ""


# --- B: oaksingers' forest paths -------------------------------------------------------------------

## A living tree (woods, not felled) within the bounds of `home`, as near its middle as there is, with
## open walkable ground beside it, or (-1, -1).
func _tree_in_bounds(w: World, home: String) -> Vector2i:
	var c := Places.area(w, home).get_center()
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := c + Vector2i(dx, dy)
				if Oaksong.tree_ok(w, defs, t) and w.map.walkable(t) and Paths.at(w, t) == "" and Covenant.bounds_at(w, t) == home:
					return t
	return Vector2i(-1, -1)


func _pack_count(e) -> int:
	var n := 0
	for st in e.inventory:
		n += int(st.qty)
	return n


func _broken_by(w: World, id: int) -> int:
	var n := 0
	for e in w.events:
		if e.kind == "covenant_broken" and not e.who.is_empty() and int(e.who[0]) == id:
			n += 1
	return n


func an_oaksinger_sings_a_forest_path() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	_pe(w, home).ai[Covenant.KEY] = {"id": "no_felling", "by": -1}
	var t := _tree_in_bounds(w, home)
	if t.x < 0:
		return "no living tree in %s's bounds" % home
	pc.skills[Oaksong.SKILL] = 1.0
	pc.inventory = pc.inventory.filter(func(st): return not defs.get_def("items", String(st.item)).get("tags", []).has("axe") and not String(st.item).contains("axe"))
	for k in pc.needs:
		pc.needs[k] = 100.0
	pc.pos = t
	if Paths.lay_refusal(w, defs, pc, "earth_path", t) == "":
		return "an earth path on woods allowed"
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "forest_path"})
	if why != "":
		return "refused: " + why
	if pc.action == null or not pc.action.has("sung") or pc.action.has("clear") or int(pc.action.get("clear_s", 0)) != Paths.song_seconds(defs, pc, "forest_path"):
		return "the action: %s" % [pc.action]
	var have := _pack_count(pc)
	var witness = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.alive and m.kind == "person":
			witness = m
			break
	var stop := w.time + 4 * Clock.HOUR
	while w.time < stop and pc.action != null and String(pc.action.type) == "lay_path":
		if witness != null:
			witness.pos = t + Vector2i(0, 1) if w.map.walkable(t + Vector2i(0, 1)) else t
		Sim.step(w, defs)
	if Paths.at(w, t) != "forest_path":
		return "no forest path at %s (%s; action %s)" % [t, Paths.at(w, t), pc.action]
	if w.map.terrain_at(t) != "forest_floor":
		return "the ground is %s" % w.map.terrain_at(t)
	if _pack_count(pc) != have:
		return "the pack went from %d to %d: %s" % [have, _pack_count(pc), pc.inventory]
	if _broken_by(w, pc.id) != 0:
		return "the covenant counted it broken"
	if pc.skills.get(Oaksong.SKILL, 0.0) <= 1.0:
		return "Oaksinging didn't grow"
	var w2 := _reload(w)
	if w2.map.terrain_at(t) != "forest_floor" or Paths.at(w2, t) != "forest_path":
		return "reloaded: %s, %s" % [w2.map.terrain_at(t), Paths.at(w2, t)]
	# a non-singer's felling there would break it (the contrast)
	var t2 := _tree_in_bounds(w, home)
	if t2.x >= 0 and witness != null:
		pc.skills.erase(Oaksong.SKILL)
		pc.pos = t2
		witness.pos = t2 + Vector2i(1, 0) if w.map.walkable(t2 + Vector2i(1, 0)) else t2
		witness.action = null
		witness.tier = 1
		pc.tier = 1
		Paths._clear(w, defs, pc, Paths.clearing(w, defs, t2), t2)
		print("  (felled for a path by a non-singer: %d covenant breaks seen)" % _broken_by(w, pc.id))
	return ""


func laid_as_you_walk_too() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := _tree_in_bounds(w, home)
	if t.x < 0:
		return "no tree"
	pc.skills[Oaksong.SKILL] = 1.0
	pc.pos = t
	if Paths.pave(w, defs, pc, "forest_path") != "":
		return "pave refused"
	var a := {"type": "walk", "path": [], "progress": 0}
	Paths.arrive(w, defs, pc, a)
	if not a.has("lay") or a.has("clear") or int(a.lay_left) != Paths.labour_seconds(defs, pc, "forest_path") + Paths.song_seconds(defs, pc, "forest_path"):
		return "arrive: %s" % [a]
	a.progress = int(a.lay_left)
	var have := _pack_count(pc)
	if not Paths.pay(w, defs, pc, a):
		return "not paid"
	if Paths.at(w, t) != "forest_path" or w.map.terrain_at(t) != "forest_floor" or _pack_count(pc) != have:
		return "after: %s on %s, pack %d -> %d" % [Paths.at(w, t), w.map.terrain_at(t), have, _pack_count(pc)]
	return ""


func a_non_singer_still_fells() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := _tree_in_bounds(w, home)
	pc.skills.erase(Oaksong.SKILL)
	pc.pos = t
	if Paths.sings_way(w, defs, pc, "forest_path", t):
		return "sings without the skill"
	var lw := Paths.lay_refusal(w, defs, pc, "forest_path", t)
	if not lw.contains("fell"):
		return "lay refusal: '%s'" % lw
	var stages := []
	var why := Paths.start_refusal(w, defs, pc, "forest_path", true, stages)
	if why == "" and not stages.has("fell_timber"):
		return "with clearing: %s (%s)" % [stages, why]
	# a singer's earth path still fells (only a woods-look path is sung)
	pc.skills[Oaksong.SKILL] = 3.0
	if Paths.sings_way(w, defs, pc, "earth_path", t) or Paths.lay_refusal(w, defs, pc, "earth_path", t) == "":
		return "a singer's earth path is sung"
	print("  (non-singer: '%s'; with clearing %s %s)" % [lw.substr(0, 40), stages, why])
	return ""


func a_villager_sings_a_planned_way() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := _tree_in_bounds(w, home)
	if t.x < 0:
		return "no tree"
	var v = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.alive and m.kind == "person":
			v = m
			break
	v.skills[Oaksong.SKILL] = 2.0
	v.inventory = []
	w.path_plans[Paths.index(w, t)] = "forest_path"
	if Paths.next_plan(w, defs, v, home) != t:
		return "next_plan for the singer: %s (wanted %s)" % [Paths.next_plan(w, defs, v, home), t]
	var nv = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.id != v.id and m.alive and m.kind == "person" and not Oaksong.knows(m):
			nv = m
			break
	if nv != null:
		nv.inventory = []
		if Paths.next_plan(w, defs, nv, home) == t:
			return "a non-singer with no axe takes the woods"
	var stores_before := 0
	for st in Places._store_list(w, defs, Places.area(w, home)):
		for it in st.storage:
			stores_before += int(it.qty)
	var laid := Paths._lay_some(w, defs, v, 1)
	if laid < 2:
		return "laid %d (a sung tile counts twice)" % laid
	if Paths.at(w, t) != "forest_path" or w.map.terrain_at(t) != "forest_floor" or not v.inventory.is_empty():
		return "after: %s on %s, pack %s" % [Paths.at(w, t), w.map.terrain_at(t), v.inventory]
	var stores_after := 0
	for st in Places._store_list(w, defs, Places.area(w, home)):
		for it in st.storage:
			stores_after += int(it.qty)
	if stores_after > stores_before:
		return "wood came of it: stores %d -> %d" % [stores_before, stores_after]
	return ""


func a_woods_village_sings_its_own_ways() -> String:
	var w: World = null
	var place := ""
	for sd in [3, 5, 8, 1]:   # (a made land with a hunters' or wise folk's village, as check_forest095's)
		w = World.new()
		w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made"})
		w._defs = defs
		w.checks = true
		for pl in w.map.places:
			if Paths.chore_for(w, defs, String(pl.id)) == "forest_path" and Places.members(w, String(pl.id)).size() >= 2:
				place = String(pl.id)
				break
		if place != "":
			break
	if place == "":
		return "no woods village on four made lands"
	var people: Array = Places.members(w, place).filter(func(m): return m.alive and m.kind == "person")
	for m in people:
		m.skills.erase(Oaksong.SKILL)
	if Paths.village_sings(w, defs, place):
		return "sings with no oaksinger"
	var plain: Array = Paths.network(w, defs, place).duplicate()
	if plain.any(func(p): return Paths.wooded(w, p)):
		return "a non-singing network takes woods"
	people[0].skills[Oaksong.SKILL] = 2.0
	if not Paths.village_sings(w, defs, place):
		return "doesn't sing with an oaksinger"
	var sung: Array = Paths.network(w, defs, place)
	var woods: Array = sung.filter(func(p): return Paths.wooded(w, p))
	print("  (%s: %d tiles without a singer, %d with, %d of them through the woods)" % [place, plain.size(), sung.size(), woods.size()])
	if woods.is_empty():
		return ""
	if people.size() > 1:
		var t: Vector2i = Paths.next_tile(w, defs, place, 0, people[1])
		if t.x >= 0 and Paths.wooded(w, t):
			return "a non-singer was given a wooded tile %s" % t
	var n := 0
	for k in 40:
		var p := Paths.next_tile(w, defs, place, 0, people[0])
		if p.x < 0:
			break
		Paths._lay_some(w, defs, people[0], 1)
		if p in woods:
			n += 1
			if Paths.at(w, p) != "forest_path" or w.map.terrain_at(p) != "forest_floor":
				return "a woods tile laid as %s on %s" % [Paths.at(w, p), w.map.terrain_at(p)]
			break
	if n == 0:
		print("  (the singer laid no wooded tile in 40 tiles)")
	return ""


func the_designers_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var src := playtest.get_base_dir()
	var d := out_dir.path_join("playtest")
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d.path_join("maps")):
			DirAccess.remove_absolute(d.path_join("maps").path_join(f))
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
	DirAccess.make_dir_recursive_absolute(d.path_join("maps"))
	DirAccess.copy_absolute(playtest, d.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), d.path_join("atlas.json"))
	if DirAccess.dir_exists_absolute(src.path_join("maps")):
		for f in DirAccess.get_files_at(src.path_join("maps")):
			DirAccess.copy_absolute(src.path_join("maps").path_join(f), d.path_join("maps").path_join(f))
	var st := Store.new(d)
	var r := st.load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	w._defs = defs
	var grounds := []
	for pl in w.map.places:
		var pe = _pe(w, String(pl.id))
		if pe != null and pe.ai.has("graves_rows"):
			grounds.append(String(pl.id))
	var unmarked := grounds.filter(func(g): return Graves.marker_of(w, g) == null)
	print("  (%s: %d grounds, %d markers, unmarked %s)" % [w.cell, grounds.size(), _markers(w).size(), unmarked])
	if _markers(w).size() + unmarked.size() != grounds.size():
		return "markers %d for %d grounds" % [_markers(w).size(), grounds.size()]
	for g in unmarked:   # only where something already stands on the middle (said why)
		var pe = _pe(w, g)
		print("  (%s's middle %s holds %s)" % [g, Graves.marker_tile(pe), w.structure_at(Graves.marker_tile(pe))])
		if w.structure_at(Graves.marker_tile(pe)) == null:
			return "%s unmarked with its middle free" % g
	for mk in _markers(w):
		if Graves.is_grave(defs, w.structure_at(Vector2i(int(mk.pos[0]), int(mk.pos[1])))):
			return "a marker on a grave"
	var w2 := _reload(w)
	if _markers(w2).size() != _markers(w).size():
		return "reloaded: %d markers, was %d" % [_markers(w2).size(), _markers(w).size()]
	# one ground moved once, by its head
	for g in grounds:
		var head = Places.head_of(w2, defs, g)
		if head == null or Graves.marker_of(w2, g) == null:
			continue
		var spot := _good_spot(w2, g)
		if spot.x < 0:
			continue
		var n_before := _graves(w2).size()
		var why := Graves.move_ground(w2, defs, head, g, spot)
		if why != "":
			return "%s's head couldn't move it: %s" % [g, why]
		why = _finish_move(w2, g, head)   # 0.97: worked to its end
		if why != "":
			return "%s: %s" % [g, why]
		if _graves(w2).size() != n_before or Graves.marker_tile(_pe(w2, g)) != spot:
			return "after the move: %d graves (was %d), middle %s" % [_graves(w2).size(), n_before, Graves.marker_tile(_pe(w2, g))]
		print("  (%s's ground moved by %s to %s)" % [g, head.name, spot])
		break
	var w3 := _reload(w2)
	if _form(w2) != _form(w3):
		return "the moved world reloads differently"
	_run(w3, Clock.HOUR)
	return ""


## The designer's world (2026-12-21: "singing forest paths ignores saplings"): a forest path sung
## as you walk went over a young tree and left it standing on the path. An oaksinger's forest path
## sings it aside with the woods; any other path won't trample it.
func a_forest_path_sings_a_sapling_aside() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 1.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	var t := Vector2i(-1, -1)
	for r in range(1, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q: Vector2i = pc.pos + Vector2i(dx, dy)
				if t.x < 0 and maxi(absi(dx), absi(dy)) == r and w.map.in_bounds(q) and w.map.terrain_at(q) == "grass" and w.structure_at(q) == null and Paths.at(w, q) == "" and not w.built_over(q):
					t = q
	if t.x < 0:
		return "no open grass near home"
	var young = w.add_structure(defs, "young_tree", t)
	young["planted"] = w.time
	young["by"] = pc.id
	pc.pos = t
	if not Paths.lay_refusal(w, defs, pc, "earth_path", t, false).contains("young tree"):
		return "an earth path over a young tree: %s" % Paths.lay_refusal(w, defs, pc, "earth_path", t, false)
	if Paths.lay_refusal(w, defs, pc, "forest_path", t) != "":
		return "the singer's forest path refused: %s" % Paths.lay_refusal(w, defs, pc, "forest_path", t)
	if Paths.pave(w, defs, pc, "forest_path") != "":
		return "pave refused"
	var a := {"type": "walk", "path": [], "progress": 0}
	Paths.arrive(w, defs, pc, a)
	if not a.has("lay"):
		return "walking onto the young tree laid nothing: %s" % [a]
	a.progress = int(a.lay_left)
	Paths.pay(w, defs, pc, a)
	if Paths.at(w, t) != "forest_path":
		return "no forest path at %s" % [t]
	if w.structure_at(t) != null:
		return "the young tree still stands on the path"
	var non = null
	for m in Places.members(w, Places.home_id(w, pc)):
		if m.id != pc.id and not m.skills.has(Oaksong.SKILL):
			non = m
			break
	if non != null:
		var t2 := t + Vector2i(1, 0)
		if w.map.terrain_at(t2) == "grass" and w.structure_at(t2) == null:
			w.add_structure(defs, "young_tree", t2)
			if Paths.lay_refusal(w, defs, non, "forest_path", t2, false) == "":
				return "a non-singer's forest path would go over a young tree"
	return ""
