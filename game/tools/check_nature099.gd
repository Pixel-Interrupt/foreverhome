extends SceneTree
## 0.99 (nature_jitter; the designer: lamps lit together shouldn't all go out at once; "same with planting,
## tending, growing, etc. bit of randomness to reflect chaos and nature", only if it costs nothing
## noticeable). tests/test_nature099.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Nature := preload("res://sim/core/nature.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Farming := preload("res://sim/systems/farming.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["lamps_lit_together_go_out_apart", "plantings_grow_at_their_own_pace", "tending_comes_round_a_little_unevenly",
			"the_spread_is_the_same_every_time", "it_costs_next_to_nothing"]:
		if only.size() > 0 and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	return w


func _free_tiles(w: World, n: int) -> Array:
	var pc = w.pc_entity()
	var out := []
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			if out.size() < n and w.map.walkable(p) and w.structure_at(p) == null:
				out.append(p)
	return out


func lamps_lit_together_go_out_apart() -> String:
	var w := _world()
	var spots := _free_tiles(w, 3)
	w.time += 23 * Clock.HOUR - w.time % Clock.DAY   # (1.5: by night: a glow-lantern is out by day)
	var per: float = float(defs.get_def("structures", "glow_lantern").burns.fuel_per_hour)
	var hours := []
	for p in spots:
		var s: Dictionary = w.add_structure(defs, "glow_lantern", p, 10.0)
		hours.append(10.0 / Fire.burn_for(w, defs, s, 1.0))
	var lo: float = hours.min()
	var hi: float = hours.max()
	var plain := 10.0 / per
	if hi - lo < 0.3:
		return "three lamps lit with the same fuel go out within %.2f hours of each other (%s)" % [hi - lo, str(hours)]
	if lo < plain / (1.0 + Nature.BURN) - 0.01 or hi > plain / (1.0 - Nature.BURN) + 0.01:
		return "a lamp burns far off its kind's pace: %s against %.1f" % [str(hours), plain]
	return ""


func plantings_grow_at_their_own_pace() -> String:
	var w := _world()
	var days := []
	var base: float = float(defs.get_def("structures", "young_tree").grows.days)
	for p in _free_tiles(w, 4):
		var s: Dictionary = w.add_structure(defs, "young_tree", p)
		s["planted"] = w.time
		days.append(Saplings.grown_days(defs, s))
	if float(days.max()) - float(days.min()) < 2.0:
		return "four saplings planted together grow within %.1f days of each other: %s" % [float(days.max()) - float(days.min()), str(days)]
	for d in days:
		if absf(float(d) - base) > base * Nature.GROW + 0.01:
			return "a sapling's growing time is far off its kind's %d days: %s" % [int(base), str(days)]
	return ""


func tending_comes_round_a_little_unevenly() -> String:
	var w := _world()
	var gaps := {}
	for i in 8:
		var crop := {"id": "barley", "sown": 1000, "tended": 5000 + i * 86400 * 5, "progress": 1.0}
		gaps[(Farming.due_at(w, defs, crop) - int(crop.tended)) / 3600] = true
	return "" if gaps.size() >= 3 else "eight tendings in a row came due after the same hours: %s" % str(gaps.keys())


func the_spread_is_the_same_every_time() -> String:
	for k in [1, 77, 123456]:
		if Nature.mult(k, 1, 0.12) != Nature.mult(k, 1, 0.12):
			return "the same thing's spread changed between two asks"
	return ""


func it_costs_next_to_nothing() -> String:
	var t := Time.get_ticks_usec()
	var sum := 0.0
	for i in 100000:
		sum += Nature.mult(i, 1, 0.12)
	var us: float = float(Time.get_ticks_usec() - t) / 100000.0
	print("  %.2f microseconds a call" % us)
	return "" if us < 5.0 else "%.2f microseconds a call" % us
