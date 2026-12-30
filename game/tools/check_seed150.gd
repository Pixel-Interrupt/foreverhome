extends "res://tools/check_plague050.gd"
## 1.5 (good_seed, blight_strains; sim/systems/seeds.gd, blight.gd): seed gets better with tending, over
## years, and is worth more; blight that keeps landing on one crop learns to jump, starts afresh on
## another, and waits in the ground. tests/test_seed150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_seed150.gd [-- <name> ...]

const Seeds := preload("res://sim/systems/seeds.gd")
const Inv := preload("res://sim/systems/inventory.gd")
const Trade2 := preload("res://sim/systems/trade.gd")
const Soil2 := preload("res://sim/systems/soil.gd")
const CASES := ["seed_gets_better_over_the_years", "neglect_costs_it", "good_seed_gives_and_sells_more", "the_best_is_sown_the_plainest_let_go",
		"blight_learns_one_crop", "it_starts_afresh_on_another", "a_new_strain_seldom_jumps_an_old_one_does", "it_waits_in_the_ground_and_fades",
		"villagers_sow_something_else_there", "it_round_trips"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CASES:
		if only.size() > 0 and not name in only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _farmer(w: World, level := 15.0):
	var e = _people(w)[0]
	e.skills["farming"] = level
	return e


## Reaps `f` (a ripe barley crop from seed of grade `sq`, `neglect` days untended) into a fresh pack.
func _reap(w: World, e, f: Dictionary, sq: int, neglect := 0) -> Array:
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 99.0, "tended": w.time, "neglect": neglect, "failed": ""}
	if sq > 0:
		f.crop["sq"] = sq
	f.erase("soil")
	e.inventory.clear()
	Farming._harvest(w, defs, e, defs.get_def("processes", Farming.process_for(defs, "harvest")), f, e.inventory, 1 << 30)
	return e.inventory


func seed_gets_better_over_the_years() -> String:
	for level: float in [5.0, 30.0, 50.0]:
		var w := _world()
		var e = _farmer(w, level)
		var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
		var kept := [{"item": "barley_seed", "qty": 8, "spoil": 0.0}]
		var good := -1
		var fine := -1
		for y in 60:
			var sq := Seeds.best(kept, "barley_seed", 4)
			if good < 0 and sq >= 1000:
				good = y
			if fine < 0 and sq >= 2000:
				fine = y
			Inv.take(kept, "barley_seed", 4, Inv.BEST)
			for st in _reap(w, e, f, sq):
				if st.item == "barley_seed":
					Inv.add(kept, st.item, st.qty, 0.0, int(st.get("q", 0)))
			Inv.take(kept, "barley_seed", Inv.count(kept, "barley_seed") - 8)
		print("   farming %d: all good seed after %d crops, all fine after %d" % [level, good, fine])
		if good < 3 or good > 25 or (level < 15.0) != (fine < 0) or (fine >= 0 and fine <= good):
			return "at farming %d: good in %d crops, fine in %d" % [level, good, fine]
	return ""


func neglect_costs_it() -> String:
	var w := _world()
	var e = _farmer(w, 50.0)
	var cd: Dictionary = defs.get_def("crops", "barley")
	var a := Seeds.back(defs, e, cd, {"sq": 1000})
	var b := Seeds.back(defs, e, cd, {"sq": 1000, "neglect": 3})
	var c := Seeds.back(defs, e, cd, {"sq": 1000, "neglect": 12})
	return "" if a > 1000 and b < a and c < b and c < 1000 else "tended %d, three days neglected %d, twelve %d" % [a, b, c]


func good_seed_gives_and_sells_more() -> String:
	var w := _world()
	var e = _farmer(w)
	var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	var got := []
	for sq in [0, 1000, 2000]:
		var n := 0
		for i in 20:
			n += Inv.count(_reap(w, e, f, sq), "barley")
		got.append(n)
	print("   twenty harvests from plain, good, and fine seed: %s" % [got])
	if not (got[1] > got[0] * 1.07 and got[2] > got[0] * 1.15):
		return "good seed should give more: %s" % [got]
	var p := Trade2.value(w, defs, e, "barley_seed")
	var q := Trade2.value(w, defs, e, "barley_seed+2")
	return "" if q > p * 1.4 else "fine seed is worth %.2f, plain %.2f" % [q, p]


func the_best_is_sown_the_plainest_let_go() -> String:
	var w := _world()
	var e = _farmer(w)
	var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	f.erase("crop")
	e.pos = Places.beside(w, defs, f, Vector2i(f.pos[0], f.pos[1]))
	e.inventory.clear()
	Inv.add(e.inventory, "barley_seed", 10)
	Inv.add(e.inventory, "barley_seed", 2, 0.0, 1)
	Inv.add(e.inventory, "barley_seed", 1, 0.0, 2)
	var pid := ""
	for id in defs.ids("processes"):
		if String(defs.get_def("processes", id).get("plants", "")) == "barley":
			pid = id
	Work2._complete(w, defs, e, pid, null)
	var need := int(defs.get_def("processes", pid).inputs[0].qty)
	var want := 4000 / need
	if int(f.get("crop", {}).get("sq", -1)) != want or Inv.best_grade(e.inventory, "barley_seed") != 0:
		return "sown %s (wanted %d), left %s" % [f.get("crop"), want, e.inventory]
	return ""


const Work2 := preload("res://sim/systems/work.gd")


## A block of `n` x `n` fields, all of `crop`, `apart` tiles between them, the first with blight.
func _block(w: World, crop: String, n: int, apart: int) -> Array:
	var out := []
	var size: Array = defs.get_def("structures", "field").footprint
	for y in n:
		for x in n:
			var f: Dictionary = _fields(w, [crop], Vector2i(40 + x * (int(size[0]) + apart), 40 + y * (int(size[1]) + apart)))[0]
			out.append(f)
	return out


func _only_spread(on: bool) -> void:
	defs.config.blight["spark_per_day"] = 0.0 if on else spark


var spark := 0.006


func blight_learns_one_crop() -> String:
	var w := _world()
	var fs := _block(w, "barley", 4, 0)
	_only_spread(true)
	fs[0].crop["blight"] = 300
	fs[0]["strain_of"] = "barley"
	fs[0]["strain"] = 0
	var top := 0
	for d in 40:
		Blight.day(w, defs)
		for f in fs:
			top = maxi(top, int(f.get("strain", 0)))
			if int(f.crop.get("blight", 0)) > 400:
				f.crop["blight"] = 400
		w.time += Clock.DAY
	_only_spread(false)
	var sick := fs.filter(func(f): return f.has("strain_of")).size()
	print("   forty days in sixteen fields of barley touching: %d took it, the strain now jumps %d" % [sick, top])
	return "" if sick >= 8 and top >= 2 else "%d fields, %d steps" % [sick, top]


func it_starts_afresh_on_another() -> String:
	var w := _world()
	_only_spread(true)
	var keep: float = defs.config.blight.cross
	defs.config.blight["cross"] = 1.0
	var a: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	var b: Dictionary = _fields(w, ["turnip"], Vector2i(42, 40))[0]
	a["strain_of"] = "barley"
	a["strain"] = 5
	for d in 200:
		a.crop["blight"] = 400
		Blight.day(w, defs)
		if b.has("strain_of"):
			break
	defs.config.blight["cross"] = keep
	_only_spread(false)
	return "" if String(b.get("strain_of", "")) == "turnip" and int(b.strain) == 0 else "turnips: %s, %s" % [b.get("strain_of"), b.get("strain")]


## How many of 200 fields of barley, `apart` tiles from one with a strain of `steps`, took it in 10 days.
func _taken(steps: int, apart: int) -> int:
	var w := _world()
	_only_spread(true)
	var n := 0
	var size: int = int(defs.get_def("structures", "field").footprint[0])
	var a: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	var b: Dictionary = _fields(w, ["barley"], Vector2i(40 + size + apart, 40))[0]
	for i in 200:
		for x in [b]:
			x.erase("strain_of")
			x.erase("strain")
			x.crop.erase("blight")
		for d in 10:
			a.crop["blight"] = 400
			a["strain_of"] = "barley"
			a["strain"] = steps
			Blight.day(w, defs)
			if b.has("strain_of"):
				n += 1
				break
	_only_spread(false)
	return n


func a_new_strain_seldom_jumps_an_old_one_does() -> String:
	var t := {}
	for steps in [0, 2, 6]:
		t[steps] = [_taken(steps, 0), _taken(steps, 1), _taken(steps, 3)]
	print("   of 200 in ten days, touching / a tile apart / three apart: %s" % [t])
	var ok: bool = t[0][1] < t[0][0] / 3 and t[0][2] < 6 and t[2][1] > t[0][1] * 2 and t[6][2] > t[2][2] and t[6][2] > 40
	return "" if ok else "the reach doesn't grow as it should"


func it_waits_in_the_ground_and_fades() -> String:
	var w := _world()
	_only_spread(true)
	var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	f["strain_of"] = "barley"
	f["strain"] = 4
	Farming._grew(defs, f, {"id": "barley"})
	if int(f.get("strain", -1)) != 4:
		return "its own crop shouldn't fade it"
	var woke := -1
	for d in 200:
		Blight.day(w, defs)
		if int(f.crop.get("blight", 0)) > 0:
			woke = d
			break
	_only_spread(false)
	if woke < 0 or int(f.strain) != 4:
		return "it should wake at what it had reached: %s, day %d" % [f.get("strain"), woke]
	Farming._grew(defs, f, {"id": "turnip"})
	if int(f.get("strain", -1)) != 1:
		return "a crop of turnips should cost it three: %s" % f.get("strain")
	f.erase("crop")
	_to_season(w, "summer")
	w.time -= (Clock.day_of_season(w.time, defs.config.calendar) - 1) * Clock.DAY
	Blight.day(w, defs)
	Blight.day(w, defs) if int(f.get("strain", 0)) != 0 else null
	if int(f.get("strain", -1)) != 0:
		return "a season bare should cost it one: %s" % f.get("strain")
	Farming._grew(defs, f, {"id": "turnip"})
	return "" if not f.has("strain_of") and not f.has("strain") else "it should be gone"


func villagers_sow_something_else_there() -> String:
	var w := _world()
	var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	f.erase("crop")
	var a := Soil2.weigh(w, defs, f, "barley", Rect2i(), {})
	f["strain_of"] = "barley"
	f["strain"] = 3
	var b := Soil2.weigh(w, defs, f, "barley", Rect2i(), {})
	var c := Soil2.weigh(w, defs, f, "turnip", Rect2i(), {})
	f.erase("strain_of")
	f.erase("strain")
	var e = _people(w)[0]
	e.ai["news"] = [{"k": "crop_failed", "p": "", "t": w.time, "s": "barley", "nm": "blight", "h": 1, "by": 1}]
	var heard: Dictionary = preload("res://sim/systems/news.gd").blights(w, e)
	var h := Soil2.weigh(w, defs, f, "barley", Rect2i(), {"_heard": heard})
	print("   barley's weight %.0f; with its blight in the ground %.0f; having heard %.0f; turnips %.0f" % [a, b, h, c])
	return "" if b < a * 0.7 and h < a and h > b else "it should put them off"


func it_round_trips() -> String:
	var w := _world()
	var f: Dictionary = _fields(w, ["barley"], Vector2i(40, 40))[0]
	f["strain_of"] = "barley"
	f["strain"] = 3
	f.crop["sq"] = 1250
	var d1: Dictionary = Codec.to_dict(w, defs, "t")
	d1.erase("saved_at_utc")
	var one: String = Codec.to_json(d1)
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "didn't load: %s" % [r.problems]
	r.world._defs = defs
	var g = Farming.field_by_id(r.world, int(f.id))
	if String(g.get("strain_of", "")) != "barley" or int(g.get("strain", 0)) != 3 or int(g.crop.get("sq", 0)) != 1250:
		return "lost: %s" % [g]
	var d2: Dictionary = Codec.to_dict(r.world, defs, "t")
	d2.erase("saved_at_utc")
	var two: String = Codec.to_json(d2)
	for i in one.length():
		if i >= two.length() or one[i] != two[i]:
			return "the save isn't the same written again: ...%s... became ...%s..." % [one.substr(maxi(0, i - 80), 140), two.substr(maxi(0, i - 80), 140)]
	return ""
