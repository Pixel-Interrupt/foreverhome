extends SceneTree
## 0.50: the pressure of plenty, counted (systems/contagion.gd, systems/vermin.gd, blight in
## systems/farming.gd). Runs a world for --days, live (Sim.run an hour at a time, the player
## kept fed and well at home) or in the day step (--skip: a skip's days, everyone away), and
## prints per year (60 days): outbreaks (a sickness that passes person to person reaching a
## place after 10 clear days), cases by sickness, deaths by cause, food lost to rot and to
## vermin (in person-days of food), crops lost by why, and the living by place at the end.
##   godot --headless --path game --script res://tools/census_plague050.gd -- \
##       [--world /abs/export.json | --seed 5] [--days 120] [--skip] [--every 60]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Store := preload("res://sim/save/store.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Args := preload("res://tools/args.gd")

const CLEAR_DAYS := 10

var defs: Defs
var w
var last_t := -1
var y := {}
var active := {}   # "place|disease" -> last day a case began or was seen there
var nutrition := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	for id in defs.ids("items"):
		nutrition[id] = float(defs.get_def("items", id).get("properties", {}).get("nutrition", 0.0))
	if args.has("world"):
		var r: Dictionary = Store.read_world_file(String(args.world), defs)
		if r.world == null:
			print("can't read the world: %s" % r.error)
			quit(1)
			return
		w = r.world
		w._defs = defs
	else:
		w = World.new()
		w.found(defs, int(args.get("seed", "5")), "2026-11-21T00:00:00Z")
	var days := int(args.get("days", "120"))
	var every := int(args.get("every", "60"))
	var skip := args.has("skip")
	var pc = w.pc_entity()
	print("world %s, day %d, %d alive (%s), %s" % [args.get("world", "seed " + str(args.get("seed", "5"))), Clock.day(w.time),
			_alive(), _by_place(), "day step" if skip else "live"])
	last_t = w.time
	_reset()
	var t0 := Time.get_ticks_msec()
	if skip:
		Skip.begin(w, defs)
	var problems := 0
	for day in days:
		if skip:
			Skip.run(w, defs, 1)
		else:
			for h in 24:
				Sim.run(w, defs, Clock.HOUR)
				if pc.alive:
					for n in defs.ids("needs"):
						pc.needs[n] = 100.0
					pc.health = 100.0
		_tally()
		if args.has("watch"):   # a line a day on the player's home: its stores and its people
			_watch(day + 1)
		if (day + 1) % 10 == 0:
			var pr := Invariants.check(w, defs)
			if not pr.is_empty():
				problems += 1
				print("INVARIANT day %d: %s" % [day + 1, str(pr).left(300)])
		if (day + 1) % every == 0 or day + 1 == days:
			_report(day + 1, (Time.get_ticks_msec() - t0) / 1000.0)
			_reset()
	quit(0 if problems == 0 else 1)


func _reset() -> void:
	y = {"outbreaks": {}, "cases": {}, "deaths": {}, "rot": 0.0, "vermin": 0.0, "crops": {}, "blighted": 0, "births": 0, "kept_apart": 0, "sparks": 0}


func _alive() -> int:
	return w.living_people().filter(func(e): return e.kind == "person" and e.alive).size()


func _by_place() -> String:
	var n := {}
	for e in w.living_people():
		if e.kind != "person" or not e.alive:
			continue
		var h := Places.home_id(w, e)
		h = "band" if Places.is_group_home(h) else ("none" if h == "" else h)
		n[h] = int(n.get(h, 0)) + 1
	var ks := n.keys()
	ks.sort()
	return ", ".join(PackedStringArray(ks.map(func(k): return "%s %d" % [k, n[k]])))


func _place_of(id: int) -> String:
	var e = w.entities.get(id)
	if e == null:
		return "?"
	var h := Places.home_id(w, e)
	return "band" if Places.is_group_home(h) else ("none" if h == "" else h)


func _tally() -> void:
	var start: int = w.events.size()
	while start > 0 and int(w.events[start - 1].t) > last_t:
		start -= 1
	for i in range(start, w.events.size()):
		var ev: Dictionary = w.events[i]
		var d: Dictionary = ev.data
		match String(ev.kind):
			"fell_ill":
				var dis := String(d.get("disease", ""))
				y.cases[dis] = int(y.cases.get(dis, 0)) + 1
				if bool(defs.get_def("diseases", dis).get("contagious", false)) and not ev.who.is_empty():
					var key := "%s|%s" % [_place_of(int(ev.who[0])), dis]
					var today := Clock.day(int(ev.t))
					if today - int(active.get(key, -1000)) > CLEAR_DAYS:
						y.outbreaks[dis] = int(y.outbreaks.get(dis, 0)) + 1
					active[key] = today
				if str(d.get("from", "")) in ["spark", "outside", "animals"]:
					y.sparks += 1
			"died":
				var c := String(d.get("cause", "?"))
				y.deaths[c] = int(y.deaths.get(c, 0)) + 1
				if not ev.who.is_empty() and w.entities.has(int(ev.who[0])):
					var de = w.entities[int(ev.who[0])]
					var fw := 0
					for s in Places.stores(w, defs, Places.home_area(w, de)) if Places.home_id(w, de) != "" else []:
						for st in s.storage:
							if String(st.item) == "firewood":
								fw += int(st.qty)
					print("  DIED day %d %s of %s at %s (%s): sick %s, needs %s, firewood at home %d" % [Clock.day(int(ev.t)), de.name, c, _place_of(de.id),
							Clock.season(int(ev.t), defs.config.calendar), str(de.conditions.map(func(x): return String(x.id))), str(de.needs).left(160), fw])
			"rotted":
				y.rot += float(nutrition.get(String(d.get("item", "")), 0.0)) * int(d.get("qty", 0))
			"vermin":
				for item in d.get("lost", {}):
					y.vermin += float(nutrition.get(String(item), 0.0)) * int(d.lost[item])
			"crop_failed":
				var why := String(d.get("why", "?"))
				y.crops[why] = int(y.crops.get(why, 0)) + 1
			"blighted":
				y.blighted += 1
			"born":
				y.births += 1
			"kept_apart":
				y.kept_apart += 1
	# ongoing cases keep an outbreak open
	for e in w.living_people():
		for c in e.conditions:
			if bool(defs.get_def("diseases", String(c.id)).get("contagious", false)):
				active["%s|%s" % [_place_of(e.id), String(c.id)]] = Clock.day(w.time)
	last_t = w.time


func _watch(day: int) -> void:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if home == "":
		home = "homestead"   # (an idle player can be turned out by the household: watch the homestead)
	var fw := 0
	var food := 0.0
	for s in Places.stores(w, defs, Places.area(w, home)):
		for st in s.storage:
			if String(st.item) == "firewood":
				fw += int(st.qty)
			food += float(nutrition.get(st.item, 0.0)) * int(st.qty)
	var who := PackedStringArray()
	for e in Places.members(w, home):
		if e != pc:
			who.append("%s %s%s food %d warm %d rest %d" % [e.name, e.ai.get("goal", "-"), (" SICK " + str(e.conditions.map(func(c): return c.id))) if not e.conditions.is_empty() else "",
					int(e.needs.get("food", 0)), int(e.needs.get("warmth", 0)), int(e.needs.get("rest", 0))])
	print("  WATCH day %d (%s): firewood %d, food %.0f person-days; %s" % [day, Clock.season(w.time, defs.config.calendar), fw, food / Raids.per_day_food(defs), "; ".join(who)])


func _fmt(d: Dictionary) -> String:
	var ks := d.keys()
	ks.sort()
	return "{" + ", ".join(PackedStringArray(ks.map(func(k): return "%s %s" % [k, str(d[k])]))) + "}"


func _report(day: int, secs: float) -> void:
	var pd: float = Raids.per_day_food(defs)
	var food := 0.0
	for s in w.structures:
		if Places.is_store(defs, s):
			for st in s.storage:
				food += float(nutrition.get(st.item, 0.0)) * int(st.qty)
	print("YEAR to day %d (%.0f s): outbreaks %s, cases %s, sparks %d, kept apart %d, deaths %s, births %d, food lost (person-days): rot %.0f, vermin %.0f; crops lost %s, blighted %d; alive %d (%s); food in stores %.0f person-days" % [
			day, secs, _fmt(y.outbreaks), _fmt(y.cases), y.sparks, y.kept_apart, _fmt(y.deaths), y.births, y.rot / pd, y.vermin / pd,
			_fmt(y.crops), y.blighted, _alive(), _by_place(), food / pd])
