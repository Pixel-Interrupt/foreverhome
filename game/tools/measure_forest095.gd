extends SceneTree
## 0.95 (systems/wilding.gd): how the woods creep on a world over the years, the pass alone (no
## people): tile changes a year by kind, the wild plantings, and the pass's cost a day.
##   godot --headless --path game --script res://tools/measure_forest095.gd -- --playtest <world.json> [--years 10]

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Clock := preload("res://sim/core/clock.gd")
const Wilding := preload("res://sim/systems/wilding.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var path := String(args.get("playtest", ""))
	var dir := "user://measure_forest095"
	DirAccess.make_dir_recursive_absolute(dir.path_join("maps"))
	DirAccess.copy_absolute(path, ProjectSettings.globalize_path(dir).path_join("world.json"))
	var src := path.get_base_dir()
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), ProjectSettings.globalize_path(dir).path_join("atlas.json"))
	var r := Store.new(dir).load_world(defs)
	if r.world == null:
		print("load: ", r.get("fatal", ""))
		quit(1)
		return
	var w = r.world
	var years := int(args.get("years", 10))
	var yd := Clock.year_days(defs.config.calendar)
	var home = w.entities[w.homestead]
	var n0: int = home.ai.get("worked", []).size()
	var usec := 0
	var sap := 0
	var t1 := Time.get_ticks_usec()
	for k in 20:
		Wilding.grounds(w)
	print("grounds %.2f ms" % ((Time.get_ticks_usec() - t1) / 20000.0))
	t1 = Time.get_ticks_usec()
	for k in 20:
		Wilding._fields(w, defs, Wilding.grounds(w)[0], [])
	print("fields+grounds %.2f ms" % ((Time.get_ticks_usec() - t1) / 20000.0))
	var worst := 0
	for y in years:
		var counts := {}
		var before: int = home.ai.get("worked", []).size()
		for d in yd:
			w.time += Clock.DAY
			var t0 := Time.get_ticks_usec()
			Saplings.day(w, defs)
			var t := Time.get_ticks_usec()
			sap += t - t0
			Wilding.day(w, defs)
			var dt := Time.get_ticks_usec() - t
			usec += dt
			worst = maxi(worst, dt)
		var list: Array = home.ai.get("worked", [])
		for i in range(before, list.size()):
			var k := String(list[i]).get_slice(",", 2)
			counts[k] = int(counts.get(k, 0)) + 1
		print("year %d: %s; wild plantings %d" % [y + 1, str(counts), Wilding.wild_count(w)])
	print("worked +%d entries; the pass %.2f ms a day mean, %.1f worst; saplings %.2f ms a day" % [home.ai.get("worked", []).size() - n0, usec / 1000.0 / float(years * yd), worst / 1000.0, sap / 1000.0 / float(years * yd)])
	quit(0)
