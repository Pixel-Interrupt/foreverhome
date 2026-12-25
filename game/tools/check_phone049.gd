extends SceneTree
## 0.49 (the phone's slow frames): the autosave's snapshot taken a slice at a time while time
## stands still (sim/save/snapshot.gd, Store.save_async with `sliced`) writes the very file a
## save writes; a world changed under one is never written torn (the guard takes it afresh,
## whole); and the caches the speed work keeps (Places.roster, Livestock.owned, the arms memos)
## answer as the scans they replaced. tests/test_phone049.py runs it.
##   godot --headless --path game --script res://tools/check_phone049.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["a_sliced_autosave_writes_what_a_save_writes", "a_world_changed_under_a_snapshot_is_taken_whole",
			"finished_before_a_change_it_is_the_world_before", "the_roster_is_the_scan", "kept_animals_are_the_scan",
			"the_hand_memo_follows_the_pack", "the_drink_spot_is_the_scan"]:
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _worlds() -> Array:
	return ["playtest", "fresh"] if Walk.has_export() else ["fresh"]


func _walked(which: String, ticks := 720):
	var w = Walk.world(defs, which)
	Walk.walk(w, defs, Walk.route(w, "loop"), ticks)
	return w


func _dir(name: String) -> String:
	var d := OS.get_user_data_dir().path_join("check_phone049").path_join(name)
	DirAccess.make_dir_recursive_absolute(d)
	for f in [Store.MAIN, Store.PREV, Store.TMP]:
		if FileAccess.file_exists(d.path_join(f)):
			DirAccess.remove_absolute(d.path_join(f))
	return d


func _unstamped(dir: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(Store.MAIN)))
	if not d is Dictionary:
		return ""
	d.erase("saved_at_utc")
	return JSON.stringify(d)


## Polls a sliced snapshot to its end, a unit a poll; how many polls it took.
func _slices(st) -> int:
	var n := 0
	while st.snapshotting():
		st.poll(0)
		n += 1
	return n


func a_sliced_autosave_writes_what_a_save_writes() -> String:
	for which in _worlds():
		var w = _walked(which)
		var a = Store.new(_dir("a"))
		var b = Store.new(_dir("b"))
		w.save_seq = 0
		a.save_async(w, defs, "x", true)
		var n := _slices(a)
		a.flush()
		w.save_seq = 0
		b.save(w, defs, "x")
		var ta := _unstamped(a.dir)
		var tb := _unstamped(b.dir)
		if ta == "" or ta != tb:
			return "%s: the sliced autosave's file (%d) is not the save's (%d)" % [which, ta.length(), tb.length()]
		if n < 10 or a.snapshots_taken_whole != 0:
			return "%s: %d slices, %d taken whole" % [which, n, a.snapshots_taken_whole]
		# ...and it goes on from there as the world it saved: a step on each is the same world
		var again = Store.read_world_file(a.dir.path_join(Store.MAIN), defs).world
		Sim.step(w, defs)
		Sim.step(again, defs)
		if Walk.digest(w, defs) != Walk.digest(again, defs):
			return "%s: the reloaded autosave went on differently" % which
	return ""


func a_world_changed_under_a_snapshot_is_taken_whole() -> String:
	var w = _walked("fresh")
	var a = Store.new(_dir("c"))
	var b = Store.new(_dir("d"))
	w.save_seq = 0
	a.save_async(w, defs, "x", true)
	for k in 30:
		a.poll(0)
	Commands.apply(w, defs, {"type": "advance", "seconds": 600})   # something forgot to finish it first
	_slices(a)
	a.flush()
	if a.snapshots_taken_whole != 1:
		return "the guard didn't see the world change (%d taken whole)" % a.snapshots_taken_whole
	w.save_seq = 0
	b.save(w, defs, "x")
	var ta := _unstamped(a.dir)
	if ta == "" or ta != _unstamped(b.dir):
		return "taken whole, it is not the world as it then was"
	return ""


func finished_before_a_change_it_is_the_world_before() -> String:
	var w = _walked("fresh")
	var b = Store.new(_dir("f"))
	w.save_seq = 0
	b.save(w, defs, "x")
	var before := _unstamped(b.dir)
	var a = Store.new(_dir("e"))
	w.save_seq = 0
	a.save_async(w, defs, "x", true)
	for k in 30:
		a.poll(0)
	a.finish_snapshot()   # what the screen does before any command (main.gd _hold_world)
	Commands.apply(w, defs, {"type": "advance", "seconds": 600})
	a.flush()
	if a.snapshots_taken_whole != 0 or _unstamped(a.dir) != before:
		return "the snapshot is not the world as it was when asked for"
	return ""


func the_roster_is_the_scan() -> String:
	for which in _worlds():
		var w = _walked(which, 360)
		var homes := {}
		for o in w.living_people():
			homes[Places.home_id(w, o)] = true
		for h in homes:
			var scan := []
			for o in w.living_people():
				if o.kind == "person" and o.alive and Places.home_id(w, o) == h:
					scan.append(o.id)
			var got: Array = Places.members(w, h).map(func(o): return o.id)
			if got != scan:
				return "%s: members of \"%s\" %s, the scan %s" % [which, h, got, scan]
		# a bed changed is seen at once
		var e = Places.members(w, "homestead")[0] if not Places.members(w, "homestead").is_empty() else null
		if e != null:
			var was = e.bed
			e.bed = Vector2i(-50, -50)
			var seen: bool = Places.roster(w).taken.has(Vector2i(-50, -50))
			e.bed = was
			if not seen or Places.roster(w).taken.has(Vector2i(-50, -50)):
				return "%s: a bed changed was not seen" % which
	return ""


func kept_animals_are_the_scan() -> String:
	for which in _worlds():
		var w = _walked(which, 360)
		for place in w.place_ids:
			var scan := []
			for id in w.entity_ids():
				var a = w.entities[id]
				if a.kind == "animal" and a.alive and int(a.owner) == int(w.place_ids[place]):
					scan.append(a.id)
			var got: Array = Livestock.owned(w, place).map(func(a): return a.id)
			if got != scan:
				return "%s: %s keeps %s, the scan %s" % [which, place, got, scan]
		# a keeper changed is seen at once
		var any = null
		for id in w.entity_ids():
			if w.entities[id].kind == "animal" and w.entities[id].alive:
				any = w.entities[id]
				break
		if any != null:
			var was: int = any.owner
			Livestock.owned(w, "homestead")
			any.owner = int(w.place_ids.homestead)
			var has: bool = Livestock.owned(w, "homestead").has(any)
			any.owner = was
			if not has:
				return "%s: a keeper changed was not seen" % which
	return ""


func the_hand_memo_follows_the_pack() -> String:
	var w = _walked("fresh", 60)
	var e = w.pc_entity()
	var before := Arms._hand(defs, e, "melee")
	if Arms.hand(defs, e, "melee") != before:
		return "the kept hand is not the hand"
	e.inventory.append({"item": "spear", "qty": 1, "spoil": 0.0})
	var now := Arms._hand(defs, e, "melee")
	if Arms.hand(defs, e, "melee") != now or String(now.get("item", "")) != "spear":
		return "a spear picked up was not seen (%s)" % Arms.hand(defs, e, "melee")
	e.stance = {"intent": "aggressive", "method": "melee"}
	if Arms.hand(defs, e, "melee") != Arms._hand(defs, e, "melee") or Arms.spare(defs, e) != Arms._spare(defs, e):
		return "a stance changed was not seen"
	e.inventory.append({"item": "club", "qty": 1, "spoil": 0.0})
	if Arms.spare(defs, e) != Arms._spare(defs, e):
		return "a club picked up was not seen as spare"
	return ""


func the_drink_spot_is_the_scan() -> String:
	var w = Walk.world(defs, "fresh")
	AI.nearest_drink_spot(w, defs, Vector2i.ZERO)
	var spots: Array = AI.all_drink_spots(w, defs)   # 0.55: the list as 0.29 made it (the squares are made as searched)
	var n := 0
	for y in range(0, w.map.height, 5):
		for x in range(0, w.map.width, 5):
			var from := Vector2i(x, y)
			var best := Vector2i(-1, -1)
			var best_d := 1e9
			for p in spots:   # the 0.48 scan
				var d: float = absi(p.x - from.x) + absi(p.y - from.y)
				if d < best_d:
					best = p
					best_d = d
			var got := AI.nearest_drink_spot(w, defs, from)
			if got != best:
				return "from %s: %s, the scan %s" % [from, got, best]
			n += 1
	print("  %d points, %d spots" % [n, spots.size()])
	return ""
