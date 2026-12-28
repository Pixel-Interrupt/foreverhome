extends SceneTree
## 1.3.2 (cold_shelter, cold_campfire; systems/cold.gd): what someone chilled through does away from home:
## in to a lit hearth (let in unless the household thinks ill of them), home if they'd make it, by a fire,
## or a campfire of their own. The player asks in by the same rule. tests/test_cold132.py runs it.
##   godot --headless --path game --script res://tools/check_cold132.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Cold := preload("res://sim/systems/cold.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

const HUT := Vector2i(206, 113)     # Bree's, in Brackenford
const WILDS := Vector2i(120, 200)   # looked round for woods far from any fire

var defs: Defs

const SCENARIOS := ["let_in_out_of_the_cold", "not_if_they_think_ill_of_them", "the_player_is_let_in_alike",
	"a_fire_of_their_own", "a_fire_of_their_own_out_of_sight", "home_if_they_would_make_it", "warm_enough_is_left_alone"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A winter's midnight; the player warm and well at `at`.
func _world(at: Vector2i) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.far = {}
	w.time = (3 * int(defs.config.calendar.season_days) + 4) * Clock.DAY + 22 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	w.pc_entity().pos = at
	return w


## Someone of nowhere, chilled through, at `at` (a villager with their home and bed taken away).
func _stray(w: World, at: Vector2i, warmth := 30.0):
	var e = null
	for o in w.living_people():
		if o.name == "Orrin":
			e = o
	for b in w.bonds.duplicate():
		if e.id in [int(b.a), int(b.b)]:
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	e.bed = null
	e.pos = at
	e.action = null
	e.persistent = true
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.needs["warmth"] = warmth
	Tiers.update(w, defs)
	return e


func _run(w: World, e, hours: int) -> float:
	var low := 100.0
	for i in hours * 4:
		Sim.run(w, defs, Clock.HOUR / 4)
		for id in defs.ids("needs"):
			w.pc_entity().needs[id] = 100.0
			if id != "warmth":
				e.needs[id] = maxf(90.0, float(e.needs[id]))
		low = minf(low, float(e.needs.warmth))
	return low


func _hut(w: World) -> Dictionary:
	for s in w.structures:
		if Doors.is_dwelling(defs, s) and Vector2i(int(s.pos[0]), int(s.pos[1])) == HUT:
			s["fuel"] = 60.0
			return s
	return {}


func _regard(w: World, e, r: float) -> void:
	for m in w.living_people():
		if m.id != e.id:
			w.opinions[Vector2i(m.id, e.id)] = r


## Lit hearths and fires but the hut's go out, so where they go is plain.
func _dark(w: World, but := {}) -> void:
	for s in w.structures:
		if s.has("fuel") and s != but:
			s["fuel"] = 0.0
	w.index_structures(defs)


func let_in_out_of_the_cold() -> String:
	var w := _world(HUT + Vector2i(-6, 3))
	var s := _hut(w)
	var e = _stray(w, HUT + Vector2i(-3, 1))
	_dark(w, s)
	_regard(w, e, -3.0)   # (nobody to them, no more: the trader at the designer's village was let freeze at -1)
	if not Doors.is_shut(w, defs, s, e):
		return "the hut wasn't shut to them to begin with"
	_run(w, e, 3)
	if not Doors.rect(defs, s).has_point(e.pos):
		return "chilled through by a lit hut, they are at %s, doing %s (%s)" % [e.pos, e.ai.get("goal"), e.action]
	if float(e.needs.warmth) < 60.0:
		return "inside, still at %.0f warmth" % float(e.needs.warmth)
	var told := w.events.filter(func(ev): return ev.kind == "let_in" and bool(ev.data.get("cold", false))).size()
	if told != 1:
		return "let in %d times" % told
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func not_if_they_think_ill_of_them() -> String:
	var w := _world(HUT + Vector2i(-6, 3))
	var s := _hut(w)
	var e = _stray(w, HUT + Vector2i(-3, 1))
	_dark(w, s)
	_regard(w, e, -30.0)
	_run(w, e, 2)
	if Doors.rect(defs, s).has_point(e.pos):
		return "let in by people who can't stand them"
	if w.warmth_at(e.pos) <= 0.0:
		return "nor did they keep by a fire: at %s, doing %s" % [e.pos, e.ai.get("goal")]
	return ""


func the_player_is_let_in_alike() -> String:
	var w := _world(HUT + Vector2i(-2, 1))
	_hut(w)
	var pc = w.pc_entity()
	var m = Doors.members(w, "brackenford")[0]
	for b in w.bonds.duplicate():
		if pc.id in [int(b.a), int(b.b)] and m.id in [int(b.a), int(b.b)]:
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	w.opinions[Vector2i(m.id, pc.id)] = 2.0
	if Doors.stay_refusal(w, defs, pc, m) == "":
		return "warm, a stranger was welcome to stay"
	pc.needs["warmth"] = 30.0
	var why := Doors.stay_refusal(w, defs, pc, m)
	if why != "":
		return "chilled through, turned away: " + why
	Doors.ask_stay(w, defs, pc, m)
	if not pc.ai.has("let_in"):
		return "asked and not let in"
	w.opinions[Vector2i(m.id, pc.id)] = -30.0
	pc.ai.erase("let_in")
	return "" if Doors.stay_refusal(w, defs, pc, m) != "" else "let in by someone who can't stand them"


## A woodland spot with no fire or home within reach.
func _woods(w: World) -> Vector2i:
	for r in range(0, 60):
		for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
			var p: Vector2i = WILDS + d
			if w.map.in_bounds(p) and w.map.walkable(p) and w.map.terrain_at(p) in ["grass", "meadow"] and w.map.place_at(p).is_empty() \
					and range(1, 6).any(func(k): return w.map.has_tag(p + Vector2i(k, 0), "forest")):
				return p
	return Vector2i(-1, -1)


func _own_fire(e, w: World) -> String:
	var fires := w.structures.filter(func(s): return String(s.type) == "campfire" and float(s.get("fuel", 0.0)) > 0.0 and (Vector2(s.pos[0], s.pos[1]) - Vector2(e.pos)).length() < 3.0)
	if fires.size() != 1:
		return "%d campfires lit by them; at %s, doing %s (%s), warmth %.0f, %s" % [fires.size(), e.pos, e.ai.get("goal"), e.action, float(e.needs.warmth), e.inventory]
	if not e.alive:
		return "froze by it"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func a_fire_of_their_own() -> String:
	var w := _world(WILDS)
	var at := _woods(w)
	if at.x < 0:
		return "no woods to try"
	w.pc_entity().pos = at + Vector2i(-3, 0)
	var e = _stray(w, at)
	_dark(w)
	if e.tier != 1:
		return "not in sight"
	_run(w, e, 6)
	return _own_fire(e, w)


func a_fire_of_their_own_out_of_sight() -> String:
	var w := _world(HUT)
	var at := _woods(w)
	var e = null   # (someone with a home, too far off to reach it: the homeless are never out of sight)
	for o in w.living_people():
		if o.name == "Orrin":
			e = o
	e.pos = at
	e.action = null
	e.needs["warmth"] = 3.0
	Tiers.update(w, defs)
	_dark(w)
	if e.tier == 1:
		return "in sight: at %s, the player at %s" % [e.pos, w.pc_entity().pos]
	for i in 6:   # (an hour or two for the wood, two for the fire: cold hands work slower)
		if _own_fire(e, w) == "":
			break
		if not Cold.hour(w, defs, e):
			return "hour %d not spent on the cold: warmth %.0f, at %s, trees %s, home in time %s, away %s, hearth %s, fire in reach %s" % [i, float(e.needs.warmth), e.pos, Cold._trees(w, defs, e), Cold.home_in_time(w, defs, e), load("res://sim/systems/ai.gd").away(w, e, Places.home_area(w, e)), Cold.hearth(w, defs, e), w.warmth_at(Places.warm_spot(w, defs, e, Rect2i(), false, true))]
	var out := _own_fire(e, w)
	return out if out == "" else "%s; the site %s, the plans %s" % [out, Cold._site(w, defs, e), w.plans]


func home_if_they_would_make_it() -> String:
	var w := _world(HUT)
	var e = null
	for o in w.living_people():
		if o.name == "Orrin":
			e = o
	var home: Rect2i = Places.home_area(w, e)
	e.needs["warmth"] = 38.0
	e.pos = home.position - Vector2i(80, 0)
	if not Cold.home_in_time(w, defs, e):
		return "80 tiles off at 38 warmth they'd give up on home"
	e.needs["warmth"] = 3.0
	return "they'd set out for home and freeze on the way" if Cold.home_in_time(w, defs, e) else ""


func warm_enough_is_left_alone() -> String:
	var w := _world(HUT + Vector2i(-6, 3))
	var e = _stray(w, HUT + Vector2i(-3, 1), 70.0)
	return "seen to at 70 warmth" if Cold.act(w, defs, e) or Cold.hour(w, defs, e) else ""
