extends SceneTree
## 0.74, the playtest notes' simulation parts (tests/test_notes074.py runs it):
##  - "Autumn notification interrupted and reset my road progress (which is like 4 hours)": a path's
##    tile, laid here or as you walk, keeps what was done when time stops; laying the same path there
##    again carries it on, a walk's tile left owing too, and a save and a load keep it;
##  - "Can do cutting down tree, grubbing, and making road all in one go when laying road as move but
##    not as a one off": "Lay X here" on a tree, a stump or a bush clears it first (the same clearing
##    as laying as you walk: an axe for a tree, the timber and roots into the pack), then lays the
##    path, one job; the villagers' chore never does;
##  - "Brida is still in a different house to the one with my flag": the player's world, run to the
##    day's turn, has the player and their partner under one roof (the flag's door is that roof's).
##   godot --headless --path game --script res://tools/check_notes074.gd -- [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["a_one_off_clears_a_tree_first", "a_one_off_grubs_a_bush_without_an_axe", "no_axe_no_felling",
			"the_villagers_chore_never_clears", "laying_here_again_carries_on", "a_walk_tile_left_owing_is_carried_on",
			"a_load_keeps_the_job", "open_ground_is_as_it_was", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n in only.split(","))
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():   # (nobody calls on the player, offers or asks while a scenario runs)
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _no_axe(w: World, e) -> void:
	for st in e.inventory.duplicate():
		if "axe" in String(st.item):
			Inventory.take(e.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## Runs on (fed) a tick at a time until `cond` holds or `most` game seconds pass; whether it held.
func _run_until(w: World, cond: Callable, most: int) -> bool:
	var pc = w.pc_entity()
	var end := w.time + most
	while w.time < end:
		if cond.call():
			return true
		_feed(pc)
		Sim.run(w, defs, Sim.TICK * 12)
	return cond.call()


## A tile of `terrain` with a ring of it round, nothing built, nearest home, outside every place.
func _open(w: World, terrain: String, margin := 1) -> Vector2i:
	var near: Vector2i = Places.home_area(w, w.pc_entity()).get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(2, near.y - 120), mini(w.map.height - 3, near.y + 120)):
		for x in range(maxi(2, near.x - 120), mini(w.map.width - 3, near.x + 120)):
			var d: int = absi(x - near.x) + absi(y - near.y)
			if d >= best_d:
				continue
			var all := true
			for dy in range(-margin, margin + 1):
				for dx in range(-margin, margin + 1):
					var q := Vector2i(x + dx, y + dy)
					if w.map.terrain_at(q) != terrain or w.structure_at(q) != null or not w.map.place_at(q).is_empty():
						all = false
			if all:
				best = Vector2i(x, y)
				best_d = d
	return best


## A grass tile beside a forest tile (both open, outside every place), for a walk into the woods:
## [grass, forest], nearest home.
func _edge(w: World) -> Array:
	var near: Vector2i = Places.home_area(w, w.pc_entity()).get_center()
	var best := []
	var best_d := 1 << 30
	for y in range(maxi(2, near.y - 100), mini(w.map.height - 3, near.y + 100)):
		for x in range(maxi(2, near.x - 100), mini(w.map.width - 3, near.x + 100)):
			var at := Vector2i(x, y)
			var dd: int = absi(x - near.x) + absi(y - near.y)
			if dd >= best_d or w.map.terrain_at(at) != "forest" or w.structure_at(at) != null or not w.map.place_at(at).is_empty():
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var g: Vector2i = at + d
				if w.map.terrain_at(g) == "grass" and w.structure_at(g) == null and w.map.place_at(g).is_empty():
					best = [g, at]
					best_d = dd
					break
	return best


# --- 4: the one-off clears the way --------------------------------------------------------

func a_one_off_clears_a_tree_first() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", 1)
	if at.x < 0:
		return "no woods"
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	var poles := Inventory.count(pc.inventory, "poles")
	var fw := Inventory.count(pc.inventory, "firewood")
	var err := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if err != "":
		return "refused: " + err
	var a = pc.action
	if a == null or a.type != "lay_path" or not a.has("clear") or int(a.get("clear_s", 0)) <= 0:
		return "no clearing in the job: %s" % [a]
	if not "fell_timber" in a.clear:
		return "a tree isn't felled first: %s" % [a.clear]
	var whole := Paths.job_seconds(defs, pc, a)
	var t0 := w.time
	# part way through the clearing the tree still stands and the job says so
	if not _run_until(w, func(): return int(pc.action.progress) * 3 >= int(a.clear_s), 24 * Clock.HOUR):
		return "no progress"
	if not w.map.has_tag(at, "forest") or not pc.action.has("clear"):
		return "cleared before its time"
	# past the clearing: the tree is down, the laying goes on in the same job
	if not _run_until(w, func(): return pc.action == null or not pc.action.has("clear"), 24 * Clock.HOUR):
		return "the clearing never ended"
	if pc.action == null:
		return "the job ended at the clearing (%s)" % _last(w, "paving_stopped")
	if w.map.has_tag(at, "forest"):
		return "the clearing left the tree (%s)" % w.map.terrain_at(at)
	if Paths.at(w, at) != "":
		return "laid before the laying"
	if not _run_until(w, func(): return pc.action == null, 24 * Clock.HOUR):
		return "never finished"
	if Paths.at(w, at) != "earth_path":
		return "no path laid (%s; %s)" % [Paths.at(w, at), _last(w, "paving_stopped")]
	if Inventory.count(pc.inventory, "poles") <= poles or Inventory.count(pc.inventory, "firewood") <= fw:
		return "the timber and roots aren't in the pack"
	var hours := float(w.time - t0) / Clock.HOUR
	print("  felled, grubbed and laid in %.1f h (the job said %.1f h)" % [hours, whole / 3600.0])
	if hours < 3.0 or absf(hours - whole / 3600.0) > 0.6:
		return "took %.1f h for a job of %.1f h" % [hours, whole / 3600.0]
	return _problems(w)


func _last(w: World, kind: String) -> String:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == kind:
			return str(w.events[i].data)
	return ""


func a_one_off_grubs_a_bush_without_an_axe() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "berry_thicket", 0)
	if at.x < 0:
		return "no thicket"
	pc.pos = at
	pc.action = null
	_no_axe(w, pc)
	var err := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if err != "":
		return "refused: " + err
	if pc.action == null or pc.action.get("clear", []) != ["grub_bushes"]:
		return "the bush isn't grubbed first: %s" % [pc.action]
	if not _run_until(w, func(): return pc.action == null, 24 * Clock.HOUR):
		return "never finished"
	if Paths.at(w, at) != "earth_path" or w.map.has_tag(at, "berries"):
		return "%s on %s" % [Paths.at(w, at), w.map.terrain_at(at)]
	return _problems(w)


func no_axe_no_felling() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", 0)
	pc.pos = at
	pc.action = null
	_no_axe(w, pc)
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if why == "" or pc.action != null:
		return "laid in the woods with no axe"
	if not "axe" in why.to_lower():
		return "the refusal doesn't name the axe: '%s'" % why
	return ""


func the_villagers_chore_never_clears() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", 0)
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path", "ai": true})
	if why == "" or pc.action != null:
		return "the chore's command cleared the woods"
	return ""


func open_ground_is_as_it_was() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", 0)
	pc.pos = at
	pc.action = null
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) != "":
		return "refused on grass"
	if pc.action.has("clear") or pc.action.has("clear_s"):
		return "a clearing on open ground: %s" % [pc.action]
	if Paths.job_seconds(defs, pc, pc.action) != Paths.labour_seconds(defs, pc, "earth_path"):
		return "the job's length isn't the laying's"
	return ""


# --- 3: progress kept -------------------------------------------------------------------

func laying_here_again_carries_on() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", 1)
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	var a = pc.action
	if not _run_until(w, func(): return int(pc.action.progress) * 2 >= int(a.clear_s), 24 * Clock.HOUR):
		return "no progress"
	var done := int(pc.action.progress)
	# time stops (nothing runs), then Build → "Lay an earth path here" again
	var err := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if err != "":
		return "refused the second time: " + err
	if pc.action == null or int(pc.action.progress) != done or not pc.action.has("clear"):
		return "started again: %s (had %d)" % [pc.action, done]
	return ""


func a_walk_tile_left_owing_is_carried_on() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e := _edge(w)
	if e.is_empty():
		return "no woods' edge"
	var from: Vector2i = e[0]
	var at: Vector2i = e[1]
	pc.pos = from
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	if Commands.apply(w, defs, {"type": "pave", "path": "earth_path"}) != "":
		return "pave refused"
	var d: Vector2i = at - from
	if Commands.apply(w, defs, {"type": "walk_dir", "dx": d.x, "dy": d.y}) != "":
		return "walk refused"
	if not _run_until(w, func(): return pc.pos == at and pc.action != null and pc.action.has("lay"), 2 * Clock.HOUR):
		return "the step onto the woods didn't wait on clearing (%s %s)" % [pc.pos, pc.action]
	var whole := int(pc.action.lay_whole)
	if not _run_until(w, func(): return int(pc.action.lay_left) * 2 <= whole, 24 * Clock.HOUR):
		return "no labour paid"
	var paid := whole - int(pc.action.lay_left)
	# time stopped here (the season's card); the walk stays owing; "Lay an earth path here" takes it on
	var err := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if err != "":
		return "refused: " + err
	var b = pc.action
	if b == null or b.type != "lay_path" or int(b.progress) != paid or not b.has("clear"):
		return "not carried on: %s (paid %d)" % [b, paid]
	var left := Paths.job_seconds(defs, pc, b) - int(b.progress)
	var t0 := w.time
	if not _run_until(w, func(): return pc.action == null, 24 * Clock.HOUR):
		return "never finished"
	if Paths.at(w, at) != "earth_path" or w.map.has_tag(at, "forest"):
		return "%s on %s" % [Paths.at(w, at), w.map.terrain_at(at)]
	var took := w.time - t0
	print("  owed %.1f h of %.1f; the rest took %.1f h" % [left / 3600.0, whole / 3600.0, took / 3600.0])
	if absi(took - left) > 1800:
		return "the rest took %d s, %d were owed" % [took, left]
	return _problems(w)


func a_load_keeps_the_job() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", 1)
	pc.pos = at
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	_run_until(w, func(): return int(pc.action.progress) >= 3600, 24 * Clock.HOUR)
	var was: Dictionary = pc.action.duplicate(true)
	var d := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	var a = w2.pc_entity().action
	if a == null or int(a.progress) != int(was.progress) or int(a.clear_s) != int(was.clear_s) or a.clear != was.clear:
		return "after a load: %s, was %s" % [a, was]
	return ""


# --- 5: the player's world --------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	Places.grow_areas(w, defs)
	var pc = w.pc_entity()
	var mate = Fellowship.partner_of(w, pc)
	if mate == null or pc.bed == null or mate.bed == null:
		return "(the world: the player and a partner, both with beds: %s)" % [mate]
	print("  day %d %02d:%02d; the player's bed %s (%s), %s's %s (%s)" % [Clock.day(w.time), (w.time % Clock.DAY) / Clock.HOUR, (w.time % Clock.HOUR) / 60,
			pc.bed, w.dwelling_at(pc.bed).type, mate.name, mate.bed, w.dwelling_at(mate.bed).type])
	if is_same(w.dwelling_at(pc.bed), w.dwelling_at(mate.bed)):
		return "(the world: they sleep under one roof already)"
	var n: int = w.events.size()
	var day0 := Clock.day(w.time)
	var t0 := Time.get_ticks_msec()
	# the day's turn as the game runs it: an hour at a time to past the next midnight's beds
	while Clock.day(w.time) == day0 or (w.time % Clock.DAY) < 3 * Clock.HOUR:
		Sim.run(w, defs, Clock.HOUR)
		if is_same(w.dwelling_at(pc.bed), w.dwelling_at(mate.bed)):
			break
	print("  ran to day %d %02d:00 (%.0f s)" % [Clock.day(w.time), (w.time % Clock.DAY) / Clock.HOUR, (Time.get_ticks_msec() - t0) / 1000.0])
	for ev in w.events.slice(n):
		if ev.kind in ["moved_beds", "made_room"]:
			print("  " + EventText.sentence(ev, w, defs))
	if pc.bed == null or not is_same(w.dwelling_at(pc.bed), w.dwelling_at(mate.bed)):
		return "still apart: %s, %s" % [pc.bed, mate.bed]
	var home = w.dwelling_at(pc.bed)
	print("  now both in the %s at %s: the flag stands at its door" % [home.type, home.pos])
	return ""
