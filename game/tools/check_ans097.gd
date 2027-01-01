extends SceneTree
## 0.97: the designer's answers of 2026-12-21.
## A, moving the burial ground takes labour and takes every block (sim/systems/graves.gd "0.97"): the
## head's move lays a plan (hours from the graves, the new ground kept and on the chore board) and
## nothing moves yet; the player works it from Do to its end and the ground moves; the household works
## it by itself, live and in a skip; a ground with an older full block moves whole, every grave into
## one block; the plan can be called off (only by the head); a reload mid-move goes on the same.
## B, sung forest paths cost rest and strain (sim/systems/paths.gd "0.97"): a tile sung aside costs
## the singer the path's rest and strains the land as a song of that price; too worn, it is refused,
## laying as you walk stops (no felling instead), and a villager stops for the day.
## C, an NPC head sends away one most of the village dislikes (sim/systems/expel.gd "0.97"): the
## disliked, never the liked or the merely quarrelled-with; rarely (the day's hash, a year between);
## the player too, by the same rule and days.
## D, the designer's world loads with the same invariants, a move planned and worked there, and a day
## runs.
## tests/test_ans097.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...`; `-- --playtest <world.json>`.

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
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Expel := preload("res://sim/systems/expel.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Skip := preload("res://sim/systems/skip.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Magic := preload("res://sim/systems/magic.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	if only.has("--only"):
		only.erase("--only")
	for name in ["a_move_is_planned_not_done", "the_player_works_it_from_do", "villagers_work_it_live", "the_household_works_it_in_a_skip",
			"every_block_moves", "a_ground_in_the_woods", "called_off", "a_reload_mid_move_goes_on_the_same",
			"a_sung_path_costs_rest_and_strain", "too_worn_to_sing",
			"an_npc_head_sends_away_the_disliked", "rarely", "the_player_can_be_sent_away",
			"the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- worlds -------------------------------------------------------------------------------------------

## The hand-made map (the player, Hale, and Tamsin at home), in summer, by day.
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


## A made land, in spring, by day.
func _world_made(p_seed := 3) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR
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


func _graves(w: World) -> Array:
	return w.structures.filter(func(s): return Graves.is_grave(defs, s))


## The player's home with a burial ground: one of its villagers buried in it (the day step's way),
## and `n` - 1 more stones raised in its next slots (a full block grows the ground by another).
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


## The player's home with a burial ground of `n` stones and nobody of the household lost (the
## villagers' scenario: Hale and Tamsin both at home to work it).
func _ground_no_death(w: World, n: int) -> String:
	var home := Places.home_id(w, w.pc_entity())
	for k in n:
		var at := Graves.ground_slot(w, defs, home)
		if at.x >= 0:
			w.add_structure(defs, "headstone", at)
	return home


func _make_head(w: World, home: String) -> void:
	_pe(w, home).ai["head"] = w.pc


## A tile for the home's marker the whole ground may move to, nearest the home's middle first, or (-1, -1).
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


## A home with `n` graves, its head the player, and a move planned: [home, the plan, the spot] or [] (why printed).
func _planned(w: World, n: int, no_death := false) -> Array:
	var home := _ground_no_death(w, n) if no_death else _ground_with_dead(w, n)
	_make_head(w, home)
	var spot := _good_spot(w, home)
	if spot.x < 0:
		print("  (no spot for %s's ground)" % home)
		return []
	var why := Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y})
	if why != "":
		print("  (refused: %s)" % why)
		return []
	return [home, Graves.move_plan_of(w, home), spot]


## The move's plan worked to its end by `who`, an hour's labour at a time.
func _finish_move(w: World, home: String, who) -> String:
	var pl = Graves.move_plan_of(w, home)
	if pl == null:
		return "no move plan"
	for k in 300:
		if Graves.move_plan_of(w, home) == null:
			return ""
		Building.add_labour(w, defs, who, pl, Clock.HOUR)
	return "the move's plan never finished"


func _grave_tiles(w: World) -> Dictionary:
	var out := {}
	for s in _graves(w):
		out[int(s.id)] = Vector2i(int(s.pos[0]), int(s.pos[1]))
	return out


# --- A: the move takes labour, and every block ----------------------------------------------------------

func a_move_is_planned_not_done() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 3)
	_make_head(w, home)
	var pe = _pe(w, home)
	var rect := Graves.ground_rect(pe)
	var before := _grave_tiles(w)
	var spot := _good_spot(w, home)
	if spot.x < 0:
		return "no spot"
	var hours := Graves.move_hours(w, defs, home)
	if hours != Graves.MOVE_BASE_HOURS + 3 * Graves.MOVE_GRAVE_HOURS:
		return "hours %d for 3 graves" % hours
	if Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y}) != "":
		return "refused"
	var pl = Graves.move_plan_of(w, home)
	if pl == null or int(pl.hours) != hours or String(pl.get("home", "")) != home or Vector2i(int(pl.pos[0]), int(pl.pos[1])) != spot:
		return "the plan: %s" % [pl]
	if Graves.ground_rect(pe) != rect or _grave_tiles(w) != before:
		return "something moved already"
	if not Building.missing(defs, pl).is_empty() or absf(Building.hours_left(defs, pl) - float(hours)) > 0.01:
		return "missing %s, hours left %.2f" % [Building.missing(defs, pl), Building.hours_left(defs, pl)]
	var blk := Graves.plan_block(pl)
	var inside := blk.position + Vector2i(1, 1)
	var why := Building.placement_problem(w, defs, "campfire", inside)
	if not why.contains("kept for"):
		return "a campfire on the new ground: '%s'" % why
	if Graves.move_refusal(w, defs, w.pc_entity(), home, spot + Vector2i(3, 0)).find("planned already") < 0:
		return "a second move allowed: '%s'" % Graves.move_refusal(w, defs, w.pc_entity(), home, spot + Vector2i(3, 0))
	var board: Array = ChoreList.now(w, defs, home)
	if not board.any(func(c): return String(c.id).begins_with("regrave:")):
		return "not on the chore board: %s" % [board.map(func(c): return c.id)]
	if not w.events.any(func(e): return e.kind == "planned" and String(e.data.get("regrave", "")) == home):
		return "no planned event"
	print("  (%s: %d hours for 3 graves, new ground %s)" % [home, hours, blk])
	return ""


func the_player_works_it_from_do() -> String:
	var w := _world_a()
	var got := _planned(w, 2)
	if got.is_empty():
		return "no plan"
	var home: String = got[0]
	var pl: Dictionary = got[1]
	var spot: Vector2i = got[2]
	var pc = w.pc_entity()
	var pe = _pe(w, home)
	var old_rect := Graves.ground_rect(pe)
	var before := _grave_tiles(w)
	var old_mark := Graves.marker_tile(pe)
	var mark_id := int(Graves.marker_of(w, home).id)
	for k in pc.needs:
		pc.needs[k] = 100.0
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		if w.map.walkable(spot + d) and w.structure_at(spot + d) == null:
			pc.pos = spot + d
			break
	var why := Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)})
	if why != "":
		return "Do → Work on it refused: " + why
	var stop := w.time + 3 * Clock.DAY
	while w.time < stop and Graves.move_plan_of(w, home) != null:
		if pc.action == null:
			for k in pc.needs:
				pc.needs[k] = maxf(float(pc.needs[k]), 60.0)
			Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)})
		Sim.step(w, defs)
	if Graves.move_plan_of(w, home) != null:
		return "not done in three days (%.1f h left)" % Building.hours_left(defs, pl)
	if Graves.marker_tile(pe) != spot:
		return "the ground's middle %s, wanted %s" % [Graves.marker_tile(pe), spot]
	# the designer (2026-12-21): "the grey highlight indicator moved but the main headstone didn't"
	var mk = Graves.marker_of(w, home)
	if mk == null or int(mk.id) != mark_id or Vector2i(int(mk.pos[0]), int(mk.pos[1])) != spot or w.structure_at(spot) != mk:
		return "the marker after the move: %s (index %s)" % [mk, w.structure_at(spot)]
	if w.structure_at(old_mark) != null and Graves.is_marker(defs, w.structure_at(old_mark)):
		return "a marker still stands on the old spot"
	var mk2 = Graves.marker_of(_reload(w), home)
	if mk2 == null or Vector2i(int(mk2.pos[0]), int(mk2.pos[1])) != spot:
		return "reloaded, the marker is at %s" % [mk2.pos if mk2 != null else null]
	var shift := Graves.ground_rect(pe).position - old_rect.position
	for id in before:
		var s = null
		for g in _graves(w):
			if int(g.id) == id:
				s = g
		if s == null or Vector2i(int(s.pos[0]), int(s.pos[1])) != before[id] + shift:
			return "grave %d at %s, was %s" % [id, s.pos if s != null else null, before[id]]
	var ev = null
	for e in w.events:
		if e.kind == "graves_moved" and e.data.has("old"):
			ev = e
	if ev == null or int(ev.data.by) != pc.id or int(ev.data.graves) != 2:
		return "the event: %s" % [ev]
	print("  (moved by %s in %.1f h of the clock)" % [shift, float(w.time - (stop - 3 * Clock.DAY)) / Clock.HOUR])
	return ""


func villagers_work_it_live() -> String:
	var w := _world_a()
	var got := _planned(w, 3, true)
	if got.is_empty():
		return "no plan"
	var home: String = got[0]
	var pl: Dictionary = got[1]
	var spot: Vector2i = got[2]
	var pc = w.pc_entity()
	# 1.6: nobody sets a snare on ground marked out for the dead (a villager's stopped the finished move)
	var Snares = load("res://sim/systems/snares.gd")
	var stood: Vector2i = pc.pos
	load("res://sim/systems/inventory.gd").add(pc.inventory, "snare", 1)
	w.ledger_change("snare", 1)
	var block: Rect2i = Graves.plan_block(pl)
	var said := ""
	for y in range(block.position.y, block.end.y):
		for x in range(block.position.x, block.end.x):
			pc.pos = Vector2i(x, y)
			if Snares.ground_ok(w, pc.pos) and w.structure_at(pc.pos) == null:
				said = Snares.refusal(w, defs, pc, "set")
				if not said.contains("dead"):
					return "a snare on the marked-out ground: '%s'" % said
	pc.pos = stood
	print("  (a snare there: '%s')" % said)
	var start := w.time
	var stop := w.time + 6 * Clock.DAY   # (Hale and Tamsin: the work goes in among their day's chores)
	while w.time < stop and Graves.move_plan_of(w, home) != null:
		pc.action = null   # (the player stands by)
		Sim.step(w, defs)
	if Graves.move_plan_of(w, home) != null:
		var who := []
		for m in Places.members(w, home):
			who.append("%s %s goal=%s act=%s at %s" % [m.id, m.name, m.ai.get("goal", ""), m.action.type if m.action != null else "-", m.pos])
		return "not done by the household in six days (%.1f h left; hands %s; plan at %s; %s)" % [Building.hours_left(defs, pl), pl.get("hands", {}), pl.pos, who]
	var hands: Dictionary = pl.get("hands", {})
	if hands.is_empty() or hands.has(str(pc.id)):
		return "who worked it: %s" % [hands]
	if Graves.marker_tile(_pe(w, home)) != spot:
		return "the marker isn't at the spot"
	print("  (done by %s in %.1f h)" % [hands.keys(), float(w.time - start) / Clock.HOUR])
	return ""


func the_household_works_it_in_a_skip() -> String:
	var w := _world_a()
	var got := _planned(w, 3)
	if got.is_empty():
		return "no plan"
	var home: String = got[0]
	var spot: Vector2i = got[2]
	var n := _graves(w).size()
	Skip.begin(w, defs)
	for d in 6:
		Skip.run(w, defs, 1)
		if Graves.move_plan_of(w, home) == null:
			break
	if Graves.move_plan_of(w, home) != null:
		return "not done in six skipped days (%.1f h left)" % Building.hours_left(defs, Graves.move_plan_of(w, home))
	var pe = _pe(w, home)
	if Graves.marker_tile(pe) != spot or _graves(w).size() < n:
		return "after: middle %s (spot %s), %d graves (was %d)" % [Graves.marker_tile(pe), spot, _graves(w).size(), n]
	return ""


func every_block_moves() -> String:
	var w := _world_a()
	var full := Graves.BLOCK_ROWS * Graves.COLS
	var home := _ground_with_dead(w, full + 3)
	_make_head(w, home)
	var pe = _pe(w, home)
	var cur := Graves.ground_rect(pe)
	var all := _graves(w)
	var outside := all.filter(func(s): return not cur.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))
	if outside.size() != full:
		return "%d graves outside the current block, wanted %d (all %d)" % [outside.size(), full, all.size()]
	var info := Graves.move_info(w, defs, home)
	if (info.old as Array).size() != full or int(info.graves) != full + 3 or info.shape != Vector2i(Graves.COLS, 2 * Graves.BLOCK_ROWS):
		return "move_info: old %d, graves %d, shape %s" % [(info.old as Array).size(), int(info.graves), info.shape]
	var buried := w.entity_ids().filter(func(id): return not w.entities[id].alive and w.entities[id].ai.has("grave") and int(w.entities[id].ai.grave) > 0)
	var spot := _good_spot(w, home)
	if spot.x < 0:
		return "no spot for a ground of %d rows" % int(info.shape.y)
	if Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y}) != "":
		return "refused"
	var pl = Graves.move_plan_of(w, home)
	if int(pl.hours) != Graves.MOVE_BASE_HOURS + (full + 3) * Graves.MOVE_GRAVE_HOURS or int(pl.g_rows) != 2 * Graves.BLOCK_ROWS:
		return "the plan: %s" % [pl]
	var why := _finish_move(w, home, w.pc_entity())
	if why != "":
		return why
	var g := Graves.ground_rect(pe)
	if Graves.marker_tile(pe) != spot or int(pe.ai.graves_rows) != 2 * Graves.BLOCK_ROWS or pe.ai.has("graves_cols"):
		return "the ground after: %s, rows %s, cols %s, middle %s" % [g, pe.ai.graves_rows, pe.ai.get("graves_cols"), Graves.marker_tile(pe)]
	var slots := {}
	for p in Graves.slots(pe):
		slots[p] = true
	var tiles := {}
	for s in _graves(w):
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not g.has_point(p) or not slots.has(p) or tiles.has(p):
			return "a grave at %s: in the ground %s, on a slot %s, twice %s" % [p, g.has_point(p), slots.has(p), tiles.has(p)]
		tiles[p] = true
	if tiles.size() != all.size():
		return "%d graves in the ground, %d in all" % [tiles.size(), all.size()]
	for id in buried:
		var gr = Graves.grave_of(w, w.entities[id])
		if gr == null or not g.has_point(Vector2i(int(gr.pos[0]), int(gr.pos[1]))):
			return "%s's grave isn't in the new ground" % w.entities[id].name
	var oldest = all[0]
	for s in all:
		if int(s.id) < int(oldest.id):
			oldest = s
	if Vector2i(int(oldest.pos[0]), int(oldest.pos[1])) != Graves.slots(pe)[0]:
		return "the oldest grave isn't first in the fill order"
	var at := Graves.ground_slot(w, defs, home)
	if at.x < 0 or not g.has_point(at):
		return "the next slot %s" % at
	if Graves.move_info(w, defs, home).old.size() != 0:
		return "older graves still found after the move"
	var w2 := _reload(w)
	if _form(w) != _form(w2):
		return "reloads differently: " + _diff(_form(w), _form(w2))
	print("  (%d graves, %d from the older block, into %s)" % [all.size(), full, g])
	return ""


## The designer (2026-12-21): "Allow burial grounds in FORESTS". A plain woods tile fits a ground,
## a berry thicket, water, or a path through the woods doesn't; a move into the woods is allowed and,
## worked to its end, the graves stand among the trees, nothing felled. A new ground may be chosen there.
func a_ground_in_the_woods() -> String:
	var w := _world_a()
	var home := _ground_with_dead(w, 3)
	_make_head(w, home)
	var pe = _pe(w, home)
	var c := Places.area(w, home).get_center()
	var kinds := {}
	for y in range(c.y - 60, c.y + 60):
		for x in range(c.x - 60, c.x + 60):
			var p := Vector2i(x, y)
			if not w.map.in_bounds(p):
				continue
			var t := w.map.terrain_at(p)
			if not kinds.has(t):
				kinds[t] = p
	if not kinds.has("forest"):
		return "no woods near home"
	if not Graves.ground_fits(w, kinds.forest):
		return "plain woods don't fit"
	for bad in ["stream", "berry_thicket", "rock", "reeds"]:
		if kinds.has(bad) and Graves.ground_fits(w, kinds[bad]):
			return "%s fits a burial ground" % bad
	var pathed: Vector2i = kinds.forest
	Paths.set_kind(w, defs, pathed, "forest_path")
	if Graves.ground_fits(w, pathed):
		return "a path through the woods fits"
	# a spot whose whole block (and the tile round it) is woods
	var spot := Vector2i(-1, -1)
	for r in range(4, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if spot.x >= 0 or maxi(absi(dx), absi(dy)) != r:
					continue
				var t := c + Vector2i(dx, dy)
				var blk := Graves.move_block(w, defs, home, t).grow(1)
				var woods := 0
				for yy in range(blk.position.y, blk.end.y):
					for xx in range(blk.position.x, blk.end.x):
						if w.map.in_bounds(Vector2i(xx, yy)) and w.map.terrain_at(Vector2i(xx, yy)) == "forest":
							woods += 1
				if woods == blk.get_area() and Graves.site_refusal(w, defs, home, t) == "":
					spot = t
	if spot.x < 0:
		return "no block of woods the ground may move to"
	if Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y}) != "":
		return "refused"
	var why := _finish_move(w, home, w.pc_entity())
	if why != "":
		return why
	var g := Graves.ground_rect(pe)
	for s in _graves(w):
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not g.has_point(p) or w.map.terrain_at(p) != "forest":
			return "a grave at %s on %s" % [p, w.map.terrain_at(p)]
	if Graves.marker_of(w, home) == null or w.map.terrain_at(spot) != "forest":
		return "the marker, or the woods under it, gone"
	# choosing: with the open ground about the village shut, a ground is still found in the woods
	var w2 := _world_a(11)
	var h2 := Places.home_id(w2, w2.pc_entity())
	var foot := Graves.village(w2, defs, h2).grow(Graves.MARGIN + Graves.SEARCH + 12)
	for y in range(foot.position.y, foot.end.y):
		for x in range(foot.position.x, foot.end.x):
			var p := Vector2i(x, y)
			if w2.map.in_bounds(p) and w2.map.terrain_at(p) in ["grass", "meadow", "fescue", "forest_floor"] and w2.structure_at(p) == null:
				w2.add_structure(defs, "pile", p, 0.0, false)
	w2.index_structures(defs)
	var got := Graves.choose_ground(w2, defs, h2)
	if got.is_empty():
		print("  (no woods for a whole block near the made-up village: choosing not shown)")
	else:
		var r := Rect2i(got.at, Vector2i(Graves.COLS * 2 - 1, int(got.rows) * 2 - 1))
		if w2.map.terrain_at(r.position) != "forest":
			return "chosen on %s" % w2.map.terrain_at(r.position)
		print("  (with the open ground shut, a ground chosen in the woods at %s)" % r)
	print("  (moved into the woods at %s)" % spot)
	return ""


func called_off() -> String:
	var w := _world_a()
	var got := _planned(w, 2)
	if got.is_empty():
		return "no plan"
	var home: String = got[0]
	var pe = _pe(w, home)
	var rect := Graves.ground_rect(pe)
	var pl: Dictionary = got[1]
	Building.add_labour(w, defs, w.pc_entity(), pl, Clock.HOUR)
	var other = null
	for m in Places.members(w, home):
		if m.id != w.pc and m.alive and m.kind == "person":
			other = m
	if other != null:
		var ow := Graves.call_off(w, defs, other, home)
		if not ow.begins_with("Only the head"):
			return "a villager not its head: '%s'" % ow
	var why := Commands.apply(w, defs, {"type": "call_off_graves", "place": home})
	if why != "":
		return "refused: " + why
	if Graves.move_plan_of(w, home) != null or Graves.ground_rect(pe) != rect or Building.get_plan(w, int(pl.id)) != null:
		return "the plan stands, or the ground moved"
	if not w.events.any(func(e): return e.kind == "plan_cancelled" and String(e.data.get("regrave", "")) == home):
		return "no event"
	if Commands.apply(w, defs, {"type": "call_off_graves", "place": home}) == "":
		return "called off twice"
	var spot := _good_spot(w, home)
	if Commands.apply(w, defs, {"type": "move_graves", "place": home, "x": spot.x, "y": spot.y}) != "":
		return "can't plan again"
	if float(Graves.move_plan_of(w, home).labour) != 0.0:
		return "the work done came back"
	return ""


func a_reload_mid_move_goes_on_the_same() -> String:
	var w := _world_a()
	var got := _planned(w, 3)
	if got.is_empty():
		return "no plan"
	var home: String = got[0]
	Building.add_labour(w, defs, w.pc_entity(), got[1], 2 * Clock.HOUR)
	var w2 := _reload(w)
	if _form(w) != _form(w2):
		return "the reloaded form differs: " + _diff(_form(w), _form(w2))
	var p2 = Graves.move_plan_of(w2, home)
	if p2 == null or Graves.plan_block(p2) != Graves.plan_block(got[1]) or float(p2.labour) != float(got[1].labour):
		return "the reloaded plan: %s" % [p2]
	_run(w, 3 * Clock.HOUR)
	_run(w2, 3 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "went on differently: " + _diff(_form(w), _form(w2))
	for ww in [w, w2]:
		var why := _finish_move(ww, home, ww.pc_entity())
		if why != "":
			return why
	if _form(w) != _form(w2):
		return "the finished moves differ: " + _diff(_form(w), _form(w2))
	return ""


# --- B: sung paths -------------------------------------------------------------------------------------

## A living tree in `home`'s land (its area and reach), nearest its middle, with open walkable ground beside.
func _tree_near(w: World, home: String) -> Vector2i:
	var c := Places.area(w, home).get_center()
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := c + Vector2i(dx, dy)
				if Oaksong.tree_ok(w, defs, t) and w.map.walkable(t) and Paths.at(w, t) == "" and Strain.place_at(w, defs, t) == home:
					return t
	return Vector2i(-1, -1)


func a_sung_path_costs_rest_and_strain() -> String:
	var w := _world_made()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := _tree_near(w, home)
	if t.x < 0:
		return "no living tree in %s's land" % home
	pc.skills[Oaksong.SKILL] = 1.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	pc.pos = t
	var price := float(defs.get_def("paths", "forest_path").sung.rest)
	var want_rest := price * Strain.cost_mult(w, defs, pc)
	var guard := Bent.strain_guard(w, defs, home)
	var want := price * float(defs.config.balance.per_drain) * (1.0 - guard)
	# a tile sung aside: the price at once
	var strain0 := Strain.strain_of(w, home)
	Paths.sing_aside(w, defs, pc, t)
	var paid := 100.0 - float(pc.needs.rest)
	var grew := Strain.strain_of(w, home) - strain0
	if absf(paid - want_rest) > 0.001:
		return "the song took %.3f rest (wanted %.3f)" % [paid, want_rest]
	if grew <= 0.0 or absf(grew - want) > 0.0015:
		return "strain grew %.4f (wanted about %.4f, guard %.2f)" % [grew, want, guard]
	# Do -> Lay a forest path on a tree: laid, and at least the price paid on top of the waking hours
	var t1 := _tree_near(w, home)
	if t1.x < 0:
		return "no second tree"
	pc.pos = t1
	pc.needs.rest = 100.0
	var s1 := Strain.strain_of(w, home)
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "forest_path"})
	if why != "":
		return "refused: " + why
	var t0 := w.time
	var stop := w.time + 4 * Clock.HOUR
	while w.time < stop and pc.action != null and String(pc.action.type) == "lay_path":
		Sim.step(w, defs)
	if Paths.at(w, t1) != "forest_path":
		return "not laid: '%s'" % Paths.at(w, t1)
	var waking := 100.0 / 60.0 * 1.4 * float(w.time - t0) / Clock.HOUR   # (rest's quickest waking wear, the night's)
	if 100.0 - float(pc.needs.rest) < want_rest - 0.01 or 100.0 - float(pc.needs.rest) > want_rest + waking + 0.5:
		return "laying it took %.2f rest in %.1f h (the song %.2f)" % [100.0 - float(pc.needs.rest), float(w.time - t0) / Clock.HOUR, want_rest]
	if Strain.strain_of(w, home) - s1 < want - 0.0015:
		return "the command's tile strained %.4f" % (Strain.strain_of(w, home) - s1)
	# a villager's sung tile pays the same
	var v = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.alive and m.kind == "person":
			v = m
			break
	if v == null:
		return "no villager"
	var t2 := _tree_near(w, home)
	v.skills[Oaksong.SKILL] = 2.0
	v.needs.rest = 100.0
	v.pos = t2
	var s0 := Strain.strain_of(w, home)
	Paths.sing_aside(w, defs, v, t2)
	if absf((100.0 - float(v.needs.rest)) - price * Strain.cost_mult(w, defs, v)) > 0.001 or Strain.strain_of(w, home) <= s0:
		return "the villager's song: rest %.2f, strain %.4f -> %.4f" % [float(v.needs.rest), s0, Strain.strain_of(w, home)]
	print("  (a tile: %.2f rest, %.4f strain; guard %.2f)" % [paid, grew, guard])
	return ""


func too_worn_to_sing() -> String:
	var w := _world_made()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t := _tree_near(w, home)
	if t.x < 0:
		return "no tree"
	pc.skills[Oaksong.SKILL] = 1.0
	pc.pos = t
	var weak := Magic.weak_floor(defs.get_def("needs", "rest"))
	pc.needs.rest = weak + 1.0
	var why := Paths.lay_refusal(w, defs, pc, "forest_path", t)
	if not why.begins_with("Too worn to sing"):
		return "laid here: '%s'" % why
	if Commands.apply(w, defs, {"type": "lay_path", "path": "forest_path"}) == "":
		return "the command went through"
	# as you walk: stops, never fells (an axe in the pack)
	var axe := ""
	for id in defs.ids("items"):
		if String(id).contains("axe") and not String(id).contains("pick"):
			axe = String(id)
			break
	if axe != "":
		pc.inventory.append({"item": axe, "qty": 1, "spoil": 0.0})
	if Paths.pave(w, defs, pc, "forest_path") != "":
		return "pave refused"
	var a := {"type": "walk", "path": [], "progress": 0}
	Paths.arrive(w, defs, pc, a)
	if a.has("lay") or a.has("clear") or pc.ai.has("pave"):
		return "as you walk: %s, pave %s" % [a, pc.ai.get("pave")]
	if not w.events.any(func(e): return e.kind == "paving_stopped" and String(e.data.get("why", "")).begins_with("Too worn")):
		return "no paving_stopped"
	# a worn villager is refused the song, and stops laying for the day
	var v = null
	for m in Places.members(w, home):
		if m.id != pc.id and m.alive and m.kind == "person":
			v = m
			break
	if v != null:
		v.skills[Oaksong.SKILL] = 2.0
		v.needs.rest = weak + 1.0
		if not Paths.song_refusal(w, defs, v, "forest_path").begins_with("Too worn"):
			return "a worn villager may sing"
		w.path_plans[Paths.index(w, t)] = "forest_path"
		var laid := Paths._lay_some(w, defs, v, 3)
		if Paths.at(w, t) == "forest_path":
			return "a worn villager sang it (%d)" % laid
		v.needs.rest = 100.0
		laid = Paths._lay_some(w, defs, v, 3)
		print("  (rested, the villager laid %d; the plan's tile is %s)" % [laid, Paths.at(w, t)])
	return ""


# --- C: an NPC head sends away the disliked --------------------------------------------------------------

## A village of the made land with `n` or more grown people, its head not the player: [w, place, head, the grown].
func _village(n := 5) -> Array:
	for sd in [3, 5, 8, 1, 11]:
		var w := _world_made(sd)
		var pc_home := Places.home_id(w, w.pc_entity())
		for pl in w.map.places:
			var pid := String(pl.id)
			if pid == pc_home or not w.place_ids.has(pid):
				continue
			var grown: Array = Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("trader") and not m.ai.has("undead") and Trouble._grown(w, defs, m))
			var head = Trouble.decider(w, defs, pid)
			if grown.size() >= n and head != null and head.id != w.pc:
				return [w, pid, head, grown]
	return []


## Everyone but `e` of `grown` holds `v` of them.
func _all_think(w: World, grown: Array, e, v: float) -> void:
	for o in grown:
		if o != e:
			w.opinions[Vector2i(o.id, e.id)] = v


func an_npc_head_sends_away_the_disliked() -> String:
	var got := _village()
	if got.is_empty():
		return "no village of five grown on five made lands"
	var w: World = got[0]
	var pid: String = got[1]
	var head = got[2]
	var grown: Array = got[3]
	for o in grown:
		for e in grown:
			if o != e:
				w.opinions[Vector2i(o.id, e.id)] = 10.0
	var others: Array = grown.filter(func(m): return m != head)
	var x = others[0]
	var y = others[1]
	if Expel.disliked(w, defs, pid, head) != null:
		return "someone disliked in a village that likes everyone"
	# y: a quarrel with two only (not most)
	w.opinions[Vector2i(others[2].id, y.id)] = -80.0
	w.opinions[Vector2i(head.id, y.id)] = -80.0
	if Expel.disliked(w, defs, pid, head) != null:
		return "two against one is a verdict"
	# x: most of them, the head too
	_all_think(w, grown, x, -30.0)
	w.opinions[Vector2i(head.id, x.id)] = -30.0
	w.opinions[Vector2i(y.id, x.id)] = 5.0   # (one who doesn't mind them: the mean is still -21)
	if Expel.disliked(w, defs, pid, head) != x:
		return "the disliked not found: %s" % [Expel.disliked(w, defs, pid, head)]
	# not if the head likes them
	w.opinions[Vector2i(head.id, x.id)] = 5.0
	if Expel.disliked(w, defs, pid, head) == x:
		return "sent away though the head likes them"
	w.opinions[Vector2i(head.id, x.id)] = -30.0
	var told = Expel.judge(w, defs, pid)
	if told != x:
		return "judge sent %s" % [told]
	var u = x.ai.get(Bent.UNWELCOME)
	if not u is Dictionary or int(u.get("hd", 0)) != 1 or String(u.p) != pid:
		return "UNWELCOME: %s" % [u]
	var ev = w.events[-1]
	if ev.kind != "told_to_leave" or int(ev.who[0]) != head.id or int(ev.who[1]) != x.id or not ev.data.has("disliked"):
		return "the event: %s" % [ev]
	if y.ai.has(Bent.UNWELCOME):
		return "the quarrelled-with was sent too"
	# gone at the leave days' end, by the head's word
	w.time = int(u.until) + 1
	Bent._unwelcome_day(w, defs)
	if Places.home_id(w, x) == pid:
		return "still living there after the days"
	# a year's rest for the village
	var z = others[2]
	_all_think(w, grown, z, -40.0)
	w.time += Clock.DAY
	if Expel.judge(w, defs, pid) != null:
		return "sent another a day later"
	print("  (%s: %s sent away by %s; gone to %s)" % [pid, x.name, head.name, Places.home_id(w, x)])
	return ""


func rarely() -> String:
	var got := _village()
	if got.is_empty():
		return "no village"
	var w: World = got[0]
	# everyone in every village disliked by everyone: the cap is the chance and the year's rest
	var told := {}
	var grown_by := {}
	for pl in w.map.places:
		var pid := String(pl.id)
		grown_by[pid] = Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive)
	var days := 2 * Clock.year_days(defs.config.calendar)
	var first := {}
	for d in days:
		for pid in grown_by:
			for o in grown_by[pid]:
				for e in grown_by[pid]:
					if o != e:
						w.opinions[Vector2i(o.id, e.id)] = -40.0
		var n0 := w.events.size()
		Expel.day(w, defs)
		for i in range(n0, w.events.size()):
			var ev = w.events[i]
			if ev.kind == "told_to_leave" and ev.data.has("disliked"):
				var p := String(ev.data.place)
				told[p] = int(told.get(p, 0)) + 1
				if not first.has(p):
					first[p] = d
		w.time += Clock.DAY
	var most := 0
	for p in told:
		most = maxi(most, int(told[p]))
	if most > 2:
		return "a village sent %d away in two years: %s" % [most, told]
	if told.is_empty():
		return "nobody ever sent away (two years of everyone disliked)"
	var waits: Array = first.values()
	var mean := 0.0
	for x in waits:
		mean += float(x)
	mean /= float(waits.size())
	print("  (two years, everyone disliked: %s; first after %.1f days on average)" % [told, mean])
	# nobody disliked: nobody sent away
	var w2 := _world_made()
	var n1 := w2.events.size()
	for d in days:
		Expel.day(w2, defs)
		w2.time += Clock.DAY
	for i in range(n1, w2.events.size()):
		if w2.events[i].kind == "told_to_leave" and w2.events[i].data.has("disliked"):
			return "sent away with nobody disliked: %s" % [w2.events[i]]
	return ""


func the_player_can_be_sent_away() -> String:
	var got := _village(4)
	if got.is_empty():
		return "no village"
	var w: World = got[0]
	var pid: String = got[1]
	var head = got[2]
	var pc = w.pc_entity()
	if not Trouble._grown(w, defs, pc):
		print("  (the player was %.1f years old: made 25)" % (float(w.time - int(pc.born)) / float(Clock.year_seconds(defs.config.calendar))))
		pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	_move_in(w, pc, pid)
	if Places.home_id(w, pc) != pid:
		return "the player didn't move in"
	var grown: Array = Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("trader") and Trouble._grown(w, defs, m))
	if Trouble.decider(w, defs, pid) == pc:
		_pe(w, pid).ai["head"] = head.id
	_all_think(w, grown, pc, -35.0)
	var dec = Trouble.decider(w, defs, pid)
	w.opinions[Vector2i(dec.id, pc.id)] = -35.0
	var told = Expel.judge(w, defs, pid)
	if told != pc:
		return "judge sent %s (decider %s, head %s, disliked %s, refusal '%s', grown %d, pc grown %s)" % [told, dec.name, head.name, Expel.disliked(w, defs, pid, dec), Expel.refusal(w, defs, dec, pc), grown.size(), Trouble._grown(w, defs, pc)]
	var ev = w.events[-1]
	if ev.kind != "told_to_leave" or int(ev.who[1]) != pc.id or not ev.data.has("disliked"):
		return "the event: %s" % [ev]
	var u = pc.ai.get(Bent.UNWELCOME)
	var days := int(Bent.cfg(defs).hostile.get("leave_days", 3))
	if not u is Dictionary or int(u.until) != int(u.t) + days * Clock.DAY:
		return "UNWELCOME %s (leave days %d)" % [u, days]
	w.time = int(u.until) + 1
	Bent._unwelcome_day(w, defs)
	if Places.home_id(w, pc) == pid:
		return "the player still lives there"
	return ""


func _move_in(w: World, e, pid: String) -> void:
	preload("res://sim/systems/moving.gd").move(w, defs, e, pid, "test")


# --- D: the designer's world ------------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.get("error", "")]
	var w: World = r.world
	w._defs = defs
	var before: Array = Array(Invariants.check(w, defs))
	var grounds := 0
	var olds := 0
	var moved := ""
	for pl in w.map.places:
		var pid := String(pl.id)
		var pe = _pe(w, pid)
		if pe == null or not pe.ai.has("graves_rows"):
			continue
		grounds += 1
		olds += (Graves.move_info(w, defs, pid).old as Array).size()
		if moved != "":
			continue
		var head = Places.head_of(w, defs, pid)
		if head == null:
			continue
		var spot := _good_spot(w, pid)
		if spot.x < 0:
			continue
		var n := _graves(w).size()
		var why := Graves.move_ground(w, defs, head, pid, spot)
		if why != "":
			return "%s's head couldn't plan it: %s" % [pid, why]
		var w2 := _reload(w)
		if _form(w) != _form(w2):
			return "reloaded mid-move differently: " + _diff(_form(w), _form(w2))
		why = _finish_move(w, pid, head)
		if why != "":
			return why
		if Graves.marker_tile(pe) != spot or _graves(w).size() != n:
			return "%s after the move: middle %s (spot %s), %d graves (was %d)" % [pid, Graves.marker_tile(pe), spot, _graves(w).size(), n]
		moved = "%s by %s to %s" % [pid, head.name, spot]
	print("  (%d grounds, %d graves in older blocks; moved %s)" % [grounds, olds, moved])
	var t_run := Time.get_ticks_msec()
	Sim.run(w, defs, Clock.DAY)
	print("  (a day run in %.1f s)" % ((Time.get_ticks_msec() - t_run) / 1000.0))
	var after: Array = Array(Invariants.check(w, defs))
	var fresh := after.filter(func(p): return not p in before)
	return "" if fresh.is_empty() else "new invariant problems: %s" % [fresh]
