extends SceneTree
## 1.7.1 (systems/comfort.gd): a varied plate (eat_varied) and a feast of one's own (feast_when_plenty).
## tests/test_table171.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_table171.gd [-- --only name]
## Each is tried without the change too (Comfort.off), where it has to go the old way.

const Args := preload("res://tools/args.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")

const NAMES := ["a_varied_plate_about_the_player", "a_varied_plate_out_of_sight", "a_varied_plate_in_the_day_step", "the_player_picks_their_own", "what_spoils_goes_first_when_short",
	"no_more_food_eaten_for_it", "the_herds_grain_is_left", "who_missed_it_holds_their_own", "a_feast_of_ones_own_about_the_player", "a_feast_of_ones_own_out_of_sight", "a_feast_of_ones_own_in_the_day_step", "no_feast_without_plenty"]
const KEEPS := {"smoked_fish": 120, "turnip": 160, "dried_berries": 160, "dried_meat": 100, "hazelnuts": 120, "carrot": 100}

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		Comfort.off = false
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- a made world --------------------------------------------------------------------------------

## A world at noon of its eleventh day, `place` as well off as can be, its hearths lit, its food nothing but `foods`.
func _world(place: String, foods: Dictionary) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.time = 10 * Clock.DAY + 12 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var home := Places.area(w, place)
	for s in Places.stores(w, defs, home):
		_clear(w, s.storage)
	for m in _people(w, place):
		_clear(w, m.inventory)
		m.needs["comfort"] = 30.0
	_stock(w, place, foods)
	Prosperity._memo_hour = -1
	var p: Dictionary = Prosperity.of(w, defs, place)
	var top: int = Prosperity.BANDS.size()
	if int(p.band) < top:
		_stock(w, place, {"coin": int(ceil((float(Prosperity.BANDS[top - 1]) * maxi(1, int(p.people)) - float(p.wealth)) / Prosperity.worth(defs, "coin"))) + 50})
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns") and home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			s.fuel = 40.0
	w.index_structures(defs)
	_forget(w)
	return w


func _forget(w) -> void:
	Prosperity._memo_hour = -1
	Comfort._due.clear()
	Priorities.forget(w)
	Longing.forget(w)


func _clear(w, stacks: Array) -> void:
	for st in stacks.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(String(st.item), -int(st.qty))
			stacks.erase(st)


func _stock(w, place: String, foods: Dictionary) -> void:
	var st: Dictionary = Places.stores(w, defs, Places.area(w, place))[0]
	for item in foods:
		Inventory.add(st.storage, item, int(foods[item]))
		w.ledger_change(item, int(foods[item]))


func _people(w, place: String) -> Array:
	return Places.members(w, place).filter(func(m): return m.kind == "person" and m.alive and m.id != w.pc)


func _with(foods: Dictionary, more: Dictionary) -> Dictionary:
	return foods.merged(more)


## Somebody who ate nothing but porridge lately, hungry again.
func _tired_of_porridge(w, e) -> void:
	e.ai["ate"] = {"porridge": Clock.day(w.time) - 2}
	e.needs["food"] = 65.0
	e.needs["water"] = 100.0
	e.needs["rest"] = 100.0


func _kinds(w, e) -> float:
	var c: Dictionary = Comfort.config(defs)
	return Comfort.variety(w, defs, e, int(c.variety_days), float(c.meal_counts))


func _wanted() -> float:
	return float(Comfort.config(defs).variety_wanted[-1])


func _feasts(w, place: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == "feast" and String(ev.data.get("place", "")) == place)


func _clean(w) -> String:
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "invariants: %s" % "; ".join(problems)


# --- a varied plate ------------------------------------------------------------------------------

func _plate_live(off: bool) -> Array:
	Comfort.off = off
	var w := _world("homestead", _with(KEEPS, {"porridge": 40}))
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, Places.stores(w, defs, Places.area(w, "homestead"))[0], pc.pos)
	Tiers.update(w, defs)
	var e = _people(w, "homestead")[0]
	_tired_of_porridge(w, e)
	for i in 120:
		Sim.run(w, defs, Clock.MINUTE)
		if int(e.ai.ate.values().max()) == Clock.day(w.time):
			break
	return [w, e]


func a_varied_plate_about_the_player() -> String:
	var was: Array = _plate_live(true)
	if was[1].tier != 1 or was[1].ai.ate.keys() != ["porridge"] or int(was[1].ai.ate.porridge) != Clock.day(was[0].time):
		return "without it, porridge again: tier %d %s" % [was[1].tier, was[1].ai.ate]
	var now: Array = _plate_live(false)
	if _kinds(now[0], now[1]) < _wanted():
		return "a plate of what they haven't had: %s kinds of %s, %s" % [_kinds(now[0], now[1]), _wanted(), now[1].ai.ate]
	if float(now[1].needs.food) < 90.0:
		return "and their fill of it: %s" % now[1].needs.food
	return _clean(now[0])


func _plate_away(off: bool) -> Array:
	Comfort.off = off
	var w := _world("brackenford", _with(KEEPS, {"porridge": 40}))
	Tiers.update(w, defs)
	var e = _people(w, "brackenford")[0]
	_tired_of_porridge(w, e)
	Tiers._satisfy(w, defs, e, "food", Places.home_area(w, e))
	return [w, e]


func a_varied_plate_out_of_sight() -> String:
	var was: Array = _plate_away(true)
	if was[1].tier != 2 or was[1].ai.ate.keys() != ["porridge"]:
		return "without it, porridge again: tier %d %s" % [was[1].tier, was[1].ai.ate]
	var now: Array = _plate_away(false)
	if _kinds(now[0], now[1]) < _wanted() or float(now[1].needs.food) < 90.0:
		return "a plate of what they haven't had, and their fill: %s, %s" % [now[1].ai.ate, now[1].needs.food]
	if Inventory.count(now[1].inventory, "porridge") > 1:
		return "nothing carried off to spoil: %s" % [now[1].inventory]
	return _clean(now[0])


## Days of the day step with a fresh pot on every morning: [world, the fewest kinds anybody had at the end].
func _plate_days(off: bool, foods: Dictionary, days: int) -> Array:
	Comfort.off = off
	var w := _world("homestead", foods)
	w.skipping = true
	for m in _people(w, "homestead"):
		m.ai["ate"] = {}
	for i in days:
		_stock(w, "homestead", {"porridge": 12})
		Chronicle.day(w, defs)
	var least := INF
	for m in _people(w, "homestead"):
		least = minf(least, _kinds(w, m))
	return [w, least]


func a_varied_plate_in_the_day_step() -> String:
	var was: Array = _plate_days(true, KEEPS, 6)
	var now: Array = _plate_days(false, KEEPS, 6)
	if float(was[1]) >= _wanted():
		return "without it, somebody goes short of kinds: %s" % was[1]
	if float(now[1]) < _wanted():
		return "everybody has the kinds they look for: %s of %s (%s without)" % [now[1], _wanted(), was[1]]
	return _clean(now[0])


func the_player_picks_their_own() -> String:
	var used := []
	for off in [true, false]:
		Comfort.off = off
		var w := _world("homestead", _with(KEEPS, {"porridge": 40}))
		var pc := w.pc_entity()
		_clear(w, pc.inventory)
		_tired_of_porridge(w, pc)
		pc.pos = Places.beside(w, defs, Places.stores(w, defs, Places.area(w, "homestead"))[0], pc.pos)
		var why := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
		if why != "":
			return why
		used.append(w.events[-1].data.used)
	return "" if used[0] == used[1] and used[0].keys() == ["porridge"] else "Eat gives what spoils soonest, as before: %s" % [used]


## A home with less than the season asks for: everyone eats exactly as they did.
func what_spoils_goes_first_when_short() -> String:
	var ate := []
	for off in [true, false]:
		Comfort.off = off
		var w := _world("brackenford", {"porridge": 12, "smoked_fish": 6, "turnip": 6, "hazelnuts": 6, "dried_berries": 6})
		var l: Dictionary = Priorities.larder(w, defs, "brackenford")
		if float(l.have) >= float(l.want):
			return "a village short of food was meant: %s" % l
		Tiers.update(w, defs)
		var e = _people(w, "brackenford")[0]
		_tired_of_porridge(w, e)
		Tiers._satisfy(w, defs, e, "food", Places.home_area(w, e))
		ate.append([e.ai.ate, e.needs.food, Places.food_at(w, defs, Places.area(w, "brackenford"))])
	if str(ate[0]) != str(ate[1]):
		return "short of food, nothing changes: %s" % [ate]
	return ""


## The same food goes, only other kinds of it: twelve days' meals from the same stores.
func no_more_food_eaten_for_it() -> String:
	var ate := []
	for off in [true, false]:
		Comfort.off = off
		var w := _world("homestead", _with(KEEPS, {"porridge": 200}))
		var e = _people(w, "homestead")[0]
		var home := Places.area(w, "homestead")
		var before := Places.food_at(w, defs, home)
		for i in 12:
			e.needs["food"] = 88.0
			Chronicle._eat(w, defs, e, "food", Chronicle._larders(w, defs, home), Chronicle._food_order(defs))
			w.time += Clock.DAY
			_forget(w)
		ate.append(before - Places.food_at(w, defs, home))
	return "" if float(ate[1]) <= float(ate[0]) + 10.0 else "twelve days' meals: %s without, %s with" % ate


func the_herds_grain_is_left() -> String:
	var w := _world("homestead", {"porridge": 40, "barley": 800, "turnip": 400})
	var e = _people(w, "homestead")[0]
	_tired_of_porridge(w, e)
	var home := Places.area(w, "homestead")
	var first: Array = Places.food_first(w, defs, home, "nutrition", {})
	var free: Array = Comfort.table_stop(w, defs, e, home, {}, first)
	var kept: Array = Comfort.table_stop(w, defs, e, home, {"barley": 800}, first)
	if free.is_empty() or not "barley" in free[1]:
		return "barley is something else to eat: %s" % [free]
	if kept.is_empty() or "barley" in kept[1]:
		return "but not the herd's: %s" % [kept]
	return ""


# --- a feast of one's own --------------------------------------------------------------------------

## The home held one five days ago that `e` wasn't at; an evening, with plenty in.
func _missed(place: String, off: bool, foods := KEEPS) -> Array:
	Comfort.off = off
	var w := _world(place, _with(foods, {"porridge": 20}))
	w.time = (40 + Clock.day(w.time)) * Clock.DAY + 18 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var folk := _people(w, place)
	var e = folk[0]
	var last: int = w.time - 5 * Clock.DAY
	w.entities[int(w.place_ids[place])].ai["feasted"] = last
	for m in Places.members(w, place):
		m.ai["feast"] = last
		m.needs["comfort"] = 60.0
		for n in ["food", "water", "rest", "warmth"]:
			m.needs[n] = 100.0
	e.ai["feast"] = w.time - 35 * Clock.DAY
	e.needs["comfort"] = 23.0
	_forget(w)
	return [w, e, folk]


func who_missed_it_holds_their_own() -> String:
	var was: Array = _missed("homestead", true)
	if Comfort.due(was[0], defs, was[1]):
		return "without it, nobody's for a season"
	var now: Array = _missed("homestead", false)
	var w = now[0]
	if not Comfort.due(w, defs, now[1]):
		return "they hold their own: %s" % Priorities.larder(w, defs, "homestead")
	if now[2].size() > 1 and Comfort.due(w, defs, now[2][1]):
		return "whoever was at it doesn't"
	var goal: Dictionary = AI.choose(w, defs, now[1])
	if String(goal.name) != "feast":
		return "they choose it: %s" % goal
	w.time -= 3 * Clock.DAY
	_forget(w)
	if Comfort.due(w, defs, now[1]):
		return "not two days after the last"
	w.time += 3 * Clock.DAY
	now[1].needs["comfort"] = 60.0
	_forget(w)
	if Comfort.due(w, defs, now[1]):
		return "nor when they're content"
	return ""


func a_feast_of_ones_own_about_the_player() -> String:
	for off in [true, false]:
		var got: Array = _missed("homestead", off)
		var w = got[0]
		var pc = w.pc_entity()
		pc.pos = Places.beside(w, defs, Comfort.hearth(w, defs, Places.area(w, "homestead"), pc.pos), pc.pos)
		Tiers.update(w, defs)
		if got[1].tier != 1:
			return "about the player: tier %d" % got[1].tier
		Sim.run(w, defs, 3 * Clock.HOUR)
		var n := _feasts(w, "homestead")
		if off and not n.is_empty():
			return "without it, none: %s" % [n]
		if not off and (n.size() != 1 or not got[1].id in n[0].who or Comfort.parts(w, defs, got[1], Comfort.config(defs)).has("feast")):
			return "one, and they're at it: %s" % [n]
		if not off and _clean(w) != "":
			return _clean(w)
	return ""


func a_feast_of_ones_own_out_of_sight() -> String:
	for off in [true, false]:
		var got: Array = _missed("brackenford", off)
		var w = got[0]
		Tiers.update(w, defs)
		if got[1].tier != 2:
			return "out of sight: tier %d" % got[1].tier
		for m in got[2]:
			Tiers.step(w, defs, m)
		var n := _feasts(w, "brackenford")
		if n.size() != (0 if off else 1) or (not off and not got[1].id in n[0].who):
			return "%s: %s" % ["without it, none" if off else "one, and they're at it", n]
		if _clean(w) != "":
			return _clean(w)
	return ""


func a_feast_of_ones_own_in_the_day_step() -> String:
	for off in [true, false]:
		var got: Array = _missed("homestead", off)
		var w = got[0]
		w.skipping = true
		for i in Comfort.DAY_STEP_EVERY:
			got[1].needs["comfort"] = 23.0
			Chronicle.day(w, defs)
		var n := _feasts(w, "homestead")
		if n.size() != (0 if off else 1):
			return "%s: %s" % ["without it, none" if off else "one in the days after", n]
	return ""


## Less than AI_FOOD_DAYS in, or as much but nothing that will keep, with the season's food still to put by: none.
func no_feast_without_plenty() -> String:
	var heads: int = Places.members(_world("homestead", {}), "homestead").size()
	var per: float = 12.5 * heads
	var few: Array = _missed("homestead", false, {"dried_meat": int(per), "hazelnuts": int(per), "dried_berries": 20})   # (seven days, and the pot)
	var fresh: Array = _missed("homestead", false, {"berries": int(per * 8.0), "mushrooms": int(per * 6.0), "plums": int(per * 3.0)})   # (thirty days)
	for got in [few, fresh]:
		if Comfort.due(got[0], defs, got[1]):
			return "%s days in, %s: nobody holds one" % [Places.food_days(got[0], defs, "homestead", 12.5), Priorities.larder(got[0], defs, "homestead")]
	if float(Places.food_days(fresh[0], defs, "homestead", 12.5).days) < Comfort.AI_FOOD_DAYS:
		return "plenty that won't keep was meant: %s" % Places.food_days(fresh[0], defs, "homestead", 12.5)
	_stock(fresh[0], "homestead", {"dried_meat": int(per * 4.0)})
	_forget(fresh[0])
	return "" if Comfort.due(fresh[0], defs, fresh[1]) else "and once there is food that keeps, they do: %s" % Priorities.larder(fresh[0], defs, "homestead")
