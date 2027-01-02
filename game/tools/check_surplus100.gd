extends SceneTree
## 1.0: villages beyond subsisting (ask `village_surplus`; sim/systems/surplus.gd). A household past
## enough food tapers off its food gathering and laying by (enough_tapers_food_work), all but cheese,
## a trade good, made regardless (cheese_goes_on_regardless), pays from its
## stores for a lesson in a skill the village lacks (a_village_pays_for_a_lesson_it_lacks), plans a
## better house and the station an aim wants (a_station_or_a_better_house_is_planned), and trades its
## surplus food to a neighbour short of it for what it lacks (the_surplus_is_traded_for_what_is_lacked);
## the designer's world (`--playtest <world.json>`) runs with and without it.
##   godot --headless --path game --script res://tools/check_surplus100.gd [-- --only <scenario>] [--playtest <world.json>]
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Surplus := preload("res://sim/systems/surplus.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const AI := preload("res://sim/systems/ai.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Codec := preload("res://sim/save/codec.gd")
const Features := preload("res://sim/core/features.gd")
const EventText := preload("res://view/event_text.gd")
const Social := preload("res://sim/systems/social.gd")
const Args := preload("res://tools/args.gd")

var defs
var failed := 0
var playtest := ""

const SCENARIOS := ["enough_tapers_food_work", "cheese_goes_on_regardless", "a_village_pays_for_a_lesson_it_lacks", "you_pay_for_a_lesson_that_takes_its_time", "a_station_or_a_better_house_is_planned",
		"the_surplus_is_traded_for_what_is_lacked", "the_designers_world"]
const UTC := "2026-01-01T00:00:00Z"


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	for n in SCENARIOS:
		if only != "" and n != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world on the first morning of summer (nothing dries in spring), offers held off.
func _world(s := 7) -> World:
	var w := World.new()
	w.found(defs, s, UTC, true)
	w._defs = defs
	w.time = int(defs.config.calendar.season_days) * Clock.DAY + 6 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _folk(w: World, pid: String) -> Array:
	return Priorities.members(w, pid)


func _per() -> float:
	return Priorities._per_day(defs, "nutrition")


## Every food in `pid`'s stores taken away (through the ledger), then `days` of dried berries a head.
func _set_days(w: World, pid: String, days: float) -> void:
	var stores: Array = Places.stores(w, defs, Places.area(w, pid))
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	for st in stores:
		for x in st.storage.duplicate():
			if float(nut.get(x.item, 0.0)) > 0.0:
				var got := Inventory.take(st.storage, String(x.item), int(x.qty))
				w.ledger_change(String(x.item), -int(got.qty))
	var n: int = ceili(days * _per() * _folk(w, pid).size() / float(nut["dried_berries"]))
	_give(w, stores[0].storage, "dried_berries", n)
	Surplus.forget(w)   # (the hour's reckoning kept: worked out afresh for the stores as they are now)
	Priorities.forget(w)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _problems(w: World, before := 0) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.size() <= before else "invariant problems: %s" % [p]


func _made(w: World, pid: String, kinds: Array, since: int) -> int:
	var ids := {}
	for o in _folk(w, pid):
		ids[o.id] = true
	var n := 0
	for ev in w.events:
		if int(ev.t) < since or ev.kind != "made" or ev.who.is_empty() or not ids.has(int(ev.who[0])):
			continue
		if String(ev.data.get("process", "")) in kinds:
			n += 1
			if OS.has_environment("SURPLUS_DEBUG"):
				print("   made %s by %s at %s tier %d" % [ev.data.process, w.entities[int(ev.who[0])].name, Clock.day(int(ev.t)), w.entities[int(ev.who[0])].tier])
	return n


## A village to try it on: one of the map's places that is not the player's home and has a store and
## people (Brackenford in seed 7).
func _village(w: World, but := "") -> String:
	var pc_home := Places.home_id(w, w.pc_entity())
	for p in w.map.places:
		var pid := String(p.id)
		if pid != pc_home and pid != but and w.place_ids.has(pid) and _folk(w, pid).size() >= 2 and not Places.stores(w, defs, Places.area(w, pid)).is_empty():
			return pid
	return ""


func _drying() -> Array:
	var P = Lazy_preserve()   # (laying by: the rack and the smokehouse, not a meal cooked at the fire)
	return P.recipes(defs).filter(func(r): return String(r.station) != P.COOK).map(func(r): return String(r.pid))


func Lazy_preserve():
	return load("res://sim/systems/preserve.gd")


# --- 1. enough is enough --------------------------------------------------------------------------

## The taper is a smooth function of the days a head (none to 30, all of it from 50, no step between);
## a household at 60 days lays nothing by in the day step and its villagers' food and laying-by
## options fall below idling, where one at 20 days dries its fish and weighs them as before.
## The designer (2026-12-23): "cheese-making should carry on regardless, as production of trade goods".
func cheese_goes_on_regardless() -> String:
	if not Surplus.makes_trade_good(defs, {"pid": "make_cheese"}):
		return "making cheese is tapered like the rest"
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(pid) != "make_cheese" and String(d.get("station", "")) == "drying" and Surplus.makes_trade_good(defs, {"pid": pid}):
			return "%s counts as a trade good" % pid
	var src := FileAccess.get_file_as_string("res://sim/systems/ai.gd") + FileAccess.get_file_as_string("res://sim/systems/chronicle.gd")
	if src.count("makes_trade_good") < 2:
		return "the AI's or the day step's laying by doesn't ask about trade goods"
	return ""


func enough_tapers_food_work() -> String:
	var w := _world()
	var pid := _village(w)
	if pid == "":
		return "no village to try it on"
	var last := -1.0
	var line := []
	var c: Dictionary = defs.config.surplus
	_set_days(w, pid, 1.0)
	var mult: float = float(Surplus.reckon(w, defs, pid).enough) / float(c.enough_days)   # (a lean year ahead, a household that puts by: more is enough)
	var lo: float = float(c.enough_days) * mult
	var hi: float = lo + float(c.taper_days) * mult
	for d in range(10, int(hi) + 15):
		_set_days(w, pid, float(d))
		var r := Surplus.reckon(w, defs, pid)
		var s: float = float(r.s)
		if d % 5 == 0:
			line.append("%d:%.2f" % [d, s])
		if float(d) <= lo and s > 0.0:
			return "no surplus at %d days a head (enough %.1f, s %.3f)" % [d, lo, s]
		if float(d) >= hi + 1.0 and s < 1.0:
			return "the full surplus from %.0f days (at %d, s %.3f)" % [hi, d, s]
		if last >= 0.0 and (s < last or s - last > 0.12):
			return "the taper should rise smoothly, day by day: %.3f then %.3f at %d" % [last, s, d]
		last = s
	print("  (%s: enough is %.1f days a head this year; strength by days a head %s)" % [Places.label(w, pid), lo, " ".join(line)])
	# half way along the taper: food work on about half the hours, and half the day step's rounds
	_set_days(w, pid, (lo + hi) / 2.0)
	var e0 = _folk(w, pid)[0]
	var t_mid := Surplus.taper_of(w, defs, e0)
	var on := 0
	var t_keep: int = w.time
	for h in 240:
		w.time = t_keep + h * Clock.HOUR
		Surplus.forget(w)
		if Surplus.works_at_food(w, defs, e0):
			on += 1
	var rounds := 0
	for d in 40:
		w.time = t_keep + d * Clock.DAY
		Surplus.forget(w)
		rounds += Surplus.rounds_of(w, defs, e0, 6)
	w.time = t_keep
	print("  (half way, taper %.2f: food work on %d of 240 hours; %d of 240 rounds laid by over 40 days)" % [t_mid, on, rounds])
	if absf(float(on) / 240.0 - t_mid) > 0.12 or absf(float(rounds) / 240.0 - t_mid) > 0.12:
		return "half way along, food work should be about the taper's share of the hours and rounds (%.2f): %d, %d of 240" % [t_mid, on, rounds]
	# the day step: fish to dry at 20 days and at 60
	var dried := []
	var full: float = hi + 40.0   # (past the full surplus even after a day's lessons and trades)
	for days in [20.0, full]:
		var w2 := _world()
		_set_days(w2, pid, days)
		var st = Places.stores(w2, defs, Places.area(w2, pid))[0]
		_give(w2, st.storage, "raw_fish", 30)
		_give(w2, st.storage, "berries", 30)
		_give(w2, st.storage, "firewood", 200)
		w2.skipping = true
		var t0: int = w2.time
		Chronicle.run_days(w2, defs, 2, func(d): if OS.has_environment("SURPLUS_DEBUG"): print("   day %d: %s" % [d, Surplus.reckon(w2, defs, pid)]))
		dried.append(_made(w2, pid, _drying(), t0))
		var p := _problems(w2)
		if p != "":
			return p
	print("  (the day step, two days: rounds laid by at 20 days %d, at %.0f days %d)" % [dried[0], full, dried[1]])
	if int(dried[0]) <= 0:
		return "a household at 20 days should lay its fish and berries by in the day step (%s)" % [dried]
	if int(dried[1]) != 0:
		return "a household at %.0f days a head lays nothing more by (%d rounds)" % [full, int(dried[1])]
	# the AI (the bubble and the hourly tier): the options of a villager of the place
	var scores := []
	for days in [20.0, full]:
		var w3 := _world()
		_set_days(w3, pid, days)
		var st3 = Places.stores(w3, defs, Places.area(w3, pid))[0]
		_give(w3, st3.storage, "raw_fish", 30)
		var e = _folk(w3, pid)[0]
		e.ai["share"] = {"i": 2}   # (thought idle: asked to do their share, the food round at SHARE_SCORE)
		var t := AI.think_of(e)
		while not AI.think_step(w3, defs, t):
			pass
		var got := {}
		for o in t.options:
			if String(o.name) in ["gather_food", "preserve", "idle"]:
				got[String(o.name)] = maxf(float(got.get(String(o.name), -1.0)), float(o.score))
		scores.append(got)
	print("  (a villager's options at 20 days %s; at %.0f days %s)" % [scores[0], full, scores[1]])
	for k in ["gather_food", "preserve"]:
		if float(scores[0].get(k, -1.0)) <= float(scores[0].get("idle", 0.0)):
			return "at 20 days %s should be weighed above idling: %s" % [k, scores[0]]
		if float(scores[1].get(k, 0.0)) > 0.0:
			return "at the full surplus %s should count for nothing: %s" % [k, scores[1]]
	return ""


# --- 2. learning what the village lacks -----------------------------------------------------------

## A household past enough, none of it a healer, a healer in another village: over a few days it sends
## one of its own, pays the healer from its stores (food, moved store to store), and the lesson is
## given; at 20 days a head nothing is sent. The live path walks the seeker there.
func a_village_pays_for_a_lesson_it_lacks() -> String:
	var counts := []
	for days in [20.0, 60.0]:
		var w := _world()
		var pid := _village(w)
		for o in _folk(w, pid):
			o.skills.erase("medicine")
			o.learning.erase("medicine")
		var teacher = null
		for o in w.living_people():
			if Places.home_id(w, o) != pid and o.id != w.pc and float(o.skills.get("medicine", 0.0)) >= 1.0:
				teacher = o
		if teacher == null:
			return "no healer elsewhere to learn from"
		_set_days(w, pid, days)
		var food0 := Places.food_at(w, defs, Places.area(w, pid))
		var their0 := Places.food_at(w, defs, Places.area(w, Places.home_id(w, teacher)))
		var before := Invariants.check(w, defs).size()
		var ledger0: Dictionary = w.ledger.duplicate(true)
		w.skipping = true
		for d in 12:
			w.time += Clock.DAY
			Surplus.day(w, defs)
		var evs := w.events.filter(func(ev): return ev.kind == "paid_lesson")
		counts.append(evs.size())
		if days < 30.0:
			continue
		if evs.is_empty():
			return "a household at 60 days with no healer should have paid for a lesson in 12 days (lacks %s)" % [Surplus.lacks(w, defs, pid)]
		var ev = evs[0]
		print("  (" + EventText.told(ev, w, defs) + ")")
		var s = w.entities[int(ev.who[0])]
		if Places.home_id(w, s) != pid:
			return "the student should be of the household"
		if float(s.learning.get("medicine", 0.0)) <= 0.0 and not s.skills.has("medicine"):
			return "the lesson should count toward the skill: %s" % [s.learning]
		var food1 := Places.food_at(w, defs, Places.area(w, pid))
		var their1 := Places.food_at(w, defs, Places.area(w, String(ev.data.to)))
		if ev.data.pay.is_empty() or food1 >= food0 or their1 <= their0:
			return "the pay should move from the household's stores to the teacher's: %s, %.0f -> %.0f, %.0f -> %.0f" % [ev.data.pay, food0, food1, their0, their1]
		if w.ledger != ledger0:
			return "paying makes and loses nothing: the ledger moved"
		var p := _problems(w, before)
		if p != "":
			return p
	print("  (paid lessons in 12 days: at 20 days %d, at 60 days %d)" % counts)
	if int(counts[0]) != 0:
		return "a household at 20 days pays for no lessons (%d)" % int(counts[0])
	# live: the seeker walks there (or is settled at the deadline), and the lesson is had
	var w2 := _world()
	var pid2 := _village(w2)
	for o in _folk(w2, pid2):
		o.skills.erase("medicine")
		o.learning.erase("medicine")
	_set_days(w2, pid2, 60.0)
	var sent = null
	for d in 12:
		Surplus.day(w2, defs)
		for o in _folk(w2, pid2):
			if o.ai.has("seek_lesson"):
				sent = o
		if sent != null:
			break
		w2.time += Clock.DAY
	if sent == null:
		return "live, a seeker should set out"
	print("  (%s of %s sets out, tier %d, %d tiles from the teacher)" % [sent.name, Places.label(w2, pid2), sent.tier,
			int((Vector2(sent.pos) - Vector2(w2.entities[int(sent.ai.seek_lesson.t)].pos)).length())])
	var t1: int = w2.time
	if OS.has_environment("SURPLUS_DEBUG"):
		for h in 24:
			Sim.run(w2, defs, Clock.HOUR)
			var tt = w2.entities.get(int(sent.ai.get("seek_lesson", {}).get("t", -1)))
			print("   %s %s tier %d d %s" % [str(w2.time % Clock.DAY / 3600), sent.ai.get("goal", ""), sent.tier, (Vector2(sent.pos) - Vector2(tt.pos)).length() if tt != null else -1], " ", sent.pos, " ", tt.pos if tt != null else null, " ", tt.tier if tt != null else -1, " pc ", w2.pc_entity().pos)
	Sim.run(w2, defs, 2 * Clock.DAY + Clock.HOUR)
	var had := w2.events.filter(func(ev): return ev.kind == "paid_lesson" and int(ev.t) >= t1)
	if had.is_empty():
		return "the seeker's lesson should be had within two days (still %s)" % [sent.ai.get("seek_lesson", {})]
	if not bool(had[0].data.get("walked", false)):
		return "the seeker should have walked to the teacher, not been settled at the end of their time"
	print("  (had %.1f hours later, beside the teacher)" % [float(int(had[0].t) - t1) / Clock.HOUR])
	return _problems(w2)


## 1.7 (paid_lesson_takes_time, paid_lesson_says): the player pays; nothing is learned on the spot; the teacher teaches them
## for two hours beside them, which count as four; then it says what it came to. And no second one while it lasts.
func you_pay_for_a_lesson_that_takes_its_time() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills.erase("medicine")
	pc.learning.erase("medicine")
	pc.ai["solo_off"] = true
	var t = null
	for o in w.living_people():
		if o.id != pc.id and o.kind == "person" and o.tier == 1 and o.pos != null and not o.ai.has("commit") and not o.ai.has("undead"):
			t = o
			break
	if t == null:
		return "nobody in sight"
	t.skills["medicine"] = 30.0
	for id in t.needs:
		t.needs[id] = 100.0
	t.action = null
	w.time = w.time - w.time % Clock.DAY + 10 * Clock.HOUR
	t.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	_give(w, pc.inventory, "coin", 20)
	var had := Inventory.count(pc.inventory, "coin")
	var Commands = load("res://sim/core/commands.gd")
	var ask := {"type": "ask", "of": t.id, "request": "pay_teach:medicine"}
	var why: String = Commands.apply(w, defs, ask)
	if why != "":
		return "paid for a lesson: %s" % why
	var paid := had - Inventory.count(pc.inventory, "coin")
	var said := String(w.events[-1].data.get("text", ""))
	if paid <= 0 or not str(paid) in said or not "2 hours" in said:
		return "it says what was paid and how long it takes (%d coin): %s" % [paid, said]
	if float(pc.learning.get("medicine", 0.0)) > 0.0:
		return "nothing is learned on the spot: %s" % [pc.learning]
	if Commands.apply(w, defs, ask) == "":
		return "no second lesson while this one lasts"
	Sim.run(w, defs, Clock.HOUR)
	var half := float(pc.learning.get("medicine", 0.0))
	if half < 1.0 or half > 2.6:
		return "an hour in, about two of the four: %.2f" % half
	Sim.run(w, defs, 2 * Clock.HOUR)
	var whole := float(pc.learning.get("medicine", 0.0))
	var over := w.events.filter(func(ev): return ev.kind == "paid_lesson_over")
	if over.size() != 1:
		return "it ends, once: %d" % over.size()
	var came: String = EventText.lesson_came_to(defs, over[0].data)
	print("  (%s / %.1f hours after one, %.1f at the end / %s)" % [said, half, whole, came])
	if whole < 3.0 or whole > 5.5 or not "of 20 hours" in came:
		return "about four hours learned, and it says so: %.2f, %s" % [whole, came]
	return _problems(w)


# --- 3. building up ---------------------------------------------------------------------------------

## A household past enough whose smith-to-be has no forge plans one when someone knows the plan (its
## want, and the day step's plan), sends for the plan when nobody does, and raises a hut to a stone
## house when someone knows how; at 20 days a head, none of it.
func a_station_or_a_better_house_is_planned() -> String:
	# Eastmere (no forge), its smith-to-be, nobody there knowing the forge's plan, a smith of
	# Brackenford who does: at 90 days a head the plan is learned (a paid lesson) and the forge laid
	# out; at 20 days, and at 90 with the feature off, the plan isn't sent for and no forge comes as soon
	var w0 := _world()
	var pid := ""
	for p in w0.map.places:
		var id := String(p.id)
		if id != Places.home_id(w0, w0.pc_entity()) and w0.place_ids.has(id) and _folk(w0, id).size() >= 2 and Places.station_in(w0, defs, Places.area(w0, id), "forge") == null:
			pid = id
			break
	if pid == "":
		return "no village without a forge"
	var row := {}
	for case in [[20.0, false], [90.0, true], [90.0, false]]:
		var w := _world()
		var folk := _folk(w, pid)
		var smith = folk[0]
		smith.ai["aim"] = {"id": "master_craft", "skill": "smithing"}
		smith.skills["smithing"] = 6.0
		smith.skills["construction"] = maxf(float(smith.skills.get("construction", 0.0)), 4.0)   # (enough to lay a forge out)
		for o in folk:
			o.ai["plans"] = o.ai.get("plans", []).filter(func(t): return t != "forge")
		var teacher = null
		for o in w.living_people():
			if o.id != w.pc and Places.home_id(w, o) != pid and Places.station_in(w, defs, Places.area(w, Places.home_id(w, o)), "forge") != null and not o.ai.has("trader"):
				teacher = o
				break
		if teacher == null:
			return "no smith elsewhere"
		teacher.ai["plans"] = teacher.ai.get("plans", []) + ["forge"]
		_set_days(w, pid, float(case[0]))
		var area := Places.area(w, pid)
		if bool(case[1]):
			Features.off["surplus"] = true
		var sw := Surplus.station_want(w, defs, pid, area, folk)
		var before := Invariants.check(w, defs).size()
		w.skipping = true
		var learned := -1
		var laid := -1
		for d in 12:
			Chronicle.run_days(w, defs, 1)
			if learned < 0 and folk.any(func(o): return o.alive and load("res://sim/systems/plans.gd").knows(o, "forge")):
				learned = d + 1
			for pl in w.plans:
				if String(pl.type) == "forge" and area.grow(Places.OUTSKIRTS).has_point(Vector2i(pl.pos[0], pl.pos[1])):
					laid = d + 1
			if laid < 0 and Places.station_in(w, defs, area, "forge") != null:
				laid = d + 1
			if laid >= 0:
				break
		Features.off.erase("surplus")
		var p := _problems(w, before)
		if p != "":
			return p
		var key := "%d%s" % [int(case[0]), " off" if case[1] else ""]
		row[key] = [learned, laid]
		if key == "90":
			var ev = w.events.filter(func(e2): return e2.kind == "paid_lesson" and String(e2.data.k) == "structure:forge")
			if not ev.is_empty():
				print("  (" + EventText.told(ev[0], w, defs) + ")")
			if String(sw.get("plan", "")) != "forge":
				return "past enough with nobody knowing the forge's plan, the plan is what the household lacks: %s" % [sw]
			smith.ai["plans"] = smith.ai.get("plans", []) + ["forge"]
			for pl in w.plans.duplicate():
				if String(pl.type) == "forge":
					w.plans.erase(pl)
			var sw2 := Surplus.station_want(w, defs, pid, area, folk)
			if Places.station_in(w, defs, area, "forge") == null and String(sw2.get("type", "")) != "forge":
				return "past enough the household wants a forge for its smith-to-be once one of them knows how: %s" % [sw2]
		elif not sw.is_empty():
			return "%s: no station wanted: %s" % [key, sw]
	print("  (%s, [the day the forge's plan was learned, the day the forge was laid out], -1 for not in twelve days: %s)" % [Places.label(w0, pid), row])
	if int(row["90"][0]) < 0 or int(row["90"][1]) < 0:
		return "past enough, the plan should be learned and the forge laid out within twelve days: %s" % [row]
	for k in ["20", "90 off"]:   # (without, a forge comes, if at all, by other roads, a trader with the plan to sell or the like: later)
		if (int(row[k][0]) >= 0 and int(row[k][0]) <= int(row["90"][0])) or (int(row[k][1]) >= 0 and int(row[k][1]) <= int(row["90"][1])):
			return "with no surplus, or the feature off, the household doesn't send for the plan, and no forge is laid as soon: %s" % [row]
	# a hut raised to a stone house by a household past enough that knows the plan
	var raised := []
	for days in [20.0, 90.0]:
		var w := _world()
		var vid := _village(w)
		var folk := _folk(w, vid)
		for o in folk:
			o.ai["plans"] = o.ai.get("plans", []) + ["stone_house"]
			o.skills["construction"] = maxf(float(o.skills.get("construction", 0.0)), 10.0)
		var st = Places.stores(w, defs, Places.area(w, vid))[0]
		_give(w, st.storage, "stone", 60)
		_give(w, st.storage, "poles", 20)
		_set_days(w, vid, days)
		# (a household only getting by, as wealth goes: Prosperity's band 1 for the hour, so its
		# riches alone don't raise the hut, and a roof as good as it expects)
		var Prosperity = load("res://sim/systems/prosperity.gd")
		Prosperity.of(w, defs, vid)
		Prosperity._memo[vid]["band"] = 1
		raised.append([Upgrades.want(w, defs, vid, Places.area(w, vid), folk), load("res://sim/systems/comfort.gd").band_of(w, defs, folk[0])])
	print("  (a hut raised, a household getting by (band %d): at 20 days %s, at 90 days %s)" % [raised[0][1], raised[0][0], raised[1][0]])
	if String(raised[1][0].get("type", "")) != "stone_house":
		return "a household past enough that knows the stone house raises a hut: %s" % [raised[1]]
	if not raised[0][0].is_empty():
		return "at 20 days, getting by, no raise: %s" % [raised[0]]
	return ""


# --- 4. trading the surplus -------------------------------------------------------------------------

## A household at 60 days and a neighbour at 5 with coin and iron: food goes one way and coin and
## iron the other, at a worth both sides gain by, store to store (the ledger stands); a neighbour at
## 20 days isn't traded with. Alms still feed a village under 2 days.
func the_surplus_is_traded_for_what_is_lacked() -> String:
	var results := []
	for their in [20.0, 5.0]:
		var w := _world()
		var pid := _village(w)
		var oid := _village(w, pid)
		if oid == "":
			return "no second village"
		for st in Places.stores(w, defs, Places.area(w, pid)):
			var c := Inventory.count(st.storage, "coin")
			if c > 0:
				Inventory.take(st.storage, "coin", c)
				w.ledger_change("coin", -c)
		_set_days(w, pid, 60.0)
		_set_days(w, oid, their)
		var ost = Places.stores(w, defs, Places.area(w, oid))[0]
		_give(w, ost.storage, "coin", 30)
		_give(w, ost.storage, "iron", 6)
		var before := Invariants.check(w, defs).size()
		var r := Surplus.reckon(w, defs, pid)
		var ledger: Dictionary = w.ledger.duplicate(true)
		var made := Surplus.trade_day(w, defs, pid, r)
		results.append(made)
		if their > 10.0:
			continue
		if not made:
			return "a household at 60 days should trade with a neighbour at 5 days holding coin and iron"
		var ev = w.events.filter(func(e2): return e2.kind == "surplus_trade").back()
		print("  (" + EventText.told(ev, w, defs) + ")")
		if ev.data.gave.is_empty() or ev.data.got.is_empty():
			return "both sides should give: %s" % [ev.data]
		var Trade = load("res://sim/systems/trade.gd")
		if w.ledger != ledger:
			return "a trade makes and loses nothing: the ledger moved"
		if float(Surplus.reckon(w, defs, oid).days) <= their:
			return "the neighbour should be better fed"
		var p := _problems(w, before)
		if p != "":
			return p
	if results[0]:
		return "a neighbour at 20 days a head isn't short: no trade"
	# alms as they were: a village under 2 days fed from one with plenty
	var w4 := _world()
	var a := _village(w4)
	var b := _village(w4, a)
	_set_days(w4, a, 60.0)
	_set_days(w4, b, 1.0)
	Kindness.alms(w4, defs)
	if w4.events.filter(func(e3): return e3.kind == "alms").is_empty():
		return "alms should still feed a village under 2 days"
	return ""


# --- the designer's world ---------------------------------------------------------------------------

## The designer's save, ten days of the day step and a live day, with the feature and without (the
## tools-only switch): the villages past enough lay by and gather less, and the surplus goes to
## lessons, plans, and trades; no new invariant problems; the cost of it.
func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var raw = JSON.parse_string(f.get_as_text())
	var res := []
	var past := {}   # place -> its words at the start (the households past enough, never the player's)
	for off in [true, false]:
		var r := Codec.from_dict(raw, defs)
		if r.world == null:
			return "didn't load: %s" % [r.error]
		var w: World = r.world
		w._defs = defs
		var pc_home := Places.home_id(w, w.pc_entity()) if w.pc_entity() != null else ""
		if past.is_empty():
			for p in w.map.places:
				var rr := Surplus.reckon(w, defs, String(p.id), true)
				if String(p.id) != pc_home and not rr.is_empty() and float(rr.s) > 0.0:
					past[String(p.id)] = "%s %.0f days, s %.2f" % [Places.label(w, String(p.id)), float(rr.days), float(rr.s)]
			print("  (past enough: %s)" % [past.values()])
		if off:
			Features.off["surplus"] = true
		else:
			Features.off.erase("surplus")
		var before: Array = Array(Invariants.check(w, defs))
		var t0: int = w.time
		var ms := Time.get_ticks_msec()
		Sim.run(w, defs, Clock.DAY)
		var live_ms := Time.get_ticks_msec() - ms
		w.skipping = true
		ms = Time.get_ticks_msec()
		Chronicle.run_days(w, defs, 10)
		var skip_ms := Time.get_ticks_msec() - ms
		w.skipping = false
		var dry_ids := _drying()
		var dried := 0
		var by_place := {}
		var counts := {}
		for ev in w.events:
			if int(ev.t) < t0:
				continue
			if ev.kind == "made" and String(ev.data.get("process", "")) in dry_ids and not ev.who.is_empty() and past.has(Places.home_id(w, w.entities.get(int(ev.who[0])))):
				dried += 1
				var dh := Places.home_id(w, w.entities.get(int(ev.who[0])))
				by_place[dh] = int(by_place.get(dh, 0)) + 1
			elif ev.kind in ["paid_lesson", "surplus_trade", "built", "planned"]:
				counts[ev.kind] = int(counts.get(ev.kind, 0)) + 1
		var food := 0.0   # (what the households past enough hold at the end, every store at home)
		for pid in past:
			food += Places.food_at(w, defs, Places.area(w, pid))
		var fresh: Array = Array(Invariants.check(w, defs)).filter(func(x): return not x in before)
		print("  (laid by %s, by place: %s)" % ["without" if off else "with", by_place])
		res.append({"dried": dried, "food": food, "counts": counts, "live_ms": live_ms, "skip_ms": skip_ms, "fresh": fresh})
		if not off:
			var shown := 0
			for ev in w.events:
				if int(ev.t) >= t0 and ev.kind in ["paid_lesson", "surplus_trade"] and shown < 6:
					print("    " + EventText.told(ev, w, defs))
					shown += 1
			var ours: Array = fresh.filter(func(x): return not x in res[0].fresh)   # (what the same days bring without the feature is the world's own)
			if not res[0].fresh.is_empty():
				print("  (the same days without it bring: %s)" % [res[0].fresh])
			if not ours.is_empty():
				Features.off.erase("surplus")
				return "new invariant problems: %s" % [ours]
			var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
			if r2.world == null:
				return "didn't round-trip"
			# the cost: a household's reckoning worked out (once a game hour a household, then kept),
			# a kept one (each food or laying-by score, each member's day in the day step and tier 3),
			# and the day's lessons and trades
			var homes := []
			for p in w.map.places:
				if w.place_ids.has(String(p.id)) and not Priorities.members(w, String(p.id)).is_empty():
					homes.append(String(p.id))
			var us := Time.get_ticks_usec()
			for pid in homes:
				Surplus.reckon(w, defs, pid, true)
			var worked := float(Time.get_ticks_usec() - us) / maxf(1.0, float(homes.size()))
			var folk := w.living_people().filter(func(o): return o.kind == "person" and Places.home_id(w, o) != "")
			for o in folk:
				Surplus.taper_of(w, defs, o)
			us = Time.get_ticks_usec()
			for o in folk:
				Surplus.taper_of(w, defs, o)
			var kept := float(Time.get_ticks_usec() - us) / maxf(1.0, float(folk.size()))
			us = Time.get_ticks_usec()
			Surplus.day(w, defs)
			var day_ms := float(Time.get_ticks_usec() - us) / 1000.0
			print("  (cost on this world: a household reckoned %.0f us (%d households), kept %.1f us a call (%d people), the day's lessons and trades %.1f ms)" % [worked, homes.size(), kept, folk.size(), day_ms])
	Features.off.erase("surplus")
	print("  (a live day and ten skipped, the households past enough: without, laid-by rounds %d, food at the end %.0f, %s, %d + %d ms; with, %d, %.0f, %s, %d + %d ms)" % [
			res[0].dried, res[0].food, res[0].counts, res[0].live_ms, res[0].skip_ms, res[1].dried, res[1].food, res[1].counts, res[1].live_ms, res[1].skip_ms])
	var used := int(res[1].counts.get("paid_lesson", 0)) + int(res[1].counts.get("surplus_trade", 0))
	if past.is_empty():   # (1.3: a world with nobody past enough has no surplus to put to use: the rest above still holds)
		print("  (nobody here has more than enough: nothing to put to use)")
		return ""
	if int(res[1].dried) >= int(res[0].dried) and used == 0:
		return "the surplus should go to some use: less laid by, a lesson, or a trade"
	if used == 0 and int(res[1].counts.get("planned", 0)) + int(res[1].counts.get("built", 0)) <= int(res[0].counts.get("planned", 0)) + int(res[0].counts.get("built", 0)):
		return "the surplus should go to something: a lesson, a trade, or building"
	return ""
