extends SceneTree
## 1.1 reach_border (the designer, 2026-12-12, confirmed for 1.1): "Gathering reach follows the
## influence border, at least 20 tiles": a villager working from home gathers within their village's
## reach, the village's ground out by 20 tiles, else its influence border where that is bigger (a
## quarter takes its owner's), in every tier; the player is free, bands keep their camp's rule
## (sim/systems/land.gd `reach_rect`). The scenarios work the reach out themselves, so on a build
## without it they fail by what the villagers do. tests/test_reach110.py runs it.
##   godot --headless --path game --script res://tools/check_reach110.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

const LEAST := 20
const STEP := 5
const HOME := "brackenford"
const POLES := "cut_poles"         # a forest gathering with no long walk of its own (AI.FAR_FOR)
const FIREWOOD := "chop_firewood"  # the one that had (70 tiles, anywhere; 1.3: again, past a reach with no wood left)

var defs: Defs


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["villagers_gather_out_to_a_wide_border", "never_past_the_reach", "at_least_twenty_tiles",
			"a_quarter_works_its_owners_border", "the_player_is_free", "away_from_home_they_look_about_them",
			"the_day_step_counts_the_reach", "the_day_steps_ground_lies_in_the_reach", "materials_for_a_plan_within_the_reach"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR
	return w


## Sets a place's influence reach (Culture's `cw.r`).
func _set_reach(w: World, pid: String, r: int) -> void:
	var pe = w.entities[int(w.place_ids[pid])]
	if not pe.ai.has("cw"):
		pe.ai["cw"] = {}
	pe.ai.cw["r"] = r


## The reach as the designer put it, worked out here: the ground out by 20, else the border.
func _expect(w: World, pid: String, r: int) -> Rect2i:
	var a := Places.area(w, pid)
	var g := maxi(LEAST, (r + STEP - 1) / STEP * STEP)
	return a.grow(g).intersection(Rect2i(0, 0, int(w.map.width), int(w.map.height)))


func _villager(w: World, home := HOME):
	for o in Places.members(w, home):
		if o.id != w.pc and o.alive and o.kind == "person":
			return o
	return null


## Every forest tile within `inner` tiles (Chebyshev) of `from` marked picked clean for `pid`.
func _strip(w: World, from: Vector2i, pid: String, inner: int) -> void:
	if not w.depleted.has(pid):
		w.depleted[pid] = {}
	for y in range(from.y - inner - 1, from.y + inner + 2):
		for x in range(from.x - inner - 1, from.x + inner + 2):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.has_tag(p, "forest"):
				w.depleted[pid][p] = w.time + 400 * Clock.DAY


## Every forest tile inside `r` marked picked clean for `pid`.
func _strip_rect(w: World, r: Rect2i, pid: String) -> void:
	if not w.depleted.has(pid):
		w.depleted[pid] = {}
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.has_tag(p, "forest"):
				w.depleted[pid][p] = w.time + 400 * Clock.DAY


func _forest_in(w: World, r: Rect2i, outside: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and not outside.has_point(p) and w.map.has_tag(p, "forest"):
				n += 1
	return n


## Whether a script has a function by that name (1.1's are looked up at run time: see the header).
func _has(script: Script, fname: String) -> bool:
	for m in script.get_script_method_list():
		if String(m.name) == fname:
			return true
	return false


func _cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


# --- scenarios ------------------------------------------------------------------------------------

func villagers_gather_out_to_a_wide_border() -> String:
	var w := _world()
	var v = _villager(w)
	_set_reach(w, HOME, 45)
	var reach := _expect(w, HOME, 45)
	v.pos = Places.area(w, HOME).get_center()
	_strip(w, v.pos, POLES, AI.NEAR + 1)   # nothing within the old reach
	if _forest_in(w, reach, Rect2i(v.pos - Vector2i(AI.NEAR + 2, AI.NEAR + 2), Vector2i(2 * AI.NEAR + 5, 2 * AI.NEAR + 5))) == 0:
		return "no woods in the wide border past the old reach to test with"
	var p := AI._nearest_tag_spot(w, defs, v.pos, "forest", POLES, v)
	if p.x < 0:
		return "no poles found inside a border of 45 with the near woods cut"
	if not reach.has_point(p):
		return "found past the border: %s (reach %s)" % [p, reach]
	if _cheb(p, v.pos) <= AI.NEAR:
		return "found within the old reach though it was cut: %s" % p
	return ""


func never_past_the_reach() -> String:
	var w := _world()
	var v = _villager(w)
	_set_reach(w, HOME, 0)
	var reach := _expect(w, HOME, 0)
	v.pos = Places.area(w, HOME).get_center()
	# (1.3, fire_whole_village: with no wood left in the reach, the hearths' firewood alone goes past
	# it, the 0.31 long walk: check_hearth130 `wood_from_past_a_stripped_reach`; poles never do)
	_strip_rect(w, reach, POLES)
	var p := AI._nearest_tag_spot(w, defs, v.pos, "forest", POLES, v)
	if p.x >= 0:
		return "poles fetched from %s, %d tiles off, past a reach of %s" % [p, _cheb(p, v.pos), reach]
	# and what is found, with the woods standing, lies inside it
	var w2 := _world()
	var v2 = _villager(w2)
	_set_reach(w2, HOME, 0)
	v2.pos = Places.area(w2, HOME).get_center()
	for pid in [FIREWOOD, POLES, "forage_berries", "dig_roots"]:
		var tag := String(defs.get_def("processes", pid).requires.terrain_tag)
		var q := AI._nearest_tag_spot(w2, defs, v2.pos, tag, pid, v2)
		if q.x >= 0 and not reach.has_point(q):
			return "%s found past the reach: %s" % [pid, q]
	return ""


func at_least_twenty_tiles() -> String:
	var w := _world()
	var Land = load("res://sim/systems/land.gd")
	if not _has(Land, "reach_rect"):
		return "no gathering reach in this build"
	for r in [0, 8, 20, 33, 45]:
		_set_reach(w, HOME, r)
		var got: Rect2i = Land.reach_rect(w, HOME)
		if got != _expect(w, HOME, r):
			return "reach %d: %s, want %s" % [r, got, _expect(w, HOME, r)]
	if Land.reach_rect(w, "nowhere").size != Vector2i.ZERO:
		return "a reach for no place"
	return ""


func a_quarter_works_its_owners_border() -> String:
	var w := _world()
	var Land = load("res://sim/systems/land.gd")
	if not _has(Land, "reach_rect"):
		return "no gathering reach in this build"
	var other := ""
	for p in w.map.places:
		if String(p.id) != HOME and w.place_ids.has(String(p.id)) and not Places.members(w, String(p.id)).is_empty():
			other = String(p.id)
			break
	if other == "":
		return "no second village"
	_set_reach(w, other, 0)
	_set_reach(w, HOME, 40)
	var pe = w.entities[int(w.place_ids[other])]
	pe.ai.cw["of"] = HOME
	var got: Rect2i = Land.reach_rect(w, other)
	var own := Places.area(w, other).grow(LEAST)
	var owner := Places.area(w, HOME).grow(40)
	var want := own.merge(owner).intersection(Rect2i(0, 0, int(w.map.width), int(w.map.height)))
	if got != want:
		return "a quarter's reach %s, want its own ground and its owner's border %s" % [got, want]
	return ""


func the_player_is_free() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_set_reach(w, HOME, 0)
	var reach := _expect(w, HOME, 0)
	pc.pos = Places.area(w, HOME).get_center()
	_strip_rect(w, reach, FIREWOOD)
	var p := AI._nearest_tag_spot(w, defs, pc.pos, "forest", FIREWOOD, pc)
	if p.x < 0 or reach.has_point(p):
		return "the player's search kept to a village's reach: %s" % p
	var Land = load("res://sim/systems/land.gd")
	if not _has(Land, "reach_of"):
		return "no gathering reach in this build"
	if Land.reach_of(w, pc, pc.pos).size != Vector2i.ZERO:
		return "the player has a reach"
	# a band's people (a group's home) keep their camp's rule
	if Land.reach_rect(w, Places.GROUP_HOME + "1").size != Vector2i.ZERO:
		return "a band's camp has a village's reach"
	return ""


func away_from_home_they_look_about_them() -> String:
	var w := _world()
	var v = _villager(w)
	_set_reach(w, HOME, 0)
	var reach := _expect(w, HOME, 0)
	# out past the reach (on business): they look about where they stand, as before
	var at := Vector2i(-1, -1)
	for d in range(reach.size.x / 2 + 10, reach.size.x / 2 + 60):
		var q := reach.get_center() + Vector2i(d, 0)
		if w.map.in_bounds(q) and w.map.walkable(q) and not reach.has_point(q):
			at = q
			break
	if at.x < 0:
		return "no ground out past the reach"
	v.pos = at
	var p := AI._nearest_tag_spot(w, defs, v.pos, "forest", FIREWOOD, v)
	var p0 := AI._nearest_tag_spot(w, defs, v.pos, "forest", FIREWOOD, null)
	if p != p0:
		return "away from home, a villager's search was bound: %s against %s" % [p, p0]
	return ""


func the_day_step_counts_the_reach() -> String:
	var w := _world()
	var place = null
	for p in w.map.places:
		if String(p.id) == HOME:
			place = p
	_set_reach(w, HOME, 0)
	var small: Dictionary = Chronicle._supply_base(w, defs, place).duplicate()
	var poles0 := int(small.get(POLES, 0))
	var want: int = load("res://sim/systems/chronicle.gd").tag_tiles_in(w, _expect(w, HOME, 0), "forest") if _has(load("res://sim/systems/chronicle.gd"), "tag_tiles_in") else -1
	var per := 0
	for o in defs.get_def("processes", POLES).outputs:
		per += int(o.qty)
	var regrow: float = defs.get_def("processes", POLES).depletes_source.regrows_after_days
	if want < 0 or poles0 != int(ceil(want * per / regrow)):
		return "the day step's poles a day %d, want the reach's %d forest tiles' worth" % [poles0, want]
	_set_reach(w, HOME, 45)
	var wide: Dictionary = Chronicle._supply_base(w, defs, place)
	if int(wide.get(POLES, 0)) <= poles0:
		return "a wider border gives no more: %d against %d" % [int(wide.get(POLES, 0)), poles0]
	return ""


func the_day_steps_ground_lies_in_the_reach() -> String:
	var w := _world()
	var Land = load("res://sim/systems/land.gd")
	var place = null
	for p in w.map.places:
		if String(p.id) == HOME:
			place = p
	_set_reach(w, HOME, 0)
	var reach := _expect(w, HOME, 0)
	var c: int = Land.cell_size(defs)
	var g: Array = Land._ground(w, defs, place, POLES, 400.0)   # far more than the land about bears: every square of it
	if g.is_empty():
		return "no ground at all"
	for it in g:
		var cell: int = it[0]
		var centre := Vector2i((cell % Land.STRIDE) * c + c / 2, (cell / Land.STRIDE) * c + c / 2)
		if not reach.has_point(centre):
			return "the day step works a square at %s, outside the reach %s" % [centre, reach]
	_set_reach(w, HOME, 45)
	var g2: Array = Land._ground(w, defs, place, POLES, 400.0)
	if g2.size() <= g.size():
		return "a wider border takes in no more ground: %d squares against %d" % [g2.size(), g.size()]
	return ""


func materials_for_a_plan_within_the_reach() -> String:
	var w := _world()
	var Supply = load("res://sim/systems/supply.gd")
	var area := Places.area(w, HOME)
	_set_reach(w, HOME, 0)
	var reach := _expect(w, HOME, 0)
	_strip_rect(w, reach, POLES)
	w.entities[int(w.place_ids[HOME])].ai.erase("supply")
	if Supply.sources(w, defs, area, "poles").has(POLES):
		return "poles to be had past the reach"
	_set_reach(w, HOME, 45)
	w.entities[int(w.place_ids[HOME])].ai.erase("supply")
	if _forest_in(w, _expect(w, HOME, 45), reach) == 0:
		return "no woods in the wide border to test with"
	if not Supply.sources(w, defs, area, "poles").has(POLES):
		return "poles inside a wide border not to be had"
	var probs := Invariants.check(w, defs)
	return "" if probs.is_empty() else "%s" % [probs]
