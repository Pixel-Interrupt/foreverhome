extends SceneTree
## 0.85: where a skipped century's time goes. Founds seed 11 (as check_skip's and check_margin050's
## centuries do), Skip.begin, runs the day step year by year with Chronicle's profiler on, and prints
## each year's time, people, and the top laps; at the end the century's totals.
##   godot --headless --path game --script res://tools/prof_century085.gd -- [--years 100] [--seed 11] [--top 30]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Args := preload("res://tools/args.gd")
const Prof := preload("res://sim/core/prof.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		quit(1)
		return
	var years := int(args.get("years", "100"))
	var top := int(args.get("top", "30"))
	var w := World.new()
	var Codec = load("res://sim/save/codec.gd")
	if args.has("load"):   # a world saved by --save-at (a mid-century bench)
		var r: Dictionary = Codec.from_dict(JSON.parse_string(FileAccess.get_file_as_string(String(args.load))), defs)
		w = r.world
		if not w.skipping:
			Skip.begin(w, defs)
	else:
		w.found(defs, int(args.get("seed", "11")), "2026-01-01T00:00:00Z")
		Skip.begin(w, defs)
	Chronicle.profiling = true
	Prof.on = args.has("prof")
	Chronicle.PROF.clear()
	var total := {}
	var t_all := Time.get_ticks_msec()
	var yd := Clock.year_days(defs.config.calendar)
	for y in years:
		var t0 := Time.get_ticks_msec()
		Chronicle.PROF.clear()
		Chronicle.run_days(w, defs, int(args.get("days", str(yd))))
		var ms := Time.get_ticks_msec() - t0
		var alive := 0
		for e in w.living_people():
			if e.kind == "person" and e.alive:
				alive += 1
		var ks: Array = Chronicle.PROF.keys()
		ks.sort_custom(func(a, b): return float(Chronicle.PROF[a]) > float(Chronicle.PROF[b]))
		var words := PackedStringArray()
		for k in ks.slice(0, 8):
			words.append("%s %.0f" % [k, float(Chronicle.PROF[k]) / 1000.0])
		for k in ks:
			total[k] = float(total.get(k, 0.0)) + float(Chronicle.PROF[k])
		var st := _stats(w, defs)
		print("YEAR %3d %6d ms alive %3d groups %d places %d coin %d far_coin %d settled %d hunger %d structures %d | %s" % [y + 1, ms, alive, _groups(w), w.map.places.size(), st.coin, st.far_coin, st.settled, st.hunger, w.structures.size(), ", ".join(words)])
		if args.has("save-at") and y + 1 == int(args.get("save-at", "0")):
			var f := FileAccess.open(String(args.get("save", "user://century.json")), FileAccess.WRITE)
			f.store_string(Codec.to_json(Codec.to_dict(w, defs, "bench")))
			f.close()
			print("SAVED year %d" % (y + 1))
	var ks: Array = total.keys()
	ks.sort_custom(func(a, b): return float(total[a]) > float(total[b]))
	print("TOTAL %d s" % ((Time.get_ticks_msec() - t_all) / 1000))
	print("DEATHS %s" % [_causes])
	var snap: Dictionary = Codec.to_dict(w, defs, "digest")
	snap.erase("saved_at")
	snap.erase("saved_at_utc")
	var text := JSON.stringify(snap, " ", true)
	print("DIGEST %s" % text.md5_text())
	if args.has("dump"):
		var f := FileAccess.open(String(args.dump), FileAccess.WRITE)
		f.store_string(text)
		f.close()
	for k in ks.slice(0, top):
		print("  %-36s %9.1f s" % [k, float(total[k]) / 1000000.0])
	if Prof.on:
		Prof.report(70)
	quit(0)


var _settled := 0
var _hunger := 0
var _seen := 0
var _causes := {}

func _stats(w, defs) -> Dictionary:
	var coin := String(load("res://sim/systems/far.gd")._coin(defs))
	var n := 0
	for s in w.structures:
		if s.has("storage"):
			for st in s.storage:
				if String(st.item) == coin:
					n += int(st.qty)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.alive and e.get("inventory") != null:
			for st in e.inventory:
				if String(st.item) == coin:
					n += int(st.qty)
	var fc := 0
	for fp in w.far.get("places", []):
		fc += int(fp.get("coin", 0))
	_settled = 0
	for ev in w.homestead_history:
		if String(ev.get("kind", "")) == "band_settled":
			_settled += 1
	_hunger = 0
	var causes := {}
	for ob in w.obituaries:
		causes[String(ob.get("cause", ""))] = int(causes.get(String(ob.get("cause", "")), 0)) + 1
	for k in causes:
		if "hunger" in k or "starv" in k or k == "food":
			_hunger += int(causes[k])
	_causes = causes
	return {"coin": n, "far_coin": fc, "settled": _settled, "hunger": _hunger}


func _groups(w) -> int:
	var n := 0
	for id in w.entity_ids():
		if w.entities[id].kind == "group" and w.entities[id].alive:
			n += 1
	return n
