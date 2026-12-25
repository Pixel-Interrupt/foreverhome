extends SceneTree
## 1.1 thornwall (the designer, 2026-12-21, the hunting major): "Oaksingers sing standing mature trees
## into a barrier that works as a palisade, and sing gates in it; only on existing mature trees, never
## empty tiles; sung as you walk (like a sung path) or a tile at a time" (sim/systems/oaksong.gd).
## What 1.1 adds is reached through `load()` at run time, so on a build without it each scenario
## fails with a reason instead of the script failing to compile. tests/test_thorn110.py runs it.
##   godot --headless --path game --script res://tools/check_thorn110.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Cover := preload("res://sim/systems/cover.gd")

const WALL := "sing_thornwall"
const GATE := "sing_thorn_gate"
const SKILL := "oaksinging"

var defs: Defs
var O   # sim/systems/oaksong.gd, loaded at run time (see the header)
var S   # sim/systems/saplings.gd


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	O = load("res://sim/systems/oaksong.gd")
	S = load("res://sim/systems/saplings.gd")
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["thornwall_is_a_wall_in_the_data", "sung_only_from_a_standing_tree", "a_tile_at_a_time_raises_a_wall",
			"a_gate_opens_like_a_wooden_gate", "sung_as_you_walk", "too_worn_and_singing_stops",
			"villagers_close_a_gap_in_their_wall", "never_at_the_players_home", "a_reload_keeps_the_wall_and_the_song"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name) if _has_thornwall() else "no thornwall in this build (no sing_thornwall, thornwall, or thorn_gate)"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _has_thornwall() -> bool:
	return defs.has("processes", WALL) and defs.has("processes", GATE) and defs.has("structures", "thornwall") and defs.has("structures", "thorn_gate")


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _singer(e, level := 2.0) -> void:
	e.skills[SKILL] = level
	_feed(e)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


## A run of `n` grass tiles going east, outside every place, nothing built on or beside it, grass the
## row above and below.
func _grass_run(w: World, n: int, near := Vector2i(80, 140)) -> Array:
	for r in 80:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var a := near + Vector2i(dx, dy)
				var ok := true
				for k in n:
					for yy in [-1, 0, 1]:
						var p := a + Vector2i(k, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
							ok = false
				if ok:
					var out := []
					for k in n:
						out.append(a + Vector2i(k, 0))
					return out
	return []


## Standing woods on `p` (a tree grown there: nothing felled).
func _tree_at(w: World, p: Vector2i) -> void:
	Work.work_out(w, defs, p, "forest")
	for pid in ["fell_timber", "cut_poles", "chop_firewood"]:
		if w.depleted.has(pid):
			w.depleted[pid].erase(p)


## Runs the world until `e`'s action is over (at most `most` seconds), feeding them.
func _until_done(w: World, e, most := 6 * Clock.HOUR) -> void:
	var end := w.time + most
	while e.action != null and w.time < end:
		Sim.step(w, defs)
		if w.time % 600 == 0:
			_feed(e)


## The player walks to `to` a d-pad step at a time (the screen's way); true there.
func _step_to(w: World, to: Vector2i, most_ticks := 30000) -> bool:
	var pc := w.pc_entity()
	for k in most_ticks:
		var owed: bool = pc.action != null and (pc.action.has("thorn") or pc.action.has("lay"))
		if pc.pos == to and not owed:
			pc.action = null
			return true
		var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
		if pc.action == null or (dir_walk and pc.action.path.is_empty() and not owed):
			var d: Vector2i = to - pc.pos
			var step := Vector2i(signi(d.x), 0) if d.x != 0 else Vector2i(0, signi(d.y))
			if Commands.apply(w, defs, {"type": "walk_dir", "dx": step.x, "dy": step.y}) != "":
				return false
		Sim.step(w, defs)
		if k % 120 == 0:
			_feed(pc)
	return false


func _type_at(w: World, p: Vector2i) -> String:
	var s = w.structure_at(p)
	return "" if s == null else String(s.type)


# --- scenarios ------------------------------------------------------------------------------------

func thornwall_is_a_wall_in_the_data() -> String:
	var tw: Dictionary = defs.get_def("structures", "thornwall")
	var pal: Dictionary = defs.get_def("structures", "palisade")
	if float(tw.get("cover", 0.0)) != float(pal.cover) or int(tw.get("climb_rounds", 0)) != int(pal.climb_rounds):
		return "a thornwall should take cover and a climb as a palisade does: %s" % [tw]
	if tw.has("build"):
		return "a thornwall is sung, never built from the Build list"
	if not bool(defs.get_def("structures", "thorn_gate").get("gate", false)):
		return "the thorn gate is no gate"
	for pid in [WALL, GATE]:
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) != SKILL or not d.has("sung") or not bool(d.get("requires", {}).get("taught", false)):
			return "%s should be a taught song of Oaksinging with a price" % pid
	if String(defs.get_def("processes", WALL).sings_wall) != "thornwall" or String(defs.get_def("processes", GATE).sings_wall) != "thorn_gate":
		return "the songs sing the wrong things"
	return ""


func sung_only_from_a_standing_tree() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	if run.is_empty():
		return "no open ground to test on"
	pc.pos = run[0]
	if Work.check(w, defs, pc, WALL).why == "":
		return "sung without knowing Oaksinging"
	_singer(pc)
	var why: String = Work.check(w, defs, pc, WALL).why
	if why == "" or not why.contains("standing tree"):
		return "sung on open grass: %s" % why
	_tree_at(w, run[1])
	w.depleted["fell_timber"] = {run[1]: w.time + 30 * Clock.DAY}   # a stump
	pc.pos = run[1]
	if Work.check(w, defs, pc, WALL).why == "":
		return "sung on a felled tree's stump"
	w.depleted["fell_timber"].erase(run[1])
	w.add_structure(defs, "young_tree", run[2])
	pc.pos = run[2]
	if Work.check(w, defs, pc, WALL).why == "":
		return "sung on a young tree"
	Work.work_out(w, defs, run[3], "forest_floor")
	pc.pos = run[3]
	if Work.check(w, defs, pc, WALL).why == "":
		return "sung on forest floor"
	_tree_at(w, run[4])
	pc.pos = run[4]
	why = Work.check(w, defs, pc, WALL).why
	if why != "":
		return "refused under a standing tree: %s" % why
	if Work.check(w, defs, pc, WALL).source != run[4]:
		return "the tree sung isn't the one underfoot"
	w.time = 3 * int(defs.config.calendar.season_days) * Clock.DAY + 9 * Clock.HOUR   # winter
	if Work.check(w, defs, pc, WALL).why == "":
		return "sung in winter"
	return ""


func a_tile_at_a_time_raises_a_wall() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 5)
	_singer(pc)
	_tree_at(w, run[2])
	pc.pos = run[2]
	var rest0 := float(pc.needs.rest)
	var water0 := float(pc.needs.water)
	var sk0 := float(pc.skills[SKILL])
	if Commands.apply(w, defs, {"type": "work", "process": WALL, "repeat": false}) != "":
		return "refused: %s" % Work.check(w, defs, pc, WALL).why
	var t0 := w.time
	_until_done(w, pc)
	if _type_at(w, run[2]) != "thornwall":
		return "no thornwall where the tree stood: %s" % _type_at(w, run[2])
	if w.time - t0 < int(defs.get_def("processes", WALL).labour_minutes) * 60 * 0.5:
		return "sung in %d s" % (w.time - t0)
	if not w.map.walled(run[2]):
		return "the thornwall doesn't close its tile"
	if w.map.terrain_at(run[2]) != "forest_floor":
		return "the ground under it is %s, not forest floor (the tree could be felled from beside it)" % w.map.terrain_at(run[2])
	if float(pc.needs.rest) >= rest0 or float(pc.needs.water) >= water0:
		return "the song cost nothing: rest %.1f -> %.1f, water %.1f -> %.1f" % [rest0, pc.needs.rest, water0, pc.needs.water]
	if float(pc.skills[SKILL]) <= sk0:
		return "Oaksinging didn't grow"
	if w.events.filter(func(ev): return ev.kind == "sang_wall").is_empty():
		return "no sang_wall event"
	# nobody walks onto it; the singer, on it, steps off; a route goes round it
	var other = null
	for o in w.living_people():
		if o.id != pc.id:
			other = o
			break
	if Doors.wall_refusal(w, defs, other, run[1], run[2]) == "":
		return "a step onto the thornwall is allowed"
	if Doors.wall_refusal(w, defs, pc, run[2], run[3]) != "":
		return "the singer can't step off it"
	var route := Pathing.find(w.map, run[1], run[3])
	if route.is_empty() or route.any(func(p): return Vector2i(p) == run[2]):
		return "a route goes through the thornwall: %s" % [route]
	# a fight: it is a stretch of cover a tile long
	var st := Cover.stretches(w, defs).filter(func(x): return x.tiles.has(run[2]))
	if st.is_empty() or absf(float(st[0].cover) - 0.25) > 1e-6:
		return "no cover from the thornwall in a fight"
	return _problems(w)


func a_gate_opens_like_a_wooden_gate() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 5)
	_singer(pc)
	for k in [1, 2, 3]:
		_tree_at(w, run[k])
		O.raise_wall(w, defs, pc, run[k], "thornwall")
	pc.pos = run[2] + Vector2i(0, 1)   # beside the middle one (and the two either side)
	var c: Dictionary = Work.check(w, defs, pc, GATE)
	if c.why != "":
		return "a gate refused beside a thornwall: %s" % c.why
	if Commands.apply(w, defs, {"type": "work", "process": GATE, "repeat": false}) != "":
		return "the gate song refused"
	var at: Vector2i = c.source
	_until_done(w, pc)
	if _type_at(w, at) != "thorn_gate" or w.gate_at(at) == null:
		return "no thorn gate at %s: %s" % [at, _type_at(w, at)]
	if w.map.walled(at):
		return "the gate's tile is still shut"
	var friend = w.living_people().filter(func(o): return o.id != pc.id)[0]
	var from := at + Vector2i(0, -1)
	if Doors.wall_refusal(w, defs, friend, from, at) != "":
		return "a friend can't walk through the gate"
	friend.hostile = true
	var barred := Doors.wall_refusal(w, defs, friend, from, at)
	friend.hostile = false
	if barred == "":
		return "the gate isn't barred to a hostile"
	# a gate on open ground is refused: only a tree or a thornwall
	pc.pos = run[4] + Vector2i(1, 1)
	if Work.check(w, defs, pc, GATE).why == "":
		return "a gate sung with no tree or thornwall"
	return _problems(w)


func sung_as_you_walk() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 7)
	_singer(pc)
	for k in [1, 2, 4, 5]:
		_tree_at(w, run[k])
	pc.pos = run[0]
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"}) != "":
		return "singing as you walk refused: %s" % O.walk_refusal(w, defs, pc)
	var t0 := w.time
	if not _step_to(w, run[6]):
		return "the walk didn't get there: at %s, %s" % [pc.pos, pc.action]
	for k in [1, 2, 4, 5]:
		if _type_at(w, run[k]) != "thornwall":
			return "tree %d stepped onto isn't thornwall: %s" % [k, _type_at(w, run[k])]
	for k in [0, 3, 6]:
		if _type_at(w, run[k]) != "":
			return "open ground %d became %s" % [k, _type_at(w, run[k])]
	var took := w.time - t0
	var tws: int = int(defs.config.clock.tile_walk_seconds)
	if took < 4 * 30 * 60:
		return "four trees sung in %d s (a song is %d minutes)" % [took, int(defs.get_def("processes", WALL).labour_minutes)]
	if took > 4 * 2 * 60 * 60 + 6 * tws * 3:
		return "far too slow: %d s" % took
	Commands.apply(w, defs, {"type": "sing_walk", "wall": ""})
	if pc.ai.has("thorn_walk"):
		return "singing as you walk doesn't stop"
	return _problems(w)


func too_worn_and_singing_stops() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 5)
	_singer(pc)
	for k in [1, 2, 3]:
		_tree_at(w, run[k])
	pc.pos = run[0]
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"}) != "":
		return "refused fed and rested"
	pc.needs.rest = 12.0
	for k in 3000:
		if pc.pos == run[3] or not pc.ai.has("thorn_walk"):
			break
		if pc.action == null or (pc.action.type == "walk" and pc.action.has("dir") and pc.action.path.is_empty() and not pc.action.has("thorn")):
			Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
		Sim.step(w, defs)
		pc.needs.rest = minf(float(pc.needs.rest), 12.0)
	if pc.ai.has("thorn_walk"):
		return "still singing as they walk, too worn"
	if w.events.filter(func(ev): return ev.kind == "singing_stopped").is_empty():
		return "no word of why it stopped"
	if _type_at(w, run[1]) == "thornwall":
		return "a tree sung while too worn"
	# nor can it be turned on while too worn, nor by someone who doesn't know the song
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"}) == "":
		return "turned on while too worn"
	pc.skills.erase(SKILL)
	_feed(pc)
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"}) == "":
		return "turned on without Oaksinging"
	return ""


## A village not the player's with a palisade, two standing trees in its line, then another palisade:
## [villager, first tree, second tree] (or [] if it can't be laid out).
func _gap_village(w: World, home := "brackenford") -> Array:
	var v = null
	for o in Places.members(w, home):
		if o.id != w.pc and o.alive and o.kind == "person":
			v = o
			break
	if v == null:
		return []
	_singer(v, 4.0)
	var a := Places.area(w, home)
	for y in [a.position.y - 3, a.end.y + 2]:
		var x0 := a.position.x
		var ok := true
		for k in range(-1, 9):
			for yy in [-1, 0, 1]:
				var p := Vector2i(x0 + k, y + yy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.map.has_tag(p, "water"):
					ok = false
		if not ok:
			continue
		for k in range(-1, 9):
			Work.work_out(w, defs, Vector2i(x0 + k, y), "grass")
		w.add_structure(defs, "palisade", Vector2i(x0, y))
		_tree_at(w, Vector2i(x0 + 3, y))
		_tree_at(w, Vector2i(x0 + 4, y))
		w.add_structure(defs, "palisade", Vector2i(x0 + 5, y))
		return [v, Vector2i(x0 + 3, y), Vector2i(x0 + 4, y)]
	return []


func villagers_close_a_gap_in_their_wall() -> String:
	var w := _world()
	var g := _gap_village(w)
	if g.is_empty():
		return "couldn't lay out the gap"
	var v = g[0]
	var tg: Vector2i = O.thorn_choice(w, defs, v)
	if tg != g[1]:
		return "the gap's first tree not chosen: %s (want %s)" % [tg, g[1]]
	# the bubble: the planting chore walks them there to sing it
	var goal: Dictionary = S.chore(w, defs, v)
	if not goal.has("thorn"):
		return "the chore doesn't take the gap: %s" % [goal]
	w.pc_entity().pos = g[1] + Vector2i(0, 4)   # the player beside the village: it lives in the bubble
	for k in 12:
		Sim.step(w, defs)
	if v.tier != 1:
		return "the village isn't in the bubble (tier %d)" % v.tier
	v.pos = g[1] + Vector2i(0, 1)
	v.action = null
	for k in 200:
		S.act(w, defs, v, goal)
		if v.action != null and String(v.action.get("type", "")) == "work":
			break
		while v.action != null and String(v.action.get("type", "")) == "walk":
			Sim.step(w, defs)
	if v.pos != g[1] or v.action == null or String(v.action.get("process", "")) != WALL:
		return "they didn't stand under the tree and sing: at %s, %s" % [v.pos, v.action]
	for k in 600:   # the round itself (the AI left out: it may weigh another chore meanwhile)
		if v.action == null:
			break
		Work.tick(w, defs, v, 30)
		w.time += 30
	if _type_at(w, g[1]) != "thornwall":
		var evs := w.events.filter(func(ev): return v.id in ev.who).slice(-6).map(func(ev): return "%s %s" % [ev.kind, ev.data])
		return "the first tree wasn't sung: %s; %s at %s; %s" % [_type_at(w, g[1]), v.action, v.pos, evs]
	# away (the hourly tier, the day step): the next tree at once, then nothing left to close
	var hours: float = O.thorn_away(w, defs, v)
	if hours <= 0.0 or _type_at(w, g[2]) != "thornwall":
		return "away, the second tree wasn't sung (%.2f h): %s" % [hours, _type_at(w, g[2])]
	if O.thorn_choice(w, defs, v) != Vector2i(-1, -1):
		return "a gap still seen once closed: %s" % O.thorn_choice(w, defs, v)
	# a gap of open ground (no tree) is never sung: palisades are built there
	var w2 := _world()
	var g2 := _gap_village(w2)
	Work.work_out(w2, defs, g2[1], "grass")
	if O.thorn_choice(w2, defs, g2[0]) != Vector2i(-1, -1):
		return "a gap with open ground in it taken for thorn"
	return _problems(w)


func never_at_the_players_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var g := _gap_village(w, home)
	if g.is_empty():
		return "couldn't lay out a gap at the player's home"
	if O.thorn_choice(w, defs, g[0]) != Vector2i(-1, -1):
		return "a villager of the player's home walled it with thorn"
	if S.chore(w, defs, g[0]).has("thorn"):
		return "the chore offers it at the player's home"
	# but the player may sing it there themselves
	_singer(pc)
	pc.pos = g[1]
	if Work.check(w, defs, pc, WALL).why != "":
		return "the player can't sing the tree in their own wall's gap: %s" % Work.check(w, defs, pc, WALL).why
	return ""


func a_reload_keeps_the_wall_and_the_song() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	_singer(pc)
	for k in [1, 2, 3, 4]:
		_tree_at(w, run[k])
	pc.pos = run[0]
	Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"})
	if not _step_to(w, run[2]):
		return "the first walk didn't get there"
	# half-way through the third tree's song
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	for k in 4000:
		if pc.action != null and pc.action.has("thorn") and int(pc.action.thorn_left) < Work.labour_seconds(defs, pc, WALL, w) / 2:
			break
		Sim.step(w, defs)
	if pc.action == null or not pc.action.has("thorn"):
		return "no song under way to reload: %s" % [pc.action]
	var w2 := _reload(w)
	if _form(w) != _form(w2):
		return "the save doesn't round-trip the song under way"
	for k in [1, 2]:
		if _type_at(w2, run[k]) != "thornwall" or not w2.map.walled(run[k]):
			return "tree %d not a closed thornwall after a reload" % k
	if String(w2.pc_entity().ai.get("thorn_walk", "")) != "thornwall":
		return "singing as you walk not kept"
	for ww in [w, w2]:
		_step_to(ww, run[5])
		Sim.run(ww, defs, 2 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "the reloaded world went on differently"
	if _type_at(w2, run[3]) != "thornwall" or _type_at(w2, run[4]) != "thornwall":
		return "the song under way, reloaded, didn't finish"
	return _problems(w2)
