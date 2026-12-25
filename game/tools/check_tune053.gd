extends SceneTree
## 0.53: the player's answers on the 0.52 training buildings and exodus (CLAUDE.md "0.53: tuning
## training and exodus"). Each scenario fails without its change:
##  - guards on a watch's rota drill harder (systems/training.gd guard, GUARD_SCORE; the day step);
##  - a training yard (melee) or the butts (ranged) musters a village's defence in a clash
##    decided by the numbers (Trouble.night_strength, Training.muster_mult), continuously;
##  - far traders sell the longbow, priced as crafted goods of its tier;
##  - founders camp and build their first hut by the ordinary build (Exodus.make_camp, built), and a
##    founding nobody lives at, or that gives up, goes back to empty (Exodus.foundings, abandon);
##  - one adult alone may found a village (found_min 1);
##  - the world's ceiling slows births and arrivals, continuously (Exodus.slow) in every tier.
## tests/test_tune053.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_tune053.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Codec := preload("res://sim/save/codec.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Far := preload("res://sim/systems/far.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Social := preload("res://sim/systems/social.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Training := preload("res://sim/systems/training.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-22T00:00:00Z"

var defs: Defs
var cfg0 := {}
var chron0 := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	cfg0 = defs.config.exodus.duplicate(true)
	chron0 = defs.config.chronicle.duplicate(true)
	var names := ["every_guard_on_the_rota_drills_harder", "a_guard_drills_in_the_day_step", "a_yard_musters_the_defence",
			"far_traders_sell_the_longbow", "founders_camp_and_build_their_hut", "a_founding_with_nobody_left_goes_back_to_empty",
			"founders_who_give_up_go_home", "one_alone_founds_a_village", "the_ceiling_slows_births_and_arrivals",
			"a_big_founding_keeps_its_camp", "children_count_toward_the_ceiling", "a_founding_is_given_up_after_a_year"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		defs.config.exodus = cfg0.duplicate(true)
		defs.config.chronicle = chron0.duplicate(true)
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

## A fresh world at `hour` of a day: the first of spring (`spring`), else a summer's.
func _world(p_seed := 7, hour := 10, spring := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	var cal: Dictionary = defs.config.calendar
	if spring:
		while Clock.season(w.time, cal) != "spring":
			w.time += Clock.DAY
	else:
		w.time = (int(cal.season_days) + 2) * Clock.DAY
	w.time = w.time - w.time % Clock.DAY + hour * Clock.HOUR
	return w


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _crowd(w: World, pid: String, n: int, years := 30) -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		out.append(Chronicle._new_adult(w, defs, "Crowd %d" % i, w.time - (years + i % 7) * y, pid))
	return out


func _food(w: World, pid: String, qty: int) -> void:
	var s = Raids.store_in(w, Places.area(w, pid))
	Inventory.add(s.storage, "dried_berries", qty)
	w.ledger_change("dried_berries", qty)


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _raise(w: World, type: String, area: Rect2i) -> Dictionary:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _skip_days(w: World, n: int, until := Callable()) -> int:
	Lazy.l("res://sim/systems/tier3.gd").lift_all(w, defs)
	w.skipping = true
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1 and id != w.pc and Places.home_id(w, e) != "":
			Tiers.demote(w, defs, e)
	var d := 0
	while d < n:
		Chronicle.day(w, defs)
		d += 1
		if until.is_valid() and until.call():
			break
	w.skipping = false
	var pc := w.pc_entity()
	if pc.tier != 1:
		Tiers.promote(w, defs, pc)
	return d


## A group founds a village from a crowded Brackenford: [world, place id, group]. `pair` makes the
## leader a couple; else they go alone.
func _founded(pair := true) -> Array:
	var w := _world()
	var crowd := _crowd(w, "brackenford", 22)
	_food(w, "brackenford", 3000)
	if pair:
		Social.form(w, "partner", crowd[0].id, crowd[1].id)
	var place := _place(w, "brackenford")
	var people: Array = Places.members(w, "brackenford").duplicate()
	var g := Exodus.form_group(w, defs, crowd[0], people)
	if g.is_empty():
		return [w, "", {}]
	var dest := Exodus.destination(w, defs, place, g, Exodus.population(w), true)
	if String(dest.get("kind", "")) != "found":
		return [w, "", g]
	return [w, String(Exodus.go(w, defs, place, g, dest, "crowded").to), g]


func _of_type(w: World, area: Rect2i, type: String) -> Array:
	return w.structures.filter(func(s): return String(s.type) == type and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))


# --- training -----------------------------------------------------------------------------------

func every_guard_on_the_rota_drills_harder() -> String:
	var w := _world(7, 7, false)
	var pc := w.pc_entity()
	var hid := Places.home_id(w, pc)
	var area := Places.area(w, hid)
	var yard := _raise(w, "training_yard", area)
	if yard.is_empty():
		return "no room at home for a yard"
	w.index_structures(defs)
	Trouble.set_watch(w, defs, hid, 5)
	var fs: Array = Trouble.fighters(w, defs, hid).filter(func(q): return q[1].id != w.pc)
	var n: int = mini(fs.size(), Trouble.watch_count(defs, Places.members(w, hid).size()))
	if fs.size() <= n:
		return "the homestead needs a fighter beyond tonight's %d to show the rota: %s" % [n, fs.map(func(q): return q[1].name)]
	# every one on the rota is a guard (Trouble.hour takes them in turn), not only the best few
	for q in fs:
		if not Training.guard(w, defs, q[1]):
			return "%s is on the watch's rota: a guard" % q[1].name
		var opt := Training.option(w, defs, q[1])
		if String(opt.get("name", "")) != "drill" or float(opt.score) != Training.GUARD_SCORE:
			return "%s's option is to drill at the guard's score: %s" % [q[1].name, opt]
	if Training.guard(w, defs, pc):
		return "never the player"
	# harder: above the lazy's idling and a fighting aim's practice, below every household want
	var lazy_work := 1.0
	for t in defs.config.traits:
		if String(t.id) == "lazy":
			lazy_work = float(t.work)
	var lazy_idle: float = 0.05 + AI.LAZY_IDLE * (1.0 - lazy_work)
	if Training.GUARD_SCORE <= maxf(lazy_idle, Training.AI_SCORE) or Training.GUARD_SCORE >= 0.29:
		return "a guard's drill (%.2f) above the lazy's idling (%.3f) and an aim (%.2f), below the wants (0.29)" % [Training.GUARD_SCORE, lazy_idle, Training.AI_SCORE]
	# in a quiet day in full detail, the second on the rota (tonight's turn is another's) drills
	var g = fs[n][1]
	for st in Places.stores(w, defs, area):
		for s in st.storage.duplicate():
			if "seed" in defs.get_def("items", s.item).get("tags", []):
				var k := int(s.qty)
				Inventory.take(st.storage, s.item, k)
				w.ledger_change(s.item, -k)
		for item in ["dried_meat", "firewood", "water"]:
			Inventory.add(st.storage, item, 200)
			w.ledger_change(item, 200)
	for o in Places.members(w, hid):
		for id in defs.ids("needs"):
			o.needs[id] = 100.0
		for item in ["shield", "spear"]:
			_give(w, o, item, 1)
	pc.pos = Places.beside(w, defs, yard, Vector2i(yard.pos[0], yard.pos[1]) + Vector2i(4, 4))
	Tiers.update(w, defs)
	var minutes := 0
	var goals := {}
	for i in 11 * 60:
		Sim.run(w, defs, 60)
		goals[String(g.ai.get("goal", ""))] = int(goals.get(String(g.ai.get("goal", "")), 0)) + 1
		if g.action != null and String(g.action.get("process", "")) in ["drill_melee", "shoot_at_butts"]:
			minutes += 1
	if minutes < 30:
		return "%s (on the rota, not tonight's) drilled %d minutes in a quiet day; goals %s" % [g.name, minutes, goals]
	print("  %s, second on the rota, drilled %d minutes of a quiet day" % [g.name, minutes])
	# the watch is by night: the guards keep it then, not the yard
	var night := _world(7, 20, false)
	var nhid := Places.home_id(night, night.pc_entity())
	_raise(night, "training_yard", Places.area(night, nhid))
	night.index_structures(defs)
	Trouble.set_watch(night, defs, nhid, 5)
	Sim.run(night, defs, 2 * Clock.HOUR)   # (21:00: tonight's guards are set)
	for e in Places.members(night, nhid):
		if Trouble.on_watch(night, e) and (String(e.ai.get("goal", "")) == "drill" or (e.action != null and String(e.action.get("process", "")) in ["drill_melee", "shoot_at_butts"])):
			return "%s drills on watch at night" % e.name
	return _problems(w)


func a_guard_drills_in_the_day_step() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	_raise(w, "training_yard", area)
	w.index_structures(defs)
	var g = null
	for q in Trouble.fighters(w, defs, "brackenford"):
		if q[1].id != w.pc:
			g = q[1]
	if g == null:
		return "no fighter at Brackenford"
	g.ai.erase("aim")
	g.ai.erase("focus")
	var sk: String = "ranged" if Lazy.l("res://sim/systems/arms.gd").ranged_minded(g) else "melee"
	if sk == "ranged":
		_give(w, g, "sling", 1)
		_raise(w, "archery_butts", area)
	var before := float(g.skills.get(sk, 0.0))
	Chronicle._practise(w, defs, g, 2.0, [], 20, {}, {})
	if float(g.skills.get(sk, 0.0)) != before:
		return "no watch kept: a guard's spare hours aren't drilling"
	Trouble.set_watch(w, defs, "brackenford", 5)
	Chronicle._practise(w, defs, g, 2.0, [], 20, {}, {})
	var gained := float(g.skills.get(sk, 0.0)) - before
	if gained <= 0.0:
		return "with a watch kept, %s's spare hours in the day step go to drilling %s" % [g.name, sk]
	print("  %s drilled %s in the day step: +%.3f in 2 h" % [g.name, sk, gained])
	return ""


func a_yard_musters_the_defence() -> String:
	var w := _world()
	var pid := "brackenford"
	var area := Places.area(w, pid)
	var crowd := _crowd(w, pid, 6)
	for i in crowd.size():
		_give(w, crowd[i], "spear" if i < 4 else "longbow", 1)
	var ds: Array = Trouble.fighters(w, defs, pid)
	var melee := 0
	var ranged := 0
	for q in ds:
		match Training.clash_method(defs, q[1]):
			"melee":
				melee += 1
			"ranged":
				ranged += 1
	if ranged < 2 or melee < 4:
		return "the defenders should be mixed: %d melee, %d ranged" % [melee, ranged]
	var s0 := Trouble.night_strength(w, defs, pid, false, ds)
	var yard := _raise(w, "training_yard", area)
	w.index_structures(defs)
	var s1 := Trouble.night_strength(w, defs, pid, false, ds)
	var butts := _raise(w, "archery_butts", area)
	w.index_structures(defs)
	var s2 := Trouble.night_strength(w, defs, pid, false, ds)
	if yard.is_empty() or butts.is_empty():
		return "no room at Brackenford"
	var m := float(defs.get_def("structures", "training_yard").effects.muster)
	# the yard adds its muster to each melee defender's worth (roused, x walls and the lead: one factor)
	var melee_worth := 0.0
	var all_worth := 0.0
	for q in ds:
		all_worth += float(q[0])
		if Training.clash_method(defs, q[1]) == "melee":
			melee_worth += float(q[0])
	var want1 := s0 * (1.0 + m * melee_worth / all_worth)
	if s1 <= s0 or absf(s1 - want1) > 0.001 * s0:
		return "a yard: %.3f -> %.3f (want %.3f: +%.3f of the melee share %.2f)" % [s0, s1, want1, m, melee_worth / all_worth]
	if s2 <= s1 or absf(s2 - s0 * (1.0 + m)) > 0.001 * s0:
		return "and the butts for the archers: %.3f (want %.3f)" % [s2, s0 * (1.0 + m)]
	if s2 > s0 * 1.3:
		return "modest: %.3f against %.3f" % [s2, s0]
	# a clash held more often: the same raiders, the odds of holding
	var br := s0
	var p0 := s0 * s0 / (s0 * s0 + br * br)
	var p2 := s2 * s2 / (s2 * s2 + br * br)
	print("  strength %.2f -> %.2f (yard) -> %.2f (and butts); against an even band, held %.0f%% -> %.0f%%" % [s0, s1, s2, 100.0 * p0, 100.0 * p2])
	# continuous in who fights how: archers alone get nothing from the yard
	var w2 := _world()
	var c2 := _crowd(w2, pid, 4)
	for e in c2:
		_give(w2, e, "longbow", 1)
	for q in Trouble.fighters(w2, defs, pid):
		for st in q[1].inventory.duplicate():
			var wd: Dictionary = defs.get_def("items", st.item).get("weapon", {})
			if not wd.is_empty() and String(wd.get("kind", "")) == "melee":
				w2.ledger_change(st.item, -int(Inventory.take(q[1].inventory, st.item, int(st.qty)).qty))
		if Training.clash_method(defs, q[1]) != "ranged":
			_give(w2, q[1], "longbow", 1)
	var d2: Array = Trouble.fighters(w2, defs, pid)
	var a0 := Trouble.night_strength(w2, defs, pid, false, d2)
	_raise(w2, "training_yard", Places.area(w2, pid))
	w2.index_structures(defs)
	if absf(Trouble.night_strength(w2, defs, pid, false, d2) - a0) > 1e-6:
		return "a village of archers gains nothing from a yard"
	return _problems(w)


func far_traders_sell_the_longbow() -> String:
	var sellers := []
	for k in defs.config.far.kinds:
		for g in defs.config.far.kinds[k].makes:
			if String(g.item) == "longbow":
				sellers.append(k)
	if not "hunters" in sellers:
		return "hill hunters make longbows: %s" % [sellers]
	var w := _world()
	var pk: Dictionary = Far._pack(w, defs, {"kind": "hunters", "hungry": 0})
	if Inventory.count(pk.stacks, "longbow") < 1:
		return "a hunters' trader sets out with a longbow: %s" % [pk.stacks]
	# priced as crafted goods of its tier: dearer than the bow, short of the handcart (crafting 8)
	var lb := Trade.base_worth(defs, "longbow")
	var bow := Trade.base_worth(defs, "bow")
	var cart := Trade.base_worth(defs, "handcart")
	if not (lb > bow and lb < cart):
		return "the longbow's worth %.1f between the bow's %.1f and the handcart's %.1f" % [lb, bow, cart]
	var p := {"kind": "hunters", "food": 0, "people": 20, "hungry": 0}
	print("  longbow worth %.1f (bow %.1f, handcart %.1f); at home in hill hunters' country %.1f, sold by: %s" % [lb, bow, cart, Far.worth(defs, p, "longbow"), ", ".join(sellers)])
	return ""


# --- exodus -------------------------------------------------------------------------------------

func founders_camp_and_build_their_hut() -> String:
	var r := _founded()
	var w: World = r[0]
	var pid: String = r[1]
	if pid == "":
		return "no founding: %s" % [r[2]]
	var area := Places.area(w, pid)
	var g: Dictionary = r[2]
	if not _of_type(w, area, "hut").is_empty():
		return "no hut stands at the founding: they must build it"
	if not Exodus.founding(w, pid):
		return "the place is a founding"
	var camps := _of_type(w, area, "camp")
	var plans: Array = w.plans.filter(func(pl): return String(pl.type) == "hut" and area.has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1]))))
	if camps.size() != 1 or plans.size() != 1:
		return "a camp and the hut's plan: camps %d, plans %d" % [camps.size(), plans.size()]
	if float(camps[0].get("fuel", 0.0)) <= 0.0:
		return "the camp's fire has a night's fuel"
	if Places.food_at(w, defs, area) <= 0.0:
		return "their share of the food is in the camp"
	for e in g.people:
		if e.bed == null or not Rect2i(Vector2i(int(camps[0].pos[0]), int(camps[0].pos[1])), Vector2i(2, 2)).has_point(e.bed):
			return "%s sleeps in the camp: %s" % [e.name, e.bed]
	if Newcomer.stands_empty(w, defs, pid):
		return "a camp isn't a place standing empty"
	var ev = _events(w, "exodus")[-1]
	print("  %s" % EventText.sentence(ev, w, defs))
	var n := _skip_days(w, 40, func(): return not Exodus.founding(w, pid))
	if Exodus.founding(w, pid):
		return "the hut wasn't built in %d days of the day step (plan %s)" % [n, plans[0]]
	var huts := _of_type(w, area, "hut")
	if huts.size() != 1 or not _of_type(w, area, "camp").is_empty():
		return "the hut stands and the camp is struck: huts %d, camps %d" % [huts.size(), _of_type(w, area, "camp").size()]
	var built := _events(w, "founded_home")
	if built.size() != 1 or String(built[0].data.place) != pid:
		return "the history tells of the hut: %s" % [built]
	if not w.events.any(func(h): return h.kind == "founded_home") or not w.events.any(func(h): return h.kind == "exodus"):
		return "both the founding and the hut are history"
	if Places.food_at(w, defs, area) <= 0.0 and Places.stores(w, defs, area).is_empty():
		return "the camp's bundles went into the hut"
	for e in g.people:
		if e.alive and (e.bed == null or not Rect2i(Vector2i(int(huts[0].pos[0]), int(huts[0].pos[1])), Vector2i(3, 3)).has_point(e.bed)):
			return "%s sleeps in the hut now: %s" % [e.name, e.bed]
	print("  after %d days: %s" % [n, EventText.sentence(built[0], w, defs)])
	# and live (the bubble and the tiers), a founding builds by the same plan: a fresh one, lived an hour
	var why := _problems(w)
	if why != "":
		return why
	var r2 := _founded()
	var w2: World = r2[0]
	var pid2: String = r2[1]
	Sim.run(w2, defs, 6 * Clock.HOUR)
	why = _problems(w2)
	if why != "":
		return "live: " + why
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w2, defs, "check"))), defs)
	if back.world == null or not Exodus.founding(back.world, pid2) or Places.area(back.world, pid2) != Places.area(w2, pid2):
		return "a founding is kept through a save"
	return ""


func a_founding_with_nobody_left_goes_back_to_empty() -> String:
	var r := _founded()
	var w: World = r[0]
	var pid: String = r[1]
	if pid == "":
		return "no founding"
	var area := Places.area(w, pid)
	var plan = w.plans.filter(func(pl): return String(pl.type) == "hut" and area.has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1]))))[0]
	plan.delivered["poles"] = 6   # (brought already: it will be left lying there)
	w.ledger_change("poles", 6)
	var places := w.map.places.size()
	var ledger0: int = int(w.ledger.get("poles", 0))
	for e in r[2].people:
		Lazy.l("res://sim/systems/needs.gd").die(w, defs, e, "cold")
	w.time += Clock.DAY
	Exodus.day(w, defs)
	if not Places.area(w, pid).size == Vector2i.ZERO or w.map.places.size() != places - 1:
		return "the place is off the map"
	if not _of_type(w, area, "camp").is_empty() or w.plans.has(plan):
		return "the camp and the plan are gone"
	var poles := 0
	for s in w.structures:
		if area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and defs.get_def("structures", s.type).get("loose", false):
			poles += Inventory.count(s.storage, "poles")
	if poles != 6 or int(w.ledger.get("poles", 0)) != ledger0:
		return "what was brought lies in a pile there (%d poles; the ledger unchanged)" % poles
	var ev := _events(w, "founding_failed")
	if ev.size() != 1 or String(ev[0].data.why) != "empty":
		return "the history tells of it: %s" % [ev]
	print("  %s" % EventText.sentence(ev[0], w, defs))
	if Newcomer.stands_empty(w, defs, pid):
		return "nobody settles a place that is gone"
	var why := _problems(w)
	if why != "":
		return why
	# a reload doesn't put it back, and the land is free to found on again
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null or back.world.map.places.size() != w.map.places.size():
		return "a reload keeps it gone"
	if Exodus._too_near(w, area, int(defs.config.exodus.site.gap)):
		return "its land is open again"
	return ""


func founders_who_give_up_go_home() -> String:
	var r := _founded()
	var w: World = r[0]
	var pid: String = r[1]
	if pid == "":
		return "no founding"
	var pe = w.entities[int(w.place_ids[pid])]
	pe.ai[Exodus.FOUNDING]["t"] = w.time - (int(defs.config.exodus.give_up_days) - 1) * Clock.DAY
	w.time += Clock.DAY / 2
	Exodus.day(w, defs)
	if not Exodus.founding(w, pid):
		return "not given up before give_up_days"
	w.time += Clock.DAY
	Exodus.day(w, defs)
	if Exodus.founding(w, pid) or Places.area(w, pid).size != Vector2i.ZERO:
		return "given up after %d days without their hut" % int(defs.config.exodus.give_up_days)
	for e in r[2].people:
		if Places.home_id(w, e) != "brackenford":
			return "%s went back to Brackenford: %s" % [e.name, Places.home_id(w, e)]
	var ev := _events(w, "founding_failed")
	if ev.size() != 1 or String(ev[0].data.why) != "gave_up":
		return "the history tells of it: %s" % [ev]
	print("  %s" % EventText.sentence(ev[0], w, defs))
	return _problems(w)


func one_alone_founds_a_village() -> String:
	var r := _founded(false)
	var w: World = r[0]
	var pid: String = r[1]
	var g: Dictionary = r[2]
	if g.is_empty() or (g.people as Array).size() != 1:
		return "a lone adult minded to go is a group of one: %s" % [g]
	if pid == "":
		return "one alone founds a village (found_min %d)" % int(defs.config.exodus.found_min)
	var e = g.people[0]
	var n := _skip_days(w, int(defs.config.exodus.give_up_days), func(): return not Exodus.founding(w, pid))
	if Exodus.founding(w, pid) or not e.alive:
		return "%s alone built the hut within give_up_days (%d days; alive %s)" % [e.name, n, e.alive]
	print("  %s founded %s alone and raised the hut in %d days" % [e.name, Places.label(w, pid), n])
	# and settles a place standing empty alone, as before
	return _problems(w)


func the_ceiling_slows_births_and_arrivals() -> String:
	var c: Dictionary = defs.config.exodus
	var ceiling := int(c.world_ceiling)
	var w := _world()
	var prev := 2.0
	for n in range(0, ceiling * 2):
		var f := Exodus.slow(w, defs, n)
		if f > prev + 1e-9:
			return "the factor never rises with the people: %d -> %.3f" % [n, f]
		prev = f
	if Exodus.slow(w, defs, int(float(c.slow_from) * ceiling)) != 1.0 or absf(Exodus.slow(w, defs, ceiling) - lerpf(1.0, float(c.slow_least), (1.0 - float(c.slow_from)) / (float(c.slow_least_at) - float(c.slow_from)))) > 1e-6:
		return "1 to %.0f%% of the ceiling, straight down after" % (100.0 * float(c.slow_from))
	if absf(Exodus.slow(w, defs, ceiling * 2) - float(c.slow_least)) > 1e-9:
		return "a floor past it, not nothing"
	# births, live (Fellowship.births) and in the day step (Chronicle._births), migrants and
	# settlers: each draw's chance scaled; a crowded world has far fewer
	defs.config.chronicle.offspring_chance_per_year = float(Clock.year_days(defs.config.calendar))   # a day's chance 1, before the slowing
	defs.config.chronicle.migrant_chance_per_year = float(Clock.year_days(defs.config.calendar))
	var lo := _arrivals(5)
	var hi := _arrivals(int(ceiling * 1.3))
	print("  births live / day step / migrants / settlers in 40 days: %s with few alive; %s past the ceiling" % [lo, hi])
	for k in lo:
		if int(lo[k]) < 30:
			return "%s: with the world empty nearly every chance comes (%s)" % [k, lo]
		if float(hi[k]) > 0.3 * float(lo[k]):
			return "%s: past the ceiling far fewer (%s against %s)" % [k, hi, lo]
	return ""


## Births and arrivals in 40 days with the world at `alive` (or as founded, if more): {kind: n}.
func _arrivals(alive: int) -> Dictionary:
	var w := _world(5)
	var pop := Exodus.population(w)
	if alive > pop:
		_crowd(w, "eastmere", alive - pop)
	var place := _place(w, "brackenford")
	var crowd := _crowd(w, "brackenford", 2, 25)
	Social.form(w, "partner", crowd[0].id, crowd[1].id)
	for i in 6:   # beds enough
		_raise(w, "hut", Places.area(w, "brackenford").grow(8))
	_food(w, "brackenford", 4000)
	w.index_structures(defs)
	# 0.80.1: Brackenford's draw at the middle of its range, where 0.78's Culture.settle_mult is 1:
	# a fresh world has no draw until Culture.day first runs (never, here), and no draw halves the
	# migrants (SETTLE_LEAST 0.5: 19 of 40 on 0.79.3). This measures the ceiling's slowing alone.
	var Cul = load("res://sim/systems/culture.gd")
	Cul._st(Cul._pe(w, "brackenford"))["d"] = int(Cul.DRAW_MOST / 2.0)
	var out := {"live": 0, "day": 0, "migrants": 0, "settlers": 0}
	var members: Array = Places.members(w, "brackenford").duplicate()
	# 0.84: a child is born at home (sim/systems/children.gd), takes a bed and spaces the next a year:
	# each day's are taken away again and the spacing forgotten, so each day's chance is measured.
	var Children = load("res://sim/systems/children.gd")
	var clear := func():
		for ch in Children.all(w).duplicate():
			ch.bed = null
			ch.alive = false
		for m in members:
			m.ai.erase("last_child")
	for d in 40:
		var n0: int = Children.count(w)
		Fellowship.births(w, defs)
		out.live += mini(1, Children.count(w) - n0)
		clear.call()
		n0 = Children.count(w)
		Chronicle._births(w, defs, place, members)
		out.day += Children.count(w) - n0
		clear.call()
		var j0 := _events(w, "joined").size()
		Chronicle._migrants(w, defs, place, members, Raids.store_in(w, place.area))
		out.migrants += _events(w, "joined").size() - j0
		for id in w.entity_ids():   # (the newcomer goes again: the village stays as it was)
			var e = w.entities[id]
			if e.kind == "person" and e.alive and not e in members and Places.home_id(w, e) == "brackenford":
				e.alive = false
		w._home_cache = {}
	# settlers: the hermitage standing empty
	var maud = _who(w, "Maud")
	Lazy.l("res://sim/systems/moving.gd").move(w, defs, maud, "eastmere", "people")
	defs.config.chronicle.settle_chance_per_year = float(Clock.year_days(defs.config.calendar))
	for d in 40:
		var s0 := _events(w, "settled").size()
		Chronicle.settlers(w, defs)
		out.settlers += mini(1, _events(w, "settled").size() - s0)
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "person" and e.alive and Places.home_id(w, e) == "hermitage":
				e.alive = false
		w._home_cache = {}
	defs.config.chronicle = chron0.duplicate(true)
	defs.config.chronicle.offspring_chance_per_year = float(Clock.year_days(defs.config.calendar))
	defs.config.chronicle.migrant_chance_per_year = float(Clock.year_days(defs.config.calendar))
	return out


## 0.53 (playtest: "should they keep the camp - yes"): a founding of more than the first hut beds
## keeps its camp past the hut, and strikes it the day another roof beds them all.
func a_big_founding_keeps_its_camp() -> String:
	var r := _founded()
	var w: World = r[0]
	var pid: String = r[1]
	if pid == "":
		return "no founding: %s" % [r[2]]
	var area := Places.area(w, pid)
	var hut_beds := int(defs.get_def("structures", "hut").capacity)
	var more := 0
	for e in Places.members(w, "brackenford").duplicate():
		if Places.members(w, pid).size() > hut_beds:
			break
		if e.id != w.pc and e.alive and Lazy.l("res://sim/systems/kin.gd") != null:
			Exodus.rehome(w, defs, e, pid)
			more += 1
	if Places.members(w, pid).size() <= hut_beds:
		return "couldn't make the founding bigger than a hut: %d" % Places.members(w, pid).size()
	var n := _skip_days(w, 50, func(): return not Exodus.founding(w, pid))
	if Exodus.founding(w, pid):
		return "the hut wasn't built in %d days" % n
	var camps := _of_type(w, area, "camp")
	if camps.size() != 1:
		return "%d people and a hut of %d beds: the camp should stand still (camps %d)" % [Places.members(w, pid).size(), hut_beds, camps.size()]
	var pe = w.entities[int(w.place_ids[pid])]
	if not pe.ai.has(Exodus.CAMP_KEPT):
		return "the kept camp is marked"
	# a second roof: struck the next day
	var hut2 := _raise(w, "hut", area)
	if hut2.is_empty():
		return "no room for a second hut"
	Exodus.camps(w, defs)
	if not _of_type(w, area, "camp").is_empty() or pe.ai.has(Exodus.CAMP_KEPT):
		return "two huts bed them all: the camp is struck"
	return _problems(w)


## 0.53 (playtest: children count towards the world cap): the children raised off the map count.
## (0.84: and the children at home: check_babies084 makes them; the old records still count too.)
func children_count_toward_the_ceiling() -> String:
	var w := _world()
	var c: Dictionary = defs.config.exodus
	var at := int(float(c.slow_from) * float(c.world_ceiling))
	var alive := Exodus.population(w)
	w.pending.clear()
	for i in maxi(0, at - alive + 6):
		w.pending.append({"name": "Child %d" % i, "born": w.time, "parents": [], "home": "brackenford", "arrive": w.time + 999999})
	if Exodus.slow(w, defs) >= 1.0:
		return "with %d alive and %d children growing, past %d, births should slow: %.3f" % [alive, w.pending.size(), at, Exodus.slow(w, defs)]
	w.pending.clear()
	if alive < at and Exodus.slow(w, defs) != 1.0:
		return "with the children gone it's as before"
	return ""


## 0.53 (playtest: "100 days ... make it 1 year"): founders give up after a year (60 days).
func a_founding_is_given_up_after_a_year() -> String:
	if int(defs.config.exodus.give_up_days) != Clock.year_days(defs.config.calendar):
		return "give_up_days %d, a year is %d days" % [int(defs.config.exodus.give_up_days), Clock.year_days(defs.config.calendar)]
	return ""
