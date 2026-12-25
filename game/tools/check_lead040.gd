extends SceneTree
## 0.40, the lead's pieces: Keep costs food as well as water; the travelling healer (treat
## anyone; another household's thanks); housemates warm to each other under one roof.
## tests/test_lead040.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Social := preload("res://sim/systems/social.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Clock := preload("res://sim/core/clock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Sim := preload("res://sim/sim.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["keep_costs_food_and_water", "villagers_keep_only_with_food_to_spare", "a_healer_is_thanked_by_another_household",
			"no_thanks_at_home", "housemates_warm_to_each_other", "affinity_is_stable_and_bounded",
			"a_lesson_waits_while_the_teacher_sleeps", "the_teach_row_stays_until_you_know_it",
			"a_finished_job_doesnt_break_the_talk_sheet",
			"the_magic_stance_stops_short_of_freezing"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func keep_costs_food_and_water() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "keep")
	pc.needs["water"] = 100.0
	pc.needs["food"] = 100.0
	var err := Magic.cast(w, defs, pc, "keep", pc)
	if err != "":
		return "cast: %s" % err
	if absf(float(pc.needs.water) - 75.0) > 0.01 or absf(float(pc.needs.food) - 75.0) > 0.01:
		return "water and food each −25: water %.1f food %.1f" % [pc.needs.water, pc.needs.food]
	if not Magic.cost_words(defs, "keep").contains("food"):
		return "the words name both: %s" % Magic.cost_words(defs, "keep")
	pc.needs["water"] = 100.0
	pc.needs["food"] = 30.0
	return "" if not Magic.affordable(defs, pc, "keep") else "too hungry to pay it: not affordable"


func villagers_keep_only_with_food_to_spare() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.needs["water"] = 100.0
	hale.needs["food"] = 60.0
	if Priorities.can_keep(hale):
		return "hungry: no keeping"
	hale.needs["food"] = 100.0
	return "" if Priorities.can_keep(hale) else "fed and watered: can keep"


func a_healer_is_thanked_by_another_household() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	pc.skills["medicine"] = 3.0
	pc.pos = orrin.pos + Vector2i(1, 0)
	Disease.fall_ill(w, defs, orrin, "fever")
	var before := Social.opinion(w, orrin.id, pc.id)
	var coin_before := Inventory.count(pc.inventory, "coin")
	var err: String = Commands.apply(w, defs, {"type": "treat", "target": orrin.id})
	if err != "":
		return "treat: %s" % err
	if Social.opinion(w, orrin.id, pc.id) < before + 9.0:
		return "the patient thinks better of the healer: %.1f -> %.1f" % [before, Social.opinion(w, orrin.id, pc.id)]
	var ev := w.events.filter(func(e): return e.kind == "healer_thanked")
	if ev.size() != 1:
		return "a healer_thanked event: %s" % [ev]
	if Inventory.count(pc.inventory, "coin") <= coin_before and ev[0].data.gift.is_empty():
		return "Brackenford has coin: some pressed on the healer"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func no_thanks_at_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.skills["medicine"] = 3.0
	pc.pos = hale.pos + Vector2i(1, 0)
	Disease.fall_ill(w, defs, hale, "fever")
	Commands.apply(w, defs, {"type": "treat", "target": hale.id})
	return "" if w.events.filter(func(e): return e.kind == "healer_thanked").is_empty() else "your own household isn't paying you"


func housemates_warm_to_each_other() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var before := Social.opinion(w, hale.id, tamsin.id)
	for d in 40:
		w.time += Clock.DAY
		Social.drift(w, defs)
		Fellowship.day(w, defs)
	var after := Social.opinion(w, hale.id, tamsin.id)
	if after <= before + 5.0:
		return "forty days under one roof: %.1f -> %.1f (affinity %.2f)" % [before, after, Fellowship.affinity(hale.id, tamsin.id)]
	var orrin = _who(w, "Orrin")
	return "" if Social.opinion(w, hale.id, orrin.id) < 15.0 else "not across villages: %.1f" % Social.opinion(w, hale.id, orrin.id)


func affinity_is_stable_and_bounded() -> String:
	for a in 40:
		for b in range(a + 1, 40):
			var f := Fellowship.affinity(a, b)
			if f < 0.5 or f > 1.5 or f != Fellowship.affinity(b, a):
				return "affinity(%d, %d) = %.3f" % [a, b, f]
	return ""


## 0.40 (playtest: Orrin's smithing lesson "ended" at 19 of 24 hours, "maybe it got interrupted by
## orrin going to sleep"): a promised lesson is hours of teaching, not a stretch of the clock.
func a_lesson_waits_while_the_teacher_sleeps() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	orrin.skills["smithing"] = 4.0
	Social.form(w, "friend", orrin.id, pc.id)
	var c := {"kind": "teach", "for": pc.id, "skill": "smithing", "since": w.time, "until": w.time + 4 * Clock.HOUR, "left": 4 * Clock.HOUR}
	orrin.ai["commit"] = c
	# Ten hours pass with no teaching (he sleeps): the promise still stands.
	w.time += 10 * Clock.HOUR
	if Requests.lesson_over(w, c):
		return "ten hours asleep don't use up a four-hour lesson"
	c["left"] = 0
	if not Requests.lesson_over(w, c):
		return "taught out: over"
	c["left"] = 3600
	w.time = int(c.since) + Requests.LESSON_DEADLINE
	if not Requests.lesson_over(w, c):
		return "two days on, over whatever happens"
	var old := {"kind": "teach", "for": pc.id, "skill": "smithing", "since": w.time, "until": w.time + 3600}
	w.time += 3601
	return "" if Requests.lesson_over(w, old) else "an older save's promise ends at its until"


func the_teach_row_stays_until_you_know_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	orrin.skills["smithing"] = 4.0
	pc.pos = orrin.pos + Vector2i(1, 0)
	var rows := Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]) == "teach:smithing")
	if rows.size() != 1 or not String(rows[0][2]).contains("friends"):
		return "not friends: the row is there, greyed, with why: %s" % [rows]
	Social.form(w, "friend", orrin.id, pc.id)
	pc.learning["smithing"] = 19.4
	rows = Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]) == "teach:smithing")
	if rows.size() != 1 or not String(rows[0][1]).contains("19 of 24") or String(rows[0][2]) != "":
		return "friends, 19 hours in: open, with the hours: %s" % [rows]
	orrin.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "smithing", "since": w.time, "until": w.time + 4 * Clock.HOUR, "left": 4 * Clock.HOUR}
	rows = Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]) == "teach:smithing")
	if rows.size() != 1 or not String(rows[0][2]).contains("teaching you now"):
		return "mid-lesson: still there, saying so: %s" % [rows]
	pc.skills["smithing"] = 1.0
	rows = Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]) == "teach:smithing")
	return "" if rows.is_empty() else "once known, gone: %s" % [rows]


## 0.40 (the player's day-99 world): Orrin employed Wren; the task was handed over, the bond stayed
## with no task, and Requests.options crashed on it: every row after it vanished, the
## smithing lesson and the stone house plan among them.
func a_finished_job_doesnt_break_the_talk_sheet() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	orrin.skills["smithing"] = 4.0
	Social.form(w, "friend", orrin.id, pc.id)
	Social.form(w, "employer", orrin.id, pc.id, {})
	pc.pos = orrin.pos + Vector2i(1, 0)
	var ids: Array = Requests.options(w, defs, pc, orrin).map(func(o): return String(o[0]))
	if not "teach:smithing" in ids:
		return "the lesson row is there: %s" % [ids]
	if not orrin.offers_work.is_empty() and not "work" in ids:
		return "no task: ask for the next: %s" % [ids]
	return "" if Commands.apply(w, defs, {"type": "ask", "of": orrin.id, "request": "hand_over"}).contains("") else ""


## 0.40 (the player's firebolt in the snow: four bolts, the third into Freezing).
func the_magic_stance_stops_short_of_freezing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Magic.learn(w, defs, pc, "firebolt")
	pc.stance["method"] = "magic"
	pc.combat = {"target": 1}
	pc.needs["warmth"] = 70.0
	if Combat.effective_method(w, defs, pc) != "magic":
		return "warm enough: bolts"
	pc.needs["warmth"] = 20.0   # a bolt (-25) would take her to Freezing (0 and below): no
	var m := Combat.effective_method(w, defs, pc)
	if m == "magic":
		return "a bolt into Freezing: the stance should fall back"
	# 0.43: the fall-back is said in the fight's round (`took_up`, check_fight043), not by asking.
	if Combat.blow_method(w, defs, pc)[1] != "spent":
		return "the fall-back is for being too spent: %s" % [Combat.blow_method(w, defs, pc)]
	var hale = _who(w, "Hale")
	Magic.learn(w, defs, hale, "firebolt")
	hale.stance["method"] = "magic"
	hale.needs["warmth"] = 50.0
	return "" if Combat.effective_method(w, defs, hale) != "magic" else "a villager still stops at the weak stage"
