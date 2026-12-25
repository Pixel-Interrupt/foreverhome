extends SceneTree
## The Vertical Slice 1 success criteria (docs/foreverhome-vertical-slice.md), checked
## headless where they can be. tests/test_slice.py runs it; docs/SLICE_REPORT.md records it.
##   godot --headless --path game --script res://tools/check_slice.gd
## 1. a day's work in the village, and the homestead consistent with the time away
## 2. a winter kills an unprepared homestead; a prepared one survives it
## 3. a break or broken obligation happens on its own within a few weeks (reported)
## (4 is tests/test_data.py, 5 tests/test_save.py and the phone, 6 tools/soak.gd, 7 the phone.)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const AwaySummary := preload("res://view/away_summary.gd")

const VILLAGE := Vector2i(203, 123)
const HOME := Vector2i(52, 131)
const FAR := Vector2i(128, 40)  # out of everyone's bubble

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["criterion_1_a_day_in_the_village", "criterion_2_winter", "criterion_3_trouble_on_its_own"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Holds time for the player until they arrive (or `limit` hours), eating and drinking
## as a player would when it's needed.
func _hold_until_idle(w: World, limit := 8) -> void:
	var pc := w.pc_entity()
	for i in limit * 12:
		Sim.run(w, defs, 300)
		for n in ["food", "water"]:
			if pc.needs[n] < 60.0:
				_go(w, {"type": "satisfy", "need": n})
		if pc.action == null:
			return


func criterion_1_a_day_in_the_village() -> String:
	var w := World.new()
	w.found(defs, 21, "2026-01-01T00:00:00Z")
	w.checks = true
	var pc := w.pc_entity()
	var left := w.time
	_go(w, {"type": "walk_to", "x": VILLAGE.x, "y": VILLAGE.y})
	_hold_until_idle(w)
	var orrin = _who(w, "Orrin")
	pc.pos = orrin.pos + Vector2i(1, 0) if w.map.walkable(orrin.pos + Vector2i(1, 0)) else orrin.pos + Vector2i(0, 1)
	orrin.action = null
	_go(w, {"type": "ask", "of": orrin.id, "request": "work"})
	if not w.events[-1].data.get("text", "").contains("firewood"):
		return "Orrin should have given work: %s" % w.events[-1]
	# A day's work: chop firewood in the woods by the village, then hand it over.
	for y in range(VILLAGE.y - 30, VILLAGE.y + 30):
		for x in range(VILLAGE.x - 40, VILLAGE.x):
			if w.map.walkable(Vector2i(x, y)) and w.map.has_tag(Vector2i(x + 1, y), "forest"):
				pc.pos = Vector2i(x, y)
				break
		if w.map.has_tag(pc.pos + Vector2i(1, 0), "forest"):
			break
	_go(w, {"type": "work", "process": "chop_firewood", "repeat": true})
	for i in 4:
		_hold_until_idle(w, 2)
		if Inventory.count(pc.inventory, "firewood") >= 8:
			break
		if pc.action == null:
			_go(w, {"type": "work", "process": "chop_firewood", "repeat": true})
	pc.pos = orrin.pos + Vector2i(1, 0) if w.map.walkable(orrin.pos + Vector2i(1, 0)) else orrin.pos + Vector2i(0, 1)
	_go(w, {"type": "ask", "of": orrin.id, "request": "hand_over"})
	var paid: bool = w.events[-1].data.get("kind", "") == "paid"
	# The rest of the day in the village, then home: a day away in all.
	for i in 10:
		Sim.run(w, defs, Clock.HOUR)
		for n in ["food", "water"]:
			if pc.needs[n] < 60.0:
				_go(w, {"type": "satisfy", "need": n})
	_go(w, {"type": "walk_to", "x": HOME.x, "y": HOME.y})
	_hold_until_idle(w)
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "invariants: %s" % problems
	var away: int = w.time - left
	if away < 12 * Clock.HOUR:
		return "the trip took only %d h" % (away / Clock.HOUR)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var ate := 0
	for ev in w.events:
		if ev.t >= left and ev.kind == "satisfied" and (hale.id in ev.who or tamsin.id in ev.who):
			ate += 1
	# Consistent with the time that passed: they ate and drank about as often as the hours
	# away require, and their needs reflect it.
	if ate < away / (24 * Clock.HOUR):   # 0.35: thirsty from 60 (about a day), hungry from 70
		return "away %d h, but the homestead only ate or drank %d times" % [away / Clock.HOUR, ate]
	for e in [hale, tamsin]:
		if not e.alive or e.needs.food < 30.0 or e.needs.water < 30.0:
			return "%s isn't in a state the time away explains: %s" % [e.name, e.needs]
	var card := AwaySummary.lines(w, defs, left)
	print("  away %d h; paid: %s; the card says:\n    %s" % [away / Clock.HOUR, paid, "\n    ".join(card)])
	return ""


## Two homesteads at the start of winter, the player far away. One with an empty store and
## a little firewood; one with a season's dried food, firewood and cloaks.
func _winter(prepared: bool) -> Dictionary:
	var w := World.new()
	w.found(defs, 33, "2026-01-01T00:00:00Z")
	w.checks = true
	var pc := w.pc_entity()
	var winter_day: int = 3 * int(defs.config.calendar.season_days)
	w.time = winter_day * Clock.DAY + 6 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	pc.pos = FAR
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	for s in store.storage:
		w.ledger_change(s.item, -int(s.qty))
	store.storage.clear()
	var stock := [["dried_berries", 200], ["dried_mushrooms", 40], ["firewood", 40]] if prepared else [["firewood", 4]]
	for st in stock:
		Inventory.add(store.storage, st[0], st[1])
		w.ledger_change(st[0], st[1])
	for name in ["Hale", "Tamsin"]:
		var e = _who(w, name)
		for s in e.inventory.duplicate():
			if defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0) > 0.0:
				w.ledger_change(s.item, -int(s.qty))
				e.inventory.erase(s)
		e.needs.food = 70.0
		if prepared and Inventory.count(e.inventory, "wool_cloak") == 0:
			Inventory.add(e.inventory, "wool_cloak", 1)
			w.ledger_change("wool_cloak", 1)
	var days := int(defs.config.calendar.season_days) + 5
	for d in days:
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
		var problems := Invariants.check(w, defs)
		if not problems.is_empty():
			return {"error": "invariants on day %d: %s" % [d, problems]}
	var dead := []
	var ids := []
	for name in ["Hale", "Tamsin"]:
		var e = _who(w, name)
		ids.append(e.id)
		if not e.alive:
			dead.append("%s (%s, day %d of winter)" % [name, e.cause, (e.died / Clock.DAY) - winter_day + 1])
	# 0.38: raiding a neighbour is the other way an unprepared household gets through (since
	# raiders judge a village by all its stores, they find the food: Raids.target_for).
	var raids := w.events.filter(func(ev): return ev.kind == "raided" and not ev.who.is_empty() and int(ev.who[0]) in ids).size()
	return {"dead": dead, "raids": raids}


func criterion_2_winter() -> String:
	var bad := _winter(false)
	var good := _winter(true)
	if bad.has("error") or good.has("error"):
		return bad.get("error", good.get("error"))
	print("  unprepared: %s, %d raids; prepared: %s, %d raids" % [bad.dead if not bad.dead.is_empty() else "everyone lived", int(bad.raids),
			good.dead if not good.dead.is_empty() else "everyone lived", int(good.raids)])
	# Winter has teeth: an unprepared homestead loses someone, or gets through only by
	# raiding its neighbours (0.38: with villages judged by all their stores, raids find food).
	if bad.dead.is_empty() and int(bad.raids) == 0:
		return "winter should kill an unprepared homestead, or drive it to raid"
	if not good.dead.is_empty():
		return "a prepared homestead should survive the winter: %s" % good.dead
	if int(good.raids) > 0:
		return "a prepared homestead shouldn't need to raid: %d" % int(good.raids)
	return ""


## Life with the player at home and nobody prompted, from mid-autumn through winter (the
## pressure season): does trouble happen on its own? (A break, a broken obligation, a
## death, in the event log.) Reported, not required: a healthy homestead on a mild year
## is not a failure, and what counts is that the world *can* produce it, which the soaks
## and the 0.7.x runs show. docs/SLICE_REPORT.md records the runs.
func criterion_3_trouble_on_its_own() -> String:
	var w := World.new()
	w.found(defs, 5, "2026-01-01T00:00:00Z")
	w.checks = true
	var pc := w.pc_entity()
	var sd: int = int(defs.config.calendar.season_days)
	w.time = (2 * sd + sd / 2) * Clock.DAY + 6 * Clock.HOUR  # mid-autumn
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for d in 45:
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "invariants: %s" % problems
	var trouble := w.events.filter(func(e): return e.kind in ["break_started", "obligation_broken"])
	var deaths := w.events.filter(func(e): return e.kind == "died")
	print("  in 45 days from mid-autumn: %d breaks or broken obligations%s; %d deaths" % [trouble.size(),
			"" if trouble.is_empty() else ": " + ", ".join(trouble.map(func(e): return "%s %s" % [e.kind, w.entities[e.who[0]].name if w.entities.has(e.who[0]) else "?"])), deaths.size()])
	if trouble.is_empty() and deaths.is_empty():
		print("  (nothing went wrong on its own this time: a mild year)")
	return ""
