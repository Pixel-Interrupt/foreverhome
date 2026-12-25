extends SceneTree
## Sickness (Slice 5, piece D): the cold and hungry fall ill more; the fever spreads by
## contact and not across the map; treatment in time cuts a case short and saves; an
## untreated chill kills; one bout of the fever makes you immune; the day step runs it;
## a healer sees to the sick beside them; the treat command reaches sickness; an older
## world loads well. tests/test_disease.py runs it.
##   godot --headless --path game --script res://tools/check_disease.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_cold_and_hungry_fall_ill_more", "the_fever_spreads_by_contact", "treatment_in_time_cuts_it_short",
			"an_untreated_chill_kills", "one_bout_of_the_fever_is_enough", "the_day_step_runs_it",
			"a_healer_sees_to_the_sick_beside_them", "the_treat_command_reaches_sickness", "a_v10_world_loads_well", "an_untreated_fever_often_breaks"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7, people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _need(driver := "", satisfied_by := "") -> String:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if (driver != "" and d.change.driver == driver) or (satisfied_by != "" and d.get("satisfied_by", "") == satisfied_by):
			return id
	return ""


func _ill(w: World, e, disease: String) -> void:
	Disease.fall_ill(w, defs, e, disease)


func _events(w: World, kind: String, who: int) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and ev.who.size() > 0 and int(ev.who[0]) == who)


## Days of exposure rolls for one person, their state held; how many times they fell ill.
func _trials(w: World, e, days: int) -> int:
	var n := 0
	for d in days:
		Disease.day(w, defs)
		if not e.conditions.is_empty():
			n += 1
			e.conditions.clear()
	return n


# --- scenarios ------------------------------------------------------------------------

func the_cold_and_hungry_fall_ill_more() -> String:
	var warm := _world(7, false)
	var cold := _world(7, false)
	var hungry := _world(7, false)
	var warmth := _need("exposure")
	var food := _need("", "nutrition")
	cold.pc_entity().needs[warmth] = 20.0
	hungry.pc_entity().needs[food] = 20.0
	# (0.54: 600 person-days, was 300: the cold's few cases (4+ needed) fell to 3 when cloth054's feral flocks moved the draws)
	var a := _trials(warm, warm.pc_entity(), 600)
	var b := _trials(cold, cold.pc_entity(), 600)
	var c := _trials(hungry, hungry.pc_entity(), 600)
	print("  600 person-days: warm and fed %d, cold %d, hungry %d" % [a, b, c])
	if b < 4 or b <= 2 * a:
		return "the cold should fall ill far more often (warm %d, cold %d)" % [a, b]
	return "" if c > a else "the hungry should fall ill more often (warm %d, hungry %d)" % [a, c]


func the_fever_spreads_by_contact() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var orrin = _who(w, "Orrin")
	tamsin.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos)
	var caught_t := 0
	var caught_o := 0
	for d in 120:   # 0.50: contact is weighed (systems/contagion.gd): a housemate catches it a few times in a season, not most days
		if not Disease.has(hale, "fever"):
			_ill(w, hale, "fever")
		hale.conditions[0]["stage_since"] = w.time  # held in the same stage, always sick
		hale.conditions[0]["treated"] = false   # (0.50: Hale treats himself, and a treated case passes on half as much)
		Disease.day(w, defs)
		if Disease.has(tamsin, "fever"):
			caught_t += 1
			tamsin.conditions.clear()
			tamsin.ai.erase("immune")
		if Disease.has(orrin, "fever"):
			caught_o += 1
	print("  120 days beside the sick: Tamsin caught it %d times; Orrin, in Brackenford, %d" % [caught_t, caught_o])
	if caught_t == 0:
		return "a season and more beside someone with the fever should pass it on"
	return "" if caught_o == 0 else "the fever shouldn't jump to another village"


func treatment_in_time_cuts_it_short() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.pos = Places.free_beside(w, Rect2i(wren.pos, Vector2i.ONE), wren.pos)
	_ill(w, wren, "chill")
	var err := Injuries.treat(w, defs, hale, wren)
	if err != "":
		return "Hale (medicine) should treat a fresh chill: %s" % err
	if not wren.conditions[0].treated or _events(w, "treated", wren.id).is_empty():
		return "the case should be marked treated, and recorded"
	var stage_days: float = defs.get_def("diseases", "chill").stages[0].days
	for d in int(stage_days) + 1:
		w.time += Clock.DAY
		Disease.day(w, defs)
	if not wren.conditions.is_empty() or _events(w, "recovered", wren.id).is_empty():
		return "a treated chill should end with its first stage: %s" % [wren.conditions]
	return "" if wren.alive else "treated, it can't kill"


## Untreated, a chill is about a coin flip: six seeds, some die of it, some pull through.
func an_untreated_chill_kills() -> String:
	# (0.50.1: settlers move into the empty villages of a world founded without people, and the
	# household asks one of them to come and treat her: this case is the untreated one)
	var Asks = load("res://sim/systems/asks.gd")
	Asks.off = true
	var out := _untreated_chill_kills()
	Asks.off = false
	return out


func _untreated_chill_kills() -> String:
	var died := 0
	var lived := 0
	# (0.50.2: twenty-four seeds, not six: at about one death in three, six all pulling through was
	# a 1-in-8 chance whenever the draws moved; and the disease's own day, not a whole world's,
	# so the many seeds cost little)
	for seed in range(7, 31):
		var w := _world(seed, false)
		var wren := w.pc_entity()
		# 0.70: the chill alone: once founding's draws moved, seed 20 caught a fever (a first case,
		# alone at home) on top of it and died of that, so the other sicknesses are held off
		var resist := {}
		for d in defs.ids("diseases"):
			if d != "chill":
				resist[d] = Clock.day(w.time) + 100
		wren.ai["resist"] = resist
		_ill(w, wren, "chill")
		var days := 0
		while wren.alive and not wren.conditions.is_empty() and days < 20:
			w.time += Clock.DAY
			Disease.day(w, defs)
			for n in defs.ids("needs"):
				wren.needs[n] = 100.0
			if wren.alive:
				Needs.tick(w, defs, wren, Clock.DAY)   # (a deadly stage drains her health here, as the hours would)
			days += 1
		if wren.alive:
			if not wren.conditions.is_empty() or _events(w, "recovered", wren.id).is_empty():
				return "alive after the course, Wren should have recovered: %s" % [wren.conditions]
			lived += 1
		else:
			died += 1
			if wren.cause != "chill" or w.obituaries.is_empty() or w.obituaries[-1].cause != "chill":
				return "the cause and the obituary should say the chill, not %s" % wren.cause
			if _events(w, "worsened", wren.id).size() < 2:
				return "the case should have worsened twice on the way"
	print("  %d untreated chills: %d died, %d pulled through; an obituary reads 'of %s'" % [died + lived, died, lived, EventText.died_of(defs, "chill")])
	if died == 0 or lived == 0:
		return "untreated, a chill should kill some and spare some (died %d, lived %d)" % [died, lived]
	return "" if EventText.died_of(defs, "chill") == "a chill" else "died_of should read the disease's label"


func one_bout_of_the_fever_is_enough() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.pos = Places.free_beside(w, Rect2i(wren.pos, Vector2i.ONE), wren.pos)
	_ill(w, wren, "fever")
	Injuries.treat(w, defs, hale, wren)
	for d in 3:
		w.time += Clock.DAY
		Disease.day(w, defs)
	if not wren.conditions.is_empty() or not Disease.immune(wren, "fever"):
		return "after a treated bout Wren should be over it and immune: %s %s" % [wren.conditions, wren.ai.get("immune", [])]
	var caught := 0
	for d in 100:
		if not Disease.has(hale, "fever"):
			_ill(w, hale, "fever")
		hale.conditions[0]["stage_since"] = w.time
		Disease.day(w, defs)
		if Disease.has(wren, "fever"):
			caught += 1
	return "" if caught == 0 else "immune, she shouldn't catch it again (%d)" % caught


func the_day_step_runs_it() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Skip.begin(w, defs)
	_ill(w, hale, "gripe")
	Chronicle.run_days(w, defs, 5)
	if not hale.conditions.is_empty() or _events(w, "recovered", hale.id).is_empty():
		return "the gripe should have run its three days in the day step: %s" % [hale.conditions]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_healer_sees_to_the_sick_beside_them() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	tamsin.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos)
	hale.action = null
	hale.ai["next_think"] = 0
	hale.ai["idle_until"] = 0
	_ill(w, tamsin, "chill")
	Commands.apply(w, defs, {"type": "wait", "hours": 2})
	var t := _events(w, "treated", tamsin.id)
	if t.is_empty() or int(t[0].data.get("by", -1)) != hale.id:
		return "Hale should have seen to Tamsin's chill within two hours (treated: %s, conditions %s)" % [t, tamsin.conditions]
	return ""


func the_treat_command_reaches_sickness() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	wren.skills["medicine"] = 1.0
	tamsin.pos = Places.free_beside(w, Rect2i(wren.pos, Vector2i.ONE), wren.pos)
	_ill(w, tamsin, "gripe")
	var err := Commands.apply(w, defs, {"type": "treat", "target": tamsin.id})
	if err != "":
		return err
	if not tamsin.conditions[0].treated:
		return "the gripe should be treated"
	w.time += 3 * Clock.DAY
	Disease.day(w, defs)
	err = Commands.apply(w, defs, {"type": "treat", "target": tamsin.id})
	return "" if err.contains("no injuries") else "with nothing to treat the command should say so: '%s'" % err


func a_v10_world_loads_well() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v10_magic.json"), defs)
	if r.world == null:
		return r.error
	for id in r.world.entity_ids():
		var e = r.world.entities[id]
		if e.kind == "person" and (not e.conditions.is_empty() or e.owner != -1):
			return "%s should come through well and unowned" % e.name
	return ""  # the map's herd (owned goats and hens) is placed into an old world on load: livestock's business


## 0.39 (playtest: "fever survivable without a healer... make that realistic"): run 400 untreated
## cases through Disease._advance a day at a time; a case still sinking after its
## kills_after_days counts as a death. Nursed (abed, warm, fed): about one in six die;
## neglected (cold, no bed): about a third or more.
func an_untreated_fever_often_breaks() -> String:
	var rates := {}
	for nursed in [true, false]:
		var w := _world(9)
		w._defs = defs
		var e = _who(w, "Hale")
		var died := 0
		var n := 400
		var sink: Dictionary = defs.get_def("diseases", "fever").stages[2]
		var kill_after: float = float(sink.effects.kills_after_days)
		for i in n:
			e.conditions = []
			for k in e.needs:
				e.needs[k] = 100.0
			if not nursed:
				e.needs["warmth"] = 5.0
				e.bed = null
			e.conditions.append({"id": "fever", "stage": 0, "stage_since": w.time, "since": w.time})
			var dead := false
			for d in 20:
				w.time += Clock.DAY
				Disease._advance(w, defs, e)
				if e.conditions.is_empty():
					break
				var c: Dictionary = e.conditions[0]
				if int(c.stage) == 2 and w.time - int(c.stage_since) >= int(kill_after * Clock.DAY):
					dead = true
					break
			if dead:
				died += 1
		rates[nursed] = float(died) / float(n)
	print("  untreated fever deaths: nursed %.0f%%, neglected %.0f%%" % [rates[true] * 100.0, rates[false] * 100.0])
	if rates[true] < 0.08 or rates[true] > 0.28:
		return "nursed, about one in six should die: %.2f" % rates[true]
	if rates[false] < 0.25 or rates[false] > 0.5:
		return "neglected, about a third or more: %.2f" % rates[false]
	return "" if rates[false] > rates[true] else "nursing should help"
