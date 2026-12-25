extends SceneTree
## 0.95 (the designer's notes of 2026-12-19), the simulation's half:
##  1. walls block everyone's walking: a ring of palisade shuts its inside off (no route, a step
##     refused to the player, a villager, and a beast); a gate on a wall's tile opens it to friends
##     and stays barred to hostiles; gates may stand on a wall or in its line, nowhere else;
##  2. older worlds get gates once on load where walls cross roads and paths and in the gaps of walls
##     in a line (stamped on the homestead entity's ai, so the sliced autosave carries it as the whole
##     save does), and not again; every dwelling and store stays reachable from its village's middle;
##  3. the player takes a chore on themselves: it is theirs (housemates' claims full), a flag marks
##     where, and it goes when done, given up, or a day on; Bury says where the burial ground is;
##  4. a trader never sets out loaded past their carry limit (a real village's goods), an overloaded
##     one sheds the rest on load, and none is over over days of play; on the designer's world too.
##   godot --headless --path game --script res://tools/check_life095.gd [-- --only NAME] [--playtest <world.json>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Building := preload("res://sim/systems/building.gd")
const Gates := preload("res://sim/systems/gates.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Claims := preload("res://sim/systems/claims.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Far := preload("res://sim/systems/far.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-19T00:00:00Z"
const V := "0.95.0-check"
const SEED := 5

var defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["walls_block_everyone", "gates_go_on_walls", "gates_once_on_load", "a_chore_of_your_own",
			"bury_says_where", "traders_within_their_limit", "the_designers_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func fresh() -> World:
	var w := World.new()
	w.found(defs, SEED, UTC)
	return w


## A free rectangle of open ground near the player: its top-left, or (-1, -1).
func open_box(w: World, size: Vector2i) -> Vector2i:
	var pc = w.pc_entity()
	for r in range(4, 80):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = pc.pos + Vector2i(dx, dy)
				if _clear(w, Rect2i(o, size)):
					return o
	return Vector2i(-1, -1)


func _clear(w: World, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or w.structure_at(p) != null or Building.plan_at(w, defs, p) != null or w.map.terrain_at(p) in ["path", "ford"]:
				return false
	for e in w.entities.values():
		if e.alive and e.pos != null and r.grow(1).has_point(e.pos):
			return false
	return true


## A pen of palisade 9 wide and 5 tall with its top-left at o: inside x o+1..o+7, y o+1..o+3.
func ring_at(w: World, o: Vector2i) -> void:
	for x in [0, 3, 6]:
		w.add_structure(defs, "palisade", o + Vector2i(x, 0), 0.0, false)
		w.add_structure(defs, "palisade", o + Vector2i(x, 4), 0.0, false)
	w.add_structure(defs, "palisade_ns", o + Vector2i(0, 1), 0.0, false)
	w.add_structure(defs, "palisade_ns", o + Vector2i(8, 1), 0.0, false)
	w.index_structures(defs)


func _gates_at(w: World) -> int:
	var n := 0
	for s in w.structures:
		if bool(defs.get_def("structures", String(s.type)).get("gate", false)):
			n += 1
	return n


func _reload(w: World) -> World:
	var d: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, V)))
	return Codec.from_dict(d, defs).world


# --- 1. walls and gates ------------------------------------------------------------------------------

func walls_block_everyone() -> String:
	var w := fresh()
	var o := open_box(w, Vector2i(11, 11))
	if o.x < 0:
		return "no open ground"
	o += Vector2i(1, 3)
	ring_at(w, o)
	var inside := o + Vector2i(4, 2)
	var outside := o + Vector2i(4, -2)
	if not Pathing.find(w.map, outside, inside).is_empty():
		return "a way in through a whole ring of palisade"
	var pc = w.pc_entity()
	if Doors.step_refusal(w, defs, pc, o + Vector2i(4, -1), o + Vector2i(4, 0)) == "":
		return "the player may step onto the palisade"
	# the player's pad: a step at the wall is refused
	pc.pos = o + Vector2i(4, -1)
	pc.action = null
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 0, "dy": 1})
	if pc.action == null or not pc.action.get("path", []).is_empty():
		return "the pad walked into the wall: %s" % str(pc.action)
	var mate = null
	for e in Priorities.members(w, Places.home_id(w, pc)):
		if e.id != pc.id:
			mate = e
	if mate != null and Doors.step_refusal(w, defs, mate, o + Vector2i(4, -1), o + Vector2i(4, 0)) == "":
		return "a villager may step onto the palisade"
	var beast := Entity.new()
	beast.kind = "animal"
	beast.hostile = true
	if Doors.wall_refusal(w, null, beast, o + Vector2i(4, -1), o + Vector2i(4, 0)) == "":
		return "a beast may step onto the palisade"
	# a gate on the wall's middle tile of the top row
	var gt := o + Vector2i(4, 0)
	if Building.placement_problem(w, defs, "wooden_gate", gt) != "":
		return "a gate refused on the wall: %s" % Building.placement_problem(w, defs, "wooden_gate", gt)
	w.add_structure(defs, "wooden_gate", gt, 0.0)
	var way: Array = Pathing.find(w.map, outside, inside)
	if way.is_empty() or not way.has(gt):
		return "no way in by the gate: %s" % str(way)
	if Doors.step_refusal(w, defs, pc, o + Vector2i(4, -1), gt) != "":
		return "the gate barred the player"
	if mate != null and Doors.step_refusal(w, defs, mate, o + Vector2i(4, -1), gt) != "":
		return "the gate barred a villager"
	if Doors.wall_refusal(w, null, beast, o + Vector2i(4, -1), gt) == "":
		return "the gate let a hostile beast through"
	var raider := Entity.new()
	raider.kind = "person"
	raider.ai["raid"] = {"stage": "going"}
	if Doors.wall_refusal(w, defs, raider, o + Vector2i(4, -1), gt) == "":
		return "the gate let a raider through"
	# a hostile's route goes round the gate (here there is none round: the plain way, stopped at it)
	var hr: Array = Doors.route(w, defs, raider, outside, inside)
	print("  (a raider's route: %d tiles, through the gate: %s)" % [hr.size(), hr.has(gt)])
	# someone standing on a wall (a climber) can step off it
	if Pathing.find(w.map, o + Vector2i(1, 0), inside).is_empty():
		return "no way off a wall tile"
	return ""


func gates_go_on_walls() -> String:
	var w := fresh()
	var o := open_box(w, Vector2i(14, 5))
	if o.x < 0:
		return "no open ground"
	o += Vector2i(1, 2)
	w.add_structure(defs, "palisade", o, 0.0)
	if Building.placement_problem(w, defs, "wooden_gate", o + Vector2i(1, 0)) != "":
		return "refused on the palisade"
	if Building.placement_problem(w, defs, "stone_gate", o + Vector2i(3, 0)) != "":
		return "refused in the wall's line: %s" % Building.placement_problem(w, defs, "stone_gate", o + Vector2i(3, 0))
	if Building.placement_problem(w, defs, "wooden_gate", o + Vector2i(8, 0)) == "":
		return "allowed on open ground away from any wall"
	if Building.place(w, defs, "wooden_gate", o + Vector2i(1, 0), w.pc) != "":
		return "couldn't lay a gate's plan on the wall"
	if Building.placement_problem(w, defs, "stone_gate", o + Vector2i(1, 0)) == "":
		return "two gates planned on one tile"
	return ""


# --- 2. once on load ------------------------------------------------------------------------------

func gates_once_on_load() -> String:
	var w := fresh()
	var o := open_box(w, Vector2i(13, 5))
	if o.x < 0:
		return "no open ground"
	o += Vector2i(1, 2)
	w.add_structure(defs, "palisade", o, 0.0, false)
	w.add_structure(defs, "palisade", o + Vector2i(5, 0), 0.0, false)   # a gap of two at o+3, o+4
	# a palisade over a road tile
	var road := Vector2i(-1, -1)
	for y in range(w.map.height):
		for x in range(w.map.width):
			if road.x < 0 and w.map.terrain_at(Vector2i(x, y)) == "path" and _clear(w, Rect2i(x - 1, y, 3, 1)):
				road = Vector2i(x, y)
	if road.x >= 0:
		w.add_structure(defs, "palisade", road - Vector2i(1, 0), 0.0, false)
	w.index_structures(defs)
	var home = w.entities[w.homestead]
	if int(home.ai.get(Gates.STAMP, 0)) != 1:
		return "a new world isn't stamped"
	home.ai.erase(Gates.STAMP)   # as a world saved before 0.95
	var d: Dictionary = Codec.to_dict(w, defs, V)
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs).world
	if w2.gate_at(o + Vector2i(3, 0)) == null or w2.gate_at(o + Vector2i(4, 0)) == null:
		return "the gap wasn't gated"
	if road.x >= 0 and w2.gate_at(road) == null:
		return "the wall over the road wasn't gated"
	var n := _gates_at(w2)
	var d2 := Codec.to_dict(w2, defs, V)
	var found := false
	for e in d2.entities:
		if int(e.id) == w2.homestead and int(e.get("ai", {}).get(Gates.STAMP, 0)) == 1:
			found = true
	if not found:
		return "the stamp isn't in the save"
	var w3: World = Codec.from_dict(JSON.parse_string(Codec.to_json(d2)), defs).world
	if _gates_at(w3) != n:
		return "gated again on a second load (%d -> %d)" % [n, _gates_at(w3)]
	var un: Array = Gates.unreachable(w3, defs)
	if not un.is_empty():
		return "unreachable: %s" % str(un)
	return ""


# --- 3. chores --------------------------------------------------------------------------------------

func _bury_setup(w: World) -> Array:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	var dead = null
	var mates := []
	for e in Priorities.members(w, home):
		if e.id != pc.id:
			mates.append(e)
	if mates.size() < 2:
		return []
	dead = mates[0]
	dead.alive = false
	dead.died = w.time
	var at := Vector2i(-1, -1)
	for r in range(2, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := area.get_center() + Vector2i(dx, dy)
				if at.x < 0 and Places.on_outskirts(w, area, p) and w.map.walkable(p) and w.structure_at(p) == null and Building.plan_at(w, defs, p) == null:
					at = p
	var pl := {"id": w.new_id(), "type": "headstone", "pos": [at.x, at.y], "delivered": {}, "labour": 0.0, "of": dead.id}
	w.plans.append(pl)
	return [home, dead, mates[1], pl]


func a_chore_of_your_own() -> String:
	var w := fresh()
	var s := _bury_setup(w)
	if s.is_empty():
		return "no household to bury in"
	var home: String = s[0]
	var pl: Dictionary = s[3]
	var pc = w.pc_entity()
	var cid := "bury:%d" % int(s[1].id)
	if ChoreList.take_refusal(w, defs, pc, "brackenford" if home != "brackenford" else "homestead", cid) == "":
		return "took another household's chore"
	var why := ChoreList.take(w, defs, pc, home, cid)
	if why != "":
		return "take: " + why
	if not pc.ai.has("chore") or String(pc.ai.chore.id) != cid:
		return "not the player's chore"
	var b: Dictionary = Claims.board(w, defs, s[2])
	if int(b.keys.get("plan:%d" % int(pl.id), 0)) < Claims.MAX_HANDS:
		return "housemates would still take it: %s" % str(b.keys)
	var flag := {}
	for f in Flags.asked(w, defs):
		if String(f.note).begins_with("Bury"):
			flag = f
	if flag.is_empty() or int(flag.x) != int(pl.pos[0]) or int(flag.y) != int(pl.pos[1]):
		return "no flag at the grave: %s" % str(Flags.asked(w, defs))
	# done: the grave raised (here, the plan gone) takes it off the player's hands
	w.plans.erase(pl)
	ChoreList.player_hour(w, defs)
	if pc.ai.has("chore"):
		return "still the player's once done"
	var last: Dictionary = w.events[-1]
	if String(last.kind) != "chore_dropped" or String(last.data.why) != "done":
		return "no done event: %s" % str(last)
	# a day on, untouched: it goes
	w.plans.append(pl)
	ChoreList.take(w, defs, pc, home, cid)
	w.time += 25 * Clock.HOUR
	ChoreList.player_hour(w, defs)
	if pc.ai.has("chore") or String(w.events[-1].data.why) != "stale":
		return "not stale after a day"
	# given up
	w.time -= 25 * Clock.HOUR
	ChoreList.take(w, defs, pc, home, cid)
	Commands.apply(w, defs, {"type": "drop_chore"})
	if pc.ai.has("chore"):
		return "not given up"
	# saved: whole numbers and words, a reload the same
	ChoreList.take(w, defs, pc, home, cid)
	var w2 := _reload(w)
	if str(w2.pc_entity().ai.get("chore")) != str(pc.ai.get("chore")):
		return "changed by a reload: %s vs %s" % [str(w2.pc_entity().ai.get("chore")), str(pc.ai.get("chore"))]
	return ""


func bury_says_where() -> String:
	var w := fresh()
	var s := _bury_setup(w)
	if s.is_empty():
		return "no household"
	for c in ChoreList.now(w, defs, String(s[0])):
		if String(c.id).begins_with("bury:"):
			print("  (%s)" % c.text)
			if String(c.text).contains("tiles") or String(c.text).contains("middle of the village"):
				return ""
			return "no whereabouts: " + String(c.text)
	return "no bury chore"


# --- 4. traders -------------------------------------------------------------------------------------

func _traders_over(w: World) -> Array:
	var out := []
	for e in w.entities.values():
		if e.kind == "person" and e.alive and e.ai.has("trader"):
			var wt := Inventory.weight(defs, e.inventory)
			var lim := Inventory.carry_limit(defs, e)
			if wt > lim + 0.01:
				out.append("%s %.1f/%.1f" % [e.name, wt, lim])
	return out


func traders_within_their_limit() -> String:
	var w := fresh()
	Sim.run(w, defs, Clock.HOUR)   # the far places
	var places: Array = w.far.get("places", [])
	if places.is_empty():
		return "no far places"
	var p: Dictionary = places[0]
	p["goods"] = {"stone": 200, "poles": 200, "iron": 200, "barley": 200}   # a real village's goods, heavy
	w.far.erase("trader")
	Far._arrive(w, defs, p)
	if not _traders_over(w).is_empty():
		return "arrived over the limit: %s" % str(_traders_over(w))
	var tr = null
	for e in w.entities.values():
		if e.ai.has("trader"):
			tr = e
	if tr == null:
		return "no trader came"
	print("  (the trader carries %.1f of %.1f kg; the far place keeps %s)" % [Inventory.weight(defs, tr.inventory), Inventory.carry_limit(defs, tr), str(p.get("goods", {}))])
	# an overloaded one (from before) sheds on load, and only once
	Inventory.add(tr.inventory, "stone", 300)
	w.ledger_change("stone", 300)
	var w2 := _reload(w)
	if not _traders_over(w2).is_empty():
		return "still over after a load: %s" % str(_traders_over(w2))
	# fifteen days of play: nobody over at any day's end
	for d in 15:
		Sim.run(w2, defs, Clock.DAY)
		if not _traders_over(w2).is_empty():
			return "day %d: %s" % [d, str(_traders_over(w2))]
	return ""


# --- the designer's world -----------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		return ""
	var src := playtest.get_base_dir()
	var d := ProjectSettings.globalize_path("user://check_life095/playtest")
	DirAccess.make_dir_recursive_absolute(d.path_join("maps"))
	for f in DirAccess.get_files_at(d.path_join("maps")):
		DirAccess.remove_absolute(d.path_join("maps").path_join(f))
	DirAccess.copy_absolute(playtest, d.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), d.path_join("atlas.json"))
	for f in DirAccess.get_files_at(src.path_join("maps")):
		DirAccess.copy_absolute(src.path_join("maps").path_join(f), d.path_join("maps").path_join(f))
	var r := Store.new(d).load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	print("  (walled tiles %d, gates %d)" % [w.map.walled_tiles().size(), w._gate_at.size()])
	if int(w.entities[w.homestead].ai.get(Gates.STAMP, 0)) != 1:
		return "not stamped"
	var un: Array = Gates.unreachable(w, defs)
	if not un.is_empty():
		return "unreachable: %s" % str(un)
	if not _traders_over(w).is_empty():
		return "a trader over the limit on load: %s" % str(_traders_over(w))
	for i in 3:
		Sim.run(w, defs, Clock.DAY)
		if not _traders_over(w).is_empty():
			return "day %d: %s" % [i, str(_traders_over(w))]
	var n := _gates_at(w)
	var w2 := _reload(w)
	if _gates_at(w2) != n:
		return "a reload gated again"
	return ""
