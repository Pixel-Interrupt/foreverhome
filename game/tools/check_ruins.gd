extends SceneTree
## Ruins (0.34, systems/ruins.gd). tests/test_ruins.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Undead := preload("res://sim/systems/undead.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Sim := preload("res://sim/sim.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["the_map_has_ruins", "a_search_finds_something_and_wears_out", "finds_come_by_weight", "a_guardian_goes_for_whoever_shoots_it", "on_the_defensive_shot_at_they_go_for_the_nearest", "an_old_world_gains_them_once", "searches_are_saved"]:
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


## 1.5 (guardian_fights): shot at with a sling from across the clearing, a ruin's guardian comes on and strikes, and
## doesn't back off when it is hurt.
func a_guardian_goes_for_whoever_shoots_it() -> String:
	var w := _world(11)
	var r = _ruins(w)[0]
	_at_ruin(w, r)
	var pc := w.pc_entity()
	var g = load("res://sim/systems/ruins.gd")._guardian(w, defs, r)
	for d in range(7, 3, -1):
		for way in [Vector2i(d, 0), Vector2i(-d, 0), Vector2i(0, d), Vector2i(0, -d)]:
			if Combat.dist(pc.pos, g.pos) < 4 and w.map.walkable(g.pos + way) and w.structure_at(g.pos + way) == null and not Pathing.find(w.map, g.pos, g.pos + way).is_empty():
				pc.pos = g.pos + way
	Tiers.update(w, defs)
	var began: int = Combat.dist(pc.pos, g.pos)
	if began < 4:
		return "a place to shoot from (%d tiles)" % began
	Inventory.add(pc.inventory, "sling", 1)
	w.ledger_change("sling", 1)
	pc.stance = {"intent": "defensive", "method": "ranged"}
	pc.action = null
	g.hp = 1
	Combat.engage(w, defs, pc, g)
	var struck := 0
	for i in 60:
		pc.hp = pc.hp_max
		pc.wounds = 0
		g.hp = maxi(1, g.hp)
		g.wounds = 0
		if g.combat.is_empty() and pc.combat.is_empty():
			break
		Sim.run(w, defs, 10)
		struck = w.events.filter(func(e): return e.kind == "attacked" and int(e.who[0]) == g.id).size()
		if struck >= 2:
			break
	print("  from %d tiles off, it closed to %d and struck %d times" % [began, Combat.dist(pc.pos, g.pos), struck])
	if struck < 2:
		return "it stood there: %d blows, %d tiles off" % [struck, Combat.dist(pc.pos, g.pos)]
	if w.events.any(func(e): return e.kind == "gave_ground" and int(e.who[0]) == g.id):
		return "it gave ground"
	return ""


## 1.5 (defensive_shot_at): a villager with a club, on the Defensive stance, stoned from across the clearing goes for
## the thrower, or for whoever stands in front of the thrower; by a fire they hold where they are.
func on_the_defensive_shot_at_they_go_for_the_nearest() -> String:
	for how in ["in the open", "by a fire", "with one before the thrower"]:
		var by_a_fire: bool = how == "by a fire"
		var w := _world(11)
		var r = _ruins(w)[0]
		_at_ruin(w, r)
		var pc := w.pc_entity()
		var v = w.living_people().filter(func(e): return e.id != pc.id and e.kind == "person" and not e.hostile)[0]
		v.pos = pc.pos
		v.action = null
		v.ai.erase("plan")
		var far := Vector2i(-1, -1)
		for d in [5, 4]:   # (inside a sling's reach)
			for way in [Vector2i(d, 0), Vector2i(-d, 0), Vector2i(0, d), Vector2i(0, -d)]:
				var p: Vector2i = v.pos + way
				if far.x < 0 and w.map.walkable(p) and w.structure_at(p) == null and not Pathing.find(w.map, v.pos, p).is_empty():
					far = p
		if far.x < 0:
			return "a place to shoot from"
		pc.pos = far
		if by_a_fire:
			w.add_structure(defs, "campfire", v.pos + Vector2i(1, 0), 24.0)
			if not Combat.tile_is_refuge(w, defs, v.pos):
				return "beside a fire is a refuge"
		Tiers.update(w, defs)
		Inventory.add(pc.inventory, "sling", 1)
		w.ledger_change("sling", 1)
		pc.stance = {"intent": "defensive", "method": "ranged"}
		v.stance = {"intent": "defensive", "method": "melee"}
		pc.action = null
		pc.hostile = true   # (a raider's shot, not a neighbour's: no village comes into it)
		var began: int = Combat.dist(pc.pos, v.pos)
		var front = null
		if how == "with one before the thrower":   # (beside the line between, two tiles nearer; they only stand there)
			front = w.living_people().filter(func(e): return e.id != pc.id and e != v and e.kind == "person" and not e.hostile)[0]
			var to := Vector2i(signi(v.pos.x - pc.pos.x), signi(v.pos.y - pc.pos.y))
			front.pos = pc.pos + to * 2
			front.action = null
			front.hostile = true
			front.tier = 1
			front.stance = {"intent": "defensive", "method": "melee"}
			Combat.engage(w, defs, front, v)
		Combat.engage(w, defs, pc, v)
		var struck := 0
		for i in 30:
			for e in [pc, v]:
				e.hp = e.hp_max
				e.wounds = 0
				e.injuries = []
				e.combat["next"] = 0
				Combat.tick(w, defs, e)
			w.time += int(defs.config.combat.round_seconds)
			var blows: Array = w.events.filter(func(ev): return ev.kind == "attacked" and int(ev.who[0]) == v.id)
			struck = blows.size()
			if front != null and struck > 0 and int(blows[0].data.target) != front.id:
				return "the first they come to is the one in front"
			if struck >= 2:
				break
		print("  %s, stoned from %d tiles off: %d tiles off, %d blows" % [how, began, Combat.dist(pc.pos, v.pos), struck])
		if by_a_fire and struck > 0:
			return "by a fire they hold where they are"
		if not by_a_fire and struck < 2:
			return "they stood there, %d tiles off" % Combat.dist(pc.pos, v.pos)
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
