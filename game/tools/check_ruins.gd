extends SceneTree
## Ruins (0.34, systems/ruins.gd). tests/test_ruins.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Undead := preload("res://sim/systems/undead.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["the_map_has_ruins", "a_search_finds_something_and_wears_out", "finds_come_by_weight", "an_old_world_gains_them_once", "searches_are_saved"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _ruins(w: World) -> Array:
	return w.structures.filter(func(s): return defs.get_def("structures", s.type).has("finds"))


func _at_ruin(w: World, r) -> void:
	var pc := w.pc_entity()
	for off in [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, -1), Vector2i(0, 2), Vector2i(-1, -1)]:
		var p: Vector2i = Vector2i(r.pos[0], r.pos[1]) + off
		if w.map.walkable(p) and w.structure_at(p) == null:
			pc.pos = p
			return


func the_map_has_ruins() -> String:
	var w := _world()
	var rs := _ruins(w)
	if rs.size() < 4:
		return "a new world has its ruins: %d" % rs.size()
	for r in rs:
		for x in 2:
			for y in 2:
				if not w.map.walkable(Vector2i(r.pos[0] + x, r.pos[1] + y)):
					return "a ruin stands on open ground: %s" % [r.pos]
	return ""


func a_search_finds_something_and_wears_out() -> String:
	var w := _world()
	var r = _ruins(w)[0]
	_at_ruin(w, r)
	var pc := w.pc_entity()
	if String(Work.check(w, defs, pc, "search_ruin").why) != "":
		return "beside a ruin, a search can start: %s" % Work.check(w, defs, pc, "search_ruin").why
	for i in 3:
		Work._complete(w, defs, pc, "search_ruin", null)
	if int(r.get("searched", 0)) != 3:
		return "three searches counted: %s" % r.get("searched", 0)
	if not "Picked over" in String(Work.check(w, defs, pc, "search_ruin").why):
		return "after three, it's picked over: %s" % Work.check(w, defs, pc, "search_ruin").why
	if w.events.filter(func(e): return e.kind == "searched_ruin").size() != 3:
		return "each search is recorded"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func finds_come_by_weight() -> String:
	var tally := {}
	for k in 120:
		var w := _world(200 + k)
		var r = _ruins(w)[k % _ruins(w).size()]
		_at_ruin(w, r)
		var pc := w.pc_entity()
		pc.skills["magic"] = 1.0
		Work._complete(w, defs, pc, "search_ruin", null)
		var ev = w.events.filter(func(e): return e.kind == "searched_ruin")[-1]
		var what: String = String(ev.data.what)
		tally[what] = int(tally.get(what, 0)) + 1
		if what == "guardian":
			var g = w.entities.get(int(ev.data.guardian))
			if g == null or not Undead.is_undead(g) or not g.hostile:
				return "a guardian is one of the risen, hostile"
			var p: PackedStringArray = Invariants.check(w, defs)
			if not p.is_empty():
				return "with a guardian about: %s" % [p]
		if what == "gear":
			var item: String = String(ev.data.item)
			var q := 0
			for st in pc.inventory:
				if st.item == item:
					q = maxi(q, int(st.get("q", 0)))
			if load("res://sim/systems/quality.gd").gradable(defs, item) and q != 2:
				return "gear from a ruin is finely made: %s q%d" % [item, q]
	print("  120 searches: %s" % [tally])
	for k in ["nothing", "coin", "gear", "scroll", "guardian"]:   # (0.69.1: a spell is found as a scroll, never learned on the spot)
		if int(tally.get(k, 0)) == 0:
			return "in 120 searches each kind of find should turn up: %s" % [tally]
	return ""


func an_old_world_gains_them_once() -> String:
	var w := _world()
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.structures = d.structures.filter(func(s): return not defs.get_def("structures", String(s.type)).has("finds"))
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs).world
	var n: int = _ruins(again).size()
	if n != _ruins(w).size():
		return "an older world gains the map's ruins on load: %d" % n
	var twice = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(again, defs, "t"), "", true, true)), defs).world
	return "" if _ruins(twice).size() == n else "and only once"


func searches_are_saved() -> String:
	var w := _world()
	var r = _ruins(w)[1]
	_at_ruin(w, r)
	Work._complete(w, defs, w.pc_entity(), "search_ruin", null)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	for s in again.structures:
		if int(s.id) == int(r.id):
			return "" if int(s.get("searched", 0)) == 1 else "the count is saved: %s" % s.get("searched", 0)
	return "the ruin is saved"
