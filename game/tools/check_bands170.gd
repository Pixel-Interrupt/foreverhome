extends "res://tools/check_trip067.gd"
## 1.7: bands, and what holds people together. band_way_home: days out with a band, and the walk home after, are no
## idling, for as long as the way takes and no longer. tests/test_bands170.py runs it.
##   godot --headless --path game --script res://tools/check_bands170.gd [-- --only name]

const Args := preload("res://tools/args.gd")
const Share := preload("res://sim/systems/share.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Movement := preload("res://sim/systems/movement.gd")

const BANDS := ["days_out_are_no_idling", "the_walk_home_has_its_hours", "home_sooner_it_is_over", "a_home_on_another_map"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in BANDS:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- band_way_home ------------------------------------------------------------------------------

## The player and Dace out on a caravan, 300 tiles from home; a house that works six hours a day.
func _out() -> Dictionary:
	var w := _world()
	var pc := w.pc_entity()
	var dace = _person(w, "Dace", "homestead", ["curious", "ambitious"], 60.0, {"social": 6})
	var stay = _person(w, "Elin", "homestead", ["steady"], 60.0)
	_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
	_place_at(w, pc.pos, [dace, stay])
	_go(w, {"type": "ask_join", "of": dace.id})
	var why := _go(w, {"type": "set_out"})
	if why != "" or Trip.people(w, _band(w)).size() != 2:
		return {"why": "they should be out: %s" % why}
	for e in [pc, dace, stay]:
		e.ai["share"] = {"w": 600, "t": 0}
	return {"w": w, "pc": pc, "dace": dace, "stay": stay}


## `n` days of the household's reckoning: everyone at home six hours' work a day, those of `off` none.
func _days(w: World, n: int, off: Array) -> void:
	for d in n:
		w.time += Clock.DAY - w.time % Clock.DAY
		for e in Share.household(w, "homestead"):
			e.ai.get_or_add("share", {"w": 600, "t": 0})["t"] = 0 if e in off else 600
		Share.day(w, defs)


func _idle(e) -> int:
	return int(e.ai.get("share", {}).get("i", 0))


func days_out_are_no_idling() -> String:
	var t := _out()
	if t.has("why"):
		return t.why
	var w: World = t.w
	var r0 := Social.opinion(w, t.stay.id, w.pc)
	_days(w, 12, [t.pc, t.dace, t.stay])
	if _idle(t.stay) == 0:
		return "twelve days of nothing at home should be idle"
	if _idle(t.pc) > 0 or _idle(t.dace) > 0 or Social.opinion(w, t.stay.id, w.pc) < r0 - 0.001:
		return "out with the band, and thought idle: you %d days, Dace %d" % [_idle(t.pc), _idle(t.dace)]
	if String(Share.status(w, defs, t.pc).state) != "away":
		return "the sheet should say you're on the road: %s" % [Share.status(w, defs, t.pc)]
	return ""


func the_walk_home_has_its_hours() -> String:
	var t := _out()
	if t.has("why"):
		return t.why
	var w: World = t.w
	var home := Places.area(w, "homestead")
	w.time += 8 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	for e in [t.pc, t.dace]:
		e.pos = Vector2i(clampi(home.end.x + 900, 0, w.map.width - 1), home.get_center().y)
	var d: float = t.pc.pos.x - home.end.x + 1
	Trip.finish(w, defs, _band(w), "fell")
	if _band(w) != null:
		return "the band should be over"
	for e in [t.pc, t.dace]:
		var h: float = (int(e.ai.get("way_home", 0)) - w.time) / float(Clock.HOUR)
		var walk: float = d * 1.3 / Movement.tiles_an_hour(defs, e)
		print("   %s: %.1f hours for %d tiles, %.1f of them walked" % [e.name, h, int(d), walk])
		if h < walk - 0.01 or h > walk + 14.0 * floorf(walk / 10.0) + 0.01:
			return "%s has %.1f hours for a walk of %.1f" % [e.name, h, walk]
	var until: int = t.pc.ai.way_home
	while w.time + Clock.DAY < until:
		_days(w, 1, [t.pc, t.dace])
		if _idle(t.pc) > 0 or _idle(t.dace) > 0:
			return "idle on the way home"
	_days(w, 1, [t.pc, t.dace])   # (the day they'd be home)
	if _idle(t.pc) > 0:
		return "the last day of the walk counted against them"
	_days(w, 12, [t.pc, t.dace])
	if _idle(t.pc) == 0 or _idle(t.dace) == 0 or t.pc.ai.has("way_home"):
		return "still on the way home a fortnight after: no end to it"
	return ""


## Home in an hour, they're as anyone at home.
func home_sooner_it_is_over() -> String:
	var t := _out()
	if t.has("why"):
		return t.why
	var w: World = t.w
	var home := Places.area(w, "homestead")
	t.dace.pos = Vector2i(w.map.width - 2, home.get_center().y)
	Trip.finish(w, defs, _band(w), "fell")
	t.dace.ai["way_home"] = w.time + 9 * Clock.DAY
	t.dace.pos = home.get_center()
	_days(w, 1, [t.dace])
	if t.dace.ai.has("way_home") or _idle(t.dace) > 0:
		return "home, and still on the way (or the day of it held against them)"
	_days(w, 10, [t.dace])
	if _idle(t.dace) == 0:
		return "home, and idle for ten days with nobody minding"
	# never out: no grace for a band called off at home
	w = _world()
	_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
	w.pc_entity().pos = Vector2i(w.map.width - 2, home.get_center().y)
	_go(w, {"type": "trip_cancel"})
	return "a band that never set out has a way home" if w.pc_entity().ai.has("way_home") else ""


func a_home_on_another_map() -> String:
	var t := _out()
	if t.has("why"):
		return t.why
	var w: World = t.w
	if not Atlas.on(w):
		Atlas.ensure(w, defs)
	if not Atlas.on(w):
		return "no atlas to try it on"
	var here := Atlas.cell_of(String(w.cell))
	for b in Social.bonds_of(w, t.dace.id, "home"):
		w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	t.dace.ai["homemap"] = Atlas.key(here.x + 2, here.y)
	t.dace.pos = Vector2i(w.map.width / 2, w.map.height / 2)
	Trip.Lazy.l("res://sim/systems/share.gd").way_home(w, defs, t.dace)
	var h: float = (int(t.dace.ai.get("way_home", 0)) - w.time) / float(Clock.HOUR)
	var least: float = w.map.width * 1.5 * 1.3 / Movement.tiles_an_hour(defs, t.dace)
	print("   two maps off: %.0f hours (%.0f of walking)" % [h, least])
	return "" if h >= least * 0.95 and h < least * 3.0 else "two maps' walk given %.1f hours, %.1f of walking" % [h, least]
