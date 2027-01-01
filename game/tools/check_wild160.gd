extends "res://tools/check_land160.gd"
## 1.6 (land_shows_kind, the second half; systems/gone_wild.gd): herbs and dye plants seed themselves where they're
## gathered and take the room of food; cut reeds leave fewer fish; mushrooms like a little magic; bushes come up along
## the fields; a drill yard is trodden bare; fighters clear the woods; and it all goes on the same after a reload.
##   godot --headless --path game --script res://tools/check_wild160.gd [-- --only NAME]

const Wild := preload("res://sim/systems/gone_wild.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Training := preload("res://sim/systems/training.gd")
const Skip := preload("res://sim/systems/skip.gd")


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_dye_runs_wild", "picked_over_it_thins", "bare_reeds_fewer_fish", "mushrooms_like_a_little_magic",
			"bushes_along_the_fields", "the_yard_is_trodden", "fighters_clear_the_woods", "the_same_after_a_reload_too", "a_made_world_shows_it"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The square with the most ground for `pid`.
func _square(w: World, pid: String) -> int:
	var best := -1
	var most := 0
	for y in range(8, w.map.height, 16):
		for x in range(8, w.map.width, 16):
			var c := Land.cell_of(w, defs, Vector2i(x, y))
			var n := Land.tiles(w, defs, String(Land.spec(defs, pid)[0]), c)
			if n > most:
				most = n
				best = c
	return best


## `share` of what the square bears gathered every day for `days`.
func _gather(w: World, pid: String, cell: int, share: float, days: int) -> void:
	for i in days:
		Land.draw(w, defs, pid, cell, share * Land.bears(w, defs, pid, cell))
		w.time += Clock.DAY


func a_dye_runs_wild() -> String:
	var w := _world()
	var c := _square(w, "gather_woad")
	var roots := Land.mult_cell(w, defs, "dig_roots", c)
	_gather(w, "gather_woad", c, 0.4, 60)
	var v := Wild.wild(w, "gather_woad", c)
	var now := Land.mult_cell(w, defs, "dig_roots", c)
	print("   woad gathered at 0.4 of what it bears for a year: run wild %.2f, a round of woad gives x%.2f for it, roots %.2f from %.2f" % [v, Wild.mult(w, defs, "gather_woad", c), now, roots])
	if v < 0.3 or Wild.mult(w, defs, "gather_woad", c) <= 1.1:
		return "it didn't run wild"
	if Wild.mult(w, defs, "dig_roots", c) >= 0.95:
		return "the roots lost no room"
	if Wild.mult(w, defs, "forage_mushrooms", c) != 1.0 or Wild.wild(w, "gather_weld", c) != 0.0:
		return "it reached what it shouldn't"
	w.time += 240 * Clock.DAY
	var later := Wild.wild(w, "gather_woad", c)
	return "" if later < v * 0.3 and later > 0.0 else "left alone four years, %.2f is %.2f" % [v, later]


func picked_over_it_thins() -> String:
	var w := _world()
	var c := _square(w, "gather_woundwort")
	_gather(w, "gather_woundwort", c, 0.4, 60)
	var v := Wild.wild(w, "gather_woundwort", c)
	_gather(w, "gather_woundwort", c, 4.0, 40)
	var after := Wild.wild(w, "gather_woundwort", c)
	print("   woundwort: %.2f gathered with care, %.2f after forty days of taking four times what it bears" % [v, after])
	return "" if v > 0.3 and after < v * 0.6 else "picked over, it still spread"


func bare_reeds_fewer_fish() -> String:
	var w := _world()
	var c := _square(w, "cut_thatch")
	var fish := Land.mult_cell(w, defs, "catch_fish", c)
	_gather(w, "cut_thatch", c, 0.4, 60)
	var some := Wild.bared(w, defs, c)
	_gather(w, "cut_thatch", c, 2.5, 60)
	var bare := Wild.bared(w, defs, c)
	var now := Land.mult_cell(w, defs, "catch_fish", c)
	print("   reeds cut with care: bare %.2f; cut hard: bare %.2f, fish %.2f from %.2f" % [some, bare, now, fish])
	if fish <= 0.0:
		return "no fish by the reeds to begin with"
	return "" if some < 0.05 and bare > 0.6 and Wild.mult(w, defs, "catch_fish", c) < 0.8 else "the fish didn't mind"


func mushrooms_like_a_little_magic() -> String:
	var w := _world()
	var at: Vector2i = Places.area(w, V).get_center()
	var pe = w.entities[int(w.place_ids[V])]
	var got := []
	var from: float = Strain.cfg(defs).felt_from
	var full: float = Strain.cfg(defs).full_at
	for s in [0.0, from * 0.5, from, (from + full) / 2.0, full]:
		pe.ai.erase("strain")
		Strain._add(w, V, s)
		got.append(snappedf(Wild.mult(w, defs, "forage_mushrooms", Land.cell_of(w, defs, at)), 0.01))
	print("   mushrooms at no strain, half felt, just felt, half way, and full: %s" % [got])
	return "" if got[0] == 1.0 and got[1] > 1.1 and got[2] > got[1] and got[3] < got[2] and got[4] < 0.7 else "%s" % [got]


func bushes_along_the_fields() -> String:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	var fields := []
	for s in w.structures:
		if Farming.is_field(defs, s):
			s["crop"] = {"id": "barley", "planted": w.time, "grown": 0.0} if not (s.get("crop") is Dictionary and not s.crop.is_empty()) else s.crop
			var fp: Array = defs.get_def("structures", String(s.type)).footprint
			fields.append(Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])))
	if fields.is_empty():
		return "no fields on the map"
	var found := []
	var year := Clock.year_days(defs.config.calendar)
	for d in 2 * year:
		var new: Array = Wild.hedges(w, defs, d, 40 - found.size())
		for p in new:
			w.add_structure(defs, "young_bush", p, 0.0, false)
			w.index_structures(defs)
		found.append_array(new)
	print("   %d fields, %d bushes along them in two years" % [fields.size(), found.size()])
	if found.size() < 5:
		return "hardly a bush"
	var nets := {}
	for pl in w.map.places:
		for q in Paths.network(w, defs, String(pl.id)):
			nets[q] = true
	for p: Vector2i in found:
		if not fields.any(func(r): return (r as Rect2i).grow(1).has_point(p) and not (r as Rect2i).has_point(p)):
			return "a bush at %s is by no field" % p
		if nets.has(p):
			return "a bush stands on a way at %s" % p
		for q: Vector2i in found:
			if q != p and maxi(absi(q.x - p.x), absi(q.y - p.y)) <= 1:
				return "two bushes side by side at %s" % p
	return ""


func the_yard_is_trodden() -> String:
	var w := _world()
	var area: Rect2i = Places.area(w, V)
	var e = Places.members(w, V).filter(func(m): return m.kind == "person" and m.id != w.pc)[0]
	var at := _free(w, area)
	if at.x < 0:
		return "no room for a yard"
	var s: Dictionary = w.add_structure(defs, "training_yard", at, 0.0, false)
	w.index_structures(defs)
	var pid := ""
	for d in defs.ids("processes"):
		if defs.get_def("processes", d).has("drill") and Training.station_at_home(w, defs, e, d) != null:
			pid = d
	if pid == "":
		return "no drill for %s" % [s.type]
	var by := at - Vector2i.ONE
	var was: int = w.footfall.get(by.y * w.map.width + by.x, 0)
	for i in 10:
		Wild.yard(w, defs, e, pid)
	w.pc_entity().action = {"type": "sleep"}   # (1.6.2: the ground shows its wear by morning)
	Paths.settle(w, defs)
	var i0: int = by.y * w.map.width + by.x
	print("   ten hours at the yard: footfall %d to %d, %s" % [was, w.footfall.get(i0, 0), w.paths.get(i0, "grass still")])
	return "" if w.paths.has(i0) else "the ground isn't trodden"


## Room for a yard and the ground about it, all grass.
func _free(w: World, area: Rect2i) -> Vector2i:
	for y in range(area.position.y + 1, area.end.y - 4):
		for x in range(area.position.x + 1, area.end.x - 4):
			var ok := true
			for q in 25:
				var p := Vector2i(x - 1 + q % 5, y - 1 + q / 5)
				ok = ok and w.structure_at(p) == null and not w.built_over(p) and w.map.walkable(p) and not w.map.has_tag(p, "water")
			if ok:
				_field(w, Rect2i(x - 1, y - 1, 5, 5))
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func fighters_clear_the_woods() -> String:
	var w := _world()
	var pe = w.entities[int(w.place_ids[V])]
	var got := []
	for b in [{"farming": 1000}, {"warlike": 1000}]:
		pe.ai[Bent.KEY] = b
		Bent._memo = {}
		Bent._rev += 1
		got.append(Bent.clears(w, defs, V))
	print("   how keen to clear the woods: farmers %.2f, fighters %.2f" % got)
	return "" if got[1] > 0.3 and got[0] < got[1] else "fighters leave the woods up to the walls"


func the_same_after_a_reload_too() -> String:
	var w := _world()
	var c := _square(w, "gather_woad")
	_gather(w, "gather_woad", c, 0.5, 30)
	Strain._add(w, V, 0.5 * float(Strain.cfg(defs).felt_from))
	w.skipping = true
	_turns(w)
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "%s" % [r.error]
	var w2 = r.world
	w2._defs = defs
	w2.skipping = true
	for t in 5:
		_turns(w)
		_turns(w2)
	var a: Dictionary = w.entities[w.homestead].ai.get(Wild.KEY, {})
	var b: Dictionary = w2.entities[w2.homestead].ai.get(Wild.KEY, {})
	if a.is_empty() or JSON.stringify(a, "", true) != JSON.stringify(b, "", true):
		return "what has run wild differs: %s and %s" % [a, b]
	return "" if w.structures.size() == w2.structures.size() else "the bushes differ"


## Nobody handed anything: a made world lives a year.
func a_made_world_shows_it() -> String:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	Skip.skip_years(w, defs, 1)
	var hedge := 0
	for s in w.structures:
		if s.has("wild"):
			var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
			for f in w.structures:
				if Farming.is_field(defs, f):
					var fp: Array = defs.get_def("structures", String(f.type)).footprint
					if Rect2i(int(f.pos[0]), int(f.pos[1]), int(fp[0]), int(fp[1])).grow(1).has_point(p):
						hedge += 1
						break
	var most := {}
	for pid in w.entities[w.homestead].ai.get(Wild.KEY, {}):
		for k in w.entities[w.homestead].ai[Wild.KEY][pid]:
			most[pid] = snappedf(maxf(most.get(pid, 0.0), Wild.wild(w, pid, int(k))), 0.01)
	print("   after a year: %d bushes by fields; run wild, at most: %s" % [hedge, most])
	return "" if hedge > 0 and not most.is_empty() and most.values().max() >= 0.1 else "nothing anybody would see"   # (0.1: the map draws it from there)
