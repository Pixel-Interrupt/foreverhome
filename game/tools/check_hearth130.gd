extends SceneTree
## 1.3: hearths, firewood, and beds (the designer's two reports from Ardbakk, a stone-house village
## that had cleared every tree in its reach and burned its wood into charcoal).
## - fire_whole_village ("The entire village is seeing to the fire of one home, seems weird"):
##   with the hearths low and no wood at home, one or two of a household go for wood (AI.WOOD_RUNNERS)
##   and nobody stands at a hearth with nothing to put on it; with wood at home, no more see to the
##   hearths than there are low ones, up to AI.TENDERS_MOST, one hearth each; the hearths are lit
##   again within a day. With no wood left in the village's reach, the hearths' wood is fetched from
##   past it (AI._nearest_tag_spot: the 0.31 long walk; the reach's rule kept for everything else).
##   A craft that burns wood (charcoal) runs only on wood past what the hearths want (HomeCrafts).
## - beds_crowded ("Everyone's jammed into one house and Ottrek is sleeping on the ground, despite us
##   having heaps of beds free in other houses"): someone whose own hearth is out sleeps in their own
##   bed while its roof and their clothes keep them comfortable; colder than that, in a free bed of a
##   lit house at home, one to a bed; never on the ground by another fire (Places.warm_spot).
## Small built scenarios on a fresh world, not the designer's world. tests/test_hearth130.py runs it.
##   godot --headless --path game --script res://tools/check_hearth130.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Fire := preload("res://sim/systems/fire.gd")
const AI := preload("res://sim/systems/ai.gd")
const Land := preload("res://sim/systems/land.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-01T00:00:00Z"
const HOME := "homestead"
const NEW_FOLK := ["Arn", "Brisa", "Cael", "Dagny"]   # four more for a household of six villagers

const BARE_MOST := 2 * 60   # seconds: longer at a bare hearth than a think's wait is standing at it

var defs: Defs
var _run_a := {}   # the bare-hearth days (with the woods, and with the reach stripped), each run once


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["two_go_for_wood_and_the_hearths_are_lit_in_a_day", "nobody_stands_at_a_bare_hearth",
			"one_hearth_each_and_a_cold_house_lit", "own_beds_not_a_neighbours_fire",
			"a_smelting_village_keeps_wood_for_its_hearths", "wood_from_past_a_stripped_reach"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	w.time = 10 * Clock.HOUR   # (a spring morning: no wolves about, the woods are safe)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers)
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _is_fuel(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("fuel", 0.0)) > 0.0


func _clear(w: World, stacks: Array, pred: Callable) -> void:
	for st in stacks.duplicate():
		if pred.call(String(st.item)):
			var got := Inventory.take(stacks, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _build(w: World, home: Rect2i, type: String) -> Dictionary:
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			for id in w.entity_ids():
				var o = w.entities[id]
				if o.pos != null and Rect2i(x - 1, y - 1, int(fp[0]) + 2, int(fp[1]) + 2).has_point(o.pos):
					ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _tiles(s: Dictionary) -> Array:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var out := []
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			out.append(Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy))
	return out


## The homestead as a household of six villagers (and the player) in two stone houses: the player
## and three in house A, three in house B, the old hut empty. Every store's and pack's wood out;
## both hearths at `hours` of fuel. {w, home, a, b, folk (the six), in_a, in_b} or {why}.
func _village(hours: float) -> Dictionary:
	var w := _world()
	var home := Places.area(w, HOME)
	for nm in NEW_FOLK:
		var e = Newcomer.make(w, defs, nm)
		e.name = nm
		e.pos = w.pc_entity().pos
		w.add(e)
		w._ids_cache = []
		w.bonds.append({"id": w.new_id(), "type": "home", "a": e.id, "b": int(w.place_ids[HOME]), "since": w.time, "state": {}})
		w.touch_bonds()
		w._home_cache = {}
	var a := _build(w, home, "stone_house")
	var b := _build(w, home, "stone_house")
	if a.is_empty() or b.is_empty():
		return {"why": "no room at the homestead for two stone houses"}
	var folk := []
	for e in Places.members(w, HOME):
		if e.id != w.pc and e.alive and e.kind == "person":
			folk.append(e)
	if folk.size() != 6:
		return {"why": "a household of six villagers (%d)" % folk.size()}
	var ta := _tiles(a)
	var tb := _tiles(b)
	w.pc_entity().bed = ta[0]
	var in_a := []
	var in_b := []
	for i in folk.size():
		var e = folk[i]
		if i < 3:
			e.bed = ta[i + 1]
			in_a.append(e)
		else:
			e.bed = tb[i - 3]
			in_b.append(e)
		e.pos = e.bed
		e.action = null
		e.ai.erase("goal")
		_clear(w, e.inventory, func(it): return _is_fuel(it))
		for n in ["food", "water", "rest", "warmth"]:
			e.needs[n] = 90.0
	for s in Places.stores(w, defs, home):
		_clear(w, s.storage, func(it): return _is_fuel(it))
	_clear(w, w.pc_entity().inventory, func(it): return _is_fuel(it))
	for s in [a, b]:
		s.fuel = float(defs.get_def("structures", s.type).burns.fuel_per_hour) * hours
	w.index_structures(defs)
	var used := Places.fires_in_use(w, defs, home)
	if used.size() != 2 or not used.has(a) or not used.has(b):
		return {"why": "the two houses' hearths are the fires in use (%s)" % [used.map(func(s): return s.type)]}
	return {"w": w, "home": home, "a": a, "b": b, "folk": folk, "in_a": in_a, "in_b": in_b}


## Each of `folk` thinks in turn (as a minute's thinks go: each sees the goals taken before it).
func _think(w: World, folk: Array) -> Dictionary:
	var goals := {}
	for e in folk:
		var g := AI.choose(w, defs, e)
		e.ai["goal"] = String(g.get("name", ""))
		goals[String(e.ai.goal)] = int(goals.get(String(e.ai.goal), 0)) + 1
	return goals


func _wood_at_home(w: World, home: Rect2i) -> int:
	return Priorities.fuel_in(defs, Places.stock(w, defs, home))


## Runs the village up to `hours` a tick at a time; stops once both hearths have been fed. Counts
## the ticks someone stood at tend_fire with nothing to burn (no wood carried or at home, and no
## action: standing at it), and the most who went for wood at once. {fed_at, bare, runners_most}.
func _live(v: Dictionary, hours: float) -> Dictionary:
	var w: World = v.w
	var fed := {}
	var e0: int = w.events.size()
	var bare := 0
	var stretch := {}   # person -> ticks in a row standing at a bare hearth
	var longest := 0
	var fed_by := {}   # who fed a fire, when (the minutes after their own feeding are not standing at it)
	var runners_most := 0
	var end: int = w.time + int(hours * 3600.0)
	while w.time < end:
		Sim.skip_idle(w, w.time + Sim.TICK)
		Sim.step_some(w, defs, Sim.step_begin(w, defs))
		var home_wood := _wood_at_home(w, v.home)
		var runners := 0
		for e in v.folk:
			var g := String(e.ai.get("goal", ""))
			if g == "stock_firewood":
				runners += 1
			if g == "tend_fire" and e.action == null and home_wood == 0 and Priorities.fuel_in(defs, e.inventory) == 0 \
					and w.time - int(fed_by.get(e.id, -(1 << 40))) > AI.IDLE_THINK:
				bare += 1
				stretch[e.id] = int(stretch.get(e.id, 0)) + 1
				longest = maxi(longest, int(stretch[e.id]))
			else:
				stretch[e.id] = 0
		runners_most = maxi(runners_most, runners)
		if w.events.size() < e0:
			e0 = 0
		for i in range(e0, w.events.size()):
			var ev: Dictionary = w.events[i]
			if String(ev.kind) == "fed_fire":
				fed[int(ev.data.get("fire", -1))] = w.time
				fed_by[int(ev.who[0])] = w.time
		e0 = w.events.size()
		if fed.has(int(v.a.id)) and fed.has(int(v.b.id)):
			break
	return {"fed": fed, "bare": bare, "longest": longest, "runners_most": runners_most, "hours": float(w.time - (end - int(hours * 3600.0))) / 3600.0}


# --- scenarios --------------------------------------------------------------------------------

## Six villagers, both hearths an hour from out, no wood at home: one or two go for wood, the rest
## get on; nobody takes up the hearth with nothing to put on it; both hearths lit again in a day.
func two_go_for_wood_and_the_hearths_are_lit_in_a_day() -> String:
	var v := _village(1.0)
	if v.has("why"):
		return v.why
	var w: World = v.w
	var goals := _think(w, v.folk)
	if int(goals.get("tend_fire", 0)) > 0:
		return "with no wood at home, %d of six take up the hearth: %s" % [int(goals.tend_fire), goals]
	var runners := int(goals.get("stock_firewood", 0))
	if runners < 1 or runners > AI.WOOD_RUNNERS:
		return "one or two go for wood, not %d: %s" % [runners, goals]
	var r := _bare_day()
	if r.has("why"):
		return r.why
	if int(r.runners_most) > AI.WOOD_RUNNERS + 1:
		return "at most %d of six went for wood at once on the hearths' account (the household's want may send one more): %d" % [AI.WOOD_RUNNERS, int(r.runners_most)]
	if not r.fed.has(int(r.a)) or not r.fed.has(int(r.b)):
		return "both hearths lit again within a day (fed: %s, after %.1f h)" % [r.fed.keys(), float(r.hours)]
	print("  went for wood: %s; both hearths fed within %.1f h; at most %d after wood at once" % [goals, float(r.hours), int(r.runners_most)])
	return r.get("problems", "")


## The bare-hearth day (both hearths an hour from out, no wood at home), up to 24 h; `stripped`: every
## tree in the homestead's reach picked clean first, as Ardbakk had cleared its own.
func _bare_day(stripped := false) -> Dictionary:
	var key := "stripped" if stripped else "woods"
	if _run_a.has(key):
		return _run_a[key]
	var v := _village(1.0)
	if v.has("why"):
		return {"why": v.why}
	if stripped:
		_strip_reach(v.w, ["chop_firewood"])
	var r := _live(v, 24.0)
	r["a"] = int(v.a.id)
	r["b"] = int(v.b.id)
	r["problems"] = _problems(v.w)
	_run_a[key] = r
	return r


## Every forest tile in the homestead's reach (and a tile round it) picked clean for `pids`, for 400
## days. The reach.
func _strip_reach(w: World, pids: Array) -> Rect2i:
	var reach := Land.reach_rect(w, HOME)
	for pid in pids:
		if not w.depleted.has(pid):
			w.depleted[pid] = {}
		for y in range(reach.position.y - 1, reach.end.y + 1):
			for x in range(reach.position.x - 1, reach.end.x + 1):
				var p := Vector2i(x, y)
				if w.map.in_bounds(p) and w.map.has_tag(p, "forest"):
					w.depleted[pid][p] = w.time + 400 * Clock.DAY
	return reach


## Ardbakk's day: no wood at home and none left in the reach. Nobody stands at a hearth with nothing
## to burn (goal tend_fire, no wood carried or at home, idle), and the hearths are lit within the day.
func nobody_stands_at_a_bare_hearth() -> String:
	var r := _bare_day(true)
	if r.has("why"):
		return r.why
	if not r.fed.has(int(r.a)) or not r.fed.has(int(r.b)):
		return "with no wood left in the reach, the hearths still lit within a day (fed: %s; stood at a bare hearth %.1f person-hours)" % [r.fed.keys(), float(r.bare) * Sim.TICK / 3600.0]
	# (a tick or two between arriving and the next minute's think is not standing at it)
	if int(r.longest) * Sim.TICK > BARE_MOST:
		return "someone stood at a hearth with nothing to burn for %d game minutes on end (%.1f person-hours in all)" % [int(r.longest) * Sim.TICK / 60, float(r.bare) * Sim.TICK / 3600.0]
	print("  no wood in the reach: both hearths fed within %.1f h; standing at a bare hearth: longest %d s, %d s in all" % [float(r.hours), int(r.longest) * Sim.TICK, int(r.bare) * Sim.TICK])
	return String(r.get("problems", ""))


## Wood at home, both hearths low: no more than TENDERS_MOST see to them, one hearth each, and the
## cold house's hearth is lit as well as the other within the day.
func one_hearth_each_and_a_cold_house_lit() -> String:
	var v := _village(1.0)
	if v.has("why"):
		return v.why
	var w: World = v.w
	var store = Places.store(w, defs, v.folk[0], v.home)
	if store == null:
		return "no store at the homestead"
	_give(w, store.storage, "firewood", 60)
	v.b.fuel = 0.0   # house B's hearth out: its people's own hearth to light
	w.index_structures(defs)
	var goals := _think(w, v.folk)
	var tenders := []
	for e in v.folk:
		if String(e.ai.goal) == "tend_fire":
			tenders.append(e)
	if tenders.is_empty() or tenders.size() > AI.TENDERS_MOST:
		return "one or two see to the two low hearths, not %d: %s" % [tenders.size(), goals]
	if tenders.size() == 2 and AI._fire_to_tend(w, defs, tenders[0], v.home) == AI._fire_to_tend(w, defs, tenders[1], v.home):
		return "the two tenders see to one hearth between them, not one each"
	var r := _live(v, 24.0)
	if not r.fed.has(int(v.b.id)):
		return "the cold house's own hearth lit within a day (fed: %s)" % [r.fed.keys()]
	if not r.fed.has(int(v.a.id)):
		return "the other hearth seen to as well (fed: %s)" % [r.fed.keys()]
	print("  tenders %d (%s); both fed within %.1f h" % [tenders.size(), goals, float(r.hours)])
	return _problems(w)


## A winter midnight, house A's hearth lit and B's out, with free beds in each. B's three, warmly
## dressed, sleep in their own beds (their roof is enough). Undressed (their roof not enough), each
## goes to a free bed in lit house A, one to a bed: never the ground by another fire.
func own_beds_not_a_neighbours_fire() -> String:
	var v := _village(20.0)
	if v.has("why"):
		return v.why
	var w: World = v.w
	var t: int = w.time
	while Clock.season(t, defs.config.calendar) != "winter":
		t += Clock.DAY
	w.time = t - t % Clock.DAY
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns"):
			s.fuel = 0.0   # (every fire out but house A's: the old hut too)
	v.a.fuel = 20.0
	w.index_structures(defs)
	var air: float = Weather.air_temp(w, defs, w.time)
	var roof: float = float(defs.get_def("structures", "stone_house").properties.insulation)
	for e in v.in_b:
		_clear(w, e.inventory, func(it): return defs.get_def("items", it).has("slot"))
		for it in ["quilted_jerkin", "lined_cloak", "felt_boots", "fur_hood", "wool_mittens"]:
			_give(w, e.inventory, it, 1)
		var felt: float = air + Needs.carried_property(defs, e, "insulation") + roof
		if felt < 16.0:
			return "the check's warm clothes don't make %.1f °C air comfortable under a stone roof (%.1f)" % [air, felt]
		var spot := Places.warm_spot(w, defs, e, v.home)
		if spot != e.bed:
			return "%s, warmly dressed in a house whose hearth is out (%.1f °C under its roof), sleeps in their own bed, not at %s" % [e.name, felt, spot]
	var a_tiles := _tiles(v.a)
	var taken := {}
	for e in v.folk:
		taken[e.bed] = true
	taken[w.pc_entity().bed] = true
	var free_a: int = int(defs.get_def("structures", "stone_house").capacity)
	for p in a_tiles:
		if taken.has(p):
			free_a -= 1
	var went := {}
	for e in v.in_b:
		_clear(w, e.inventory, func(it): return defs.get_def("items", it).has("slot"))
		var felt: float = air + Needs.carried_property(defs, e, "insulation") + roof
		var spot := Places.warm_spot(w, defs, e, v.home)
		if felt >= 16.0:
			return "the check's undressed sleeper is still comfortable (%.1f)" % felt
		if went.size() < free_a:
			if not a_tiles.has(spot):
				return "%s, cold under their own roof (%.1f), goes to a free bed in the lit house, not %s" % [e.name, felt, spot]
			if taken.has(spot) or went.has(spot):
				return "%s's spot %s is a bed someone else has or lies in" % [e.name, spot]
			went[spot] = true
			e.pos = spot
		elif spot != e.bed:
			return "%s, with the lit house's free beds taken, sleeps under their own roof, not at %s (the ground by a fire is colder)" % [e.name, spot]
	if went.size() != mini(free_a, v.in_b.size()):
		return "the lit house's %d free beds were shared (%d went)" % [free_a, went.size()]
	print("  dressed: own beds; undressed at %.1f °C: %d to the lit house's free beds, the rest in their own" % [air, went.size()])
	return _problems(w)


## Brackenford (a forge, Orrin the smith, ore, no charcoal): with only a little firewood at home, no
## charcoal is burned from it; with the hearths' wood and the charcoal's beside it, it is.
func a_smelting_village_keeps_wood_for_its_hearths() -> String:
	for plenty in [false, true]:
		var w := _world()
		var home := Places.area(w, "brackenford")
		var folk: Array = Places.members(w, "brackenford")
		var smith = null
		for o in folk:
			if o.name == "Orrin":
				smith = o
		if smith == null:
			return "no Orrin at Brackenford"
		for s in Places.stores(w, defs, home):
			_clear(w, s.storage, func(it): return _is_fuel(it) or it in ["iron", "iron_ore"])
		for o in folk:
			_clear(w, o.inventory, func(it): return _is_fuel(it) or it in ["iron", "iron_ore"])
		var store = Places.store(w, defs, smith, home)
		_give(w, store.storage, "iron_ore", 4)
		_give(w, store.storage, "dried_berries", 400)
		_give(w, store.storage, "water", 20)
		var hearths: float = Priorities.burn_per_day(w, defs, home) * Priorities.FUEL_DAYS
		var logs: int = 8 if not plenty else int(ceil(hearths * 4.0)) + 20
		_give(w, store.storage, "firewood", logs)
		var pri := Priorities.of(w, defs, smith)
		var pid := String(pri.get("home_craft", {}).get("pid", ""))
		var fuel: Dictionary = pri.get("fuel", {})
		if not plenty and pid == "make_charcoal":
			return "with %d firewood at home and the hearths wanting %s, the smith burns it into charcoal" % [logs, fuel.get("hearths", "?")]
		if plenty and pid != "make_charcoal":
			return "with %d firewood at home (past the hearths' %s), charcoal for the smelt is made (%s)" % [logs, fuel.get("hearths", "none wanted"), pri.get("home_craft")]
	return ""


## Every tree in the homestead's reach picked clean: a villager's firewood search goes past the
## reach (the hearths' long walk); poles, a forest gathering with no long walk, stay within it.
func wood_from_past_a_stripped_reach() -> String:
	var w := _world()
	var v = null
	for o in Places.members(w, HOME):
		if o.id != w.pc and o.alive:
			v = o
			break
	var reach := Land.reach_rect(w, HOME)
	if reach.size == Vector2i.ZERO or not reach.has_point(v.pos):
		return "the homestead has a reach and the villager stands in it"
	_strip_reach(w, ["chop_firewood", "cut_poles"])
	var p := AI._nearest_tag_spot(w, defs, v.pos, "forest", "chop_firewood", v)
	if p.x < 0:
		return "with no wood left in the reach, firewood is fetched from past it"
	if reach.has_point(p):
		return "firewood found at %s, inside the stripped reach %s" % [p, reach]
	var q := AI._nearest_tag_spot(w, defs, v.pos, "forest", "cut_poles", v)
	if q.x >= 0 and not reach.has_point(q):
		return "poles fetched from %s, past the reach (only the hearths' wood goes past it)" % q
	print("  firewood from %s, %d tiles off, past the reach %s" % [p, maxi(absi(p.x - v.pos.x), absi(p.y - v.pos.y)), reach])
	return ""
