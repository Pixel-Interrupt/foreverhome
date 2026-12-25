extends SceneTree
## 0.72's simulation notes. tests/test_sim072.py runs it. Prints PASS/FAIL per scenario, then
## "ALL PASS" or "FAILED n"; `-- --only <name>` runs one.
##  1. A stale ask (playtest: "I got someone asking me for help, but they were already past needing
##     it, and my only option was to decline and lose rep"): an ask for help whose need has passed
##     lapses on the hour, isn't brought by someone who walked over, and if shown has one answer
##     that costs nothing; a live ask still costs a no; offers likewise (sim/systems/asks.gd `stale`,
##     petitions.gd, offers.gd `stale`, repute.gd `arrived`).
##  2. A sliding age penalty (the designer: "yes, sliding age penalty"): past old age, slower blows
##     and fewer HP a year at a time, floored; the old count in the Arena, a home's strength, a sally
##     and a levy, the player too (sim/systems/elders.gd, threat.gd, combat.gd strike_seconds).
##  3. Taking plans apart (playtest: "Give the ability to take apart plans for a SMALL chance of
##     getting the paper back and a ZERO chance of getting the ink back"): by key, the ledger kept;
##     villagers with spare copies they know, short of paper (sim/systems/unmake.gd).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Social := preload("res://sim/systems/social.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Elders := preload("res://sim/systems/elders.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Body := preload("res://sim/systems/body.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Defend := preload("res://sim/systems/defend.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Unmake := preload("res://sim/systems/unmake.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_live_ask_still_costs_a_no", "a_healed_ask_lapses_on_the_hour_for_nothing", "a_stale_ask_shows_one_free_answer",
			"every_kind_of_ask_goes_stale", "an_ask_walked_over_is_not_brought_once_passed", "a_stale_offer_lapses_for_nothing",
			"age_slows_blows_a_year_at_a_time", "age_takes_hp_a_few_years_at_a_time", "elders_count_for_less_not_nothing",
			"elders_fight_in_the_arena_and_go_out", "the_old_still_die_of_old_age_as_before",
			"a_plan_comes_apart_by_its_key", "paper_sometimes_ink_never", "a_plan_on_the_shelf_comes_apart",
			"villagers_take_apart_spare_copies", "villagers_take_apart_in_every_tier", "the_words_say_so"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	Priorities._cache.clear()
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, qty: int, plan := "") -> void:
	Inventory.add(stacks, item, qty, 0.0, 0, Inventory.NO_EN, plan)
	w.ledger_change(item, qty)


func _empty(w: World, stacks: Array, item: String) -> void:
	for st in stacks.duplicate():
		if String(st.item) == item:
			w.ledger_change(item, -int(st.qty))
			stacks.erase(st)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _age(w: World, e, years: float) -> void:
	e.born = w.time - int(years * float(Clock.year_seconds(defs.config.calendar)))


func _year() -> int:
	return Clock.year_seconds(defs.config.calendar)


## Someone of Brackenford sick, and a petition from their household asking the player (as Asks
## would bring it): [petition, sick one, asker].
func _sick_ask(w: World) -> Array:
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	Disease.fall_ill(w, defs, bree, "chill")
	var home := Places.home_id(w, bree)
	var p := {"kind": Asks.KIND, "need": "sick", "from": orrin.id, "nm": orrin.name, "who": bree.id, "place": home, "what": "chill", "deadly": 0, "hours": Asks.HOURS_HEAL}
	return [p, bree, orrin]


func _cure(w: World, e) -> void:
	e.conditions = []


# --- 1. stale asks ------------------------------------------------------------------------------

func a_live_ask_still_costs_a_no() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var r := _sick_ask(w)
	var p: Dictionary = r[0]
	if Asks.stale(w, defs, p) != "":
		return "a sick Bree's ask shouldn't be stale: %s" % Asks.stale(w, defs, p)
	if not Petitions.arrive(w, defs, p):
		return "a live ask should be brought"
	var ids: Array = Petitions.options(w, defs, Petitions.pending(w)).map(func(o): return String(o.id))
	if not "no" in ids or "passed" in ids:
		return "a live ask's answers: %s" % [ids]
	var before := Social.opinion(w, r[2].id, pc.id)
	if Petitions.answer(w, defs, "no") != "":
		return "no should be an answer"
	var after := Social.opinion(w, r[2].id, pc.id)
	if absf(after - (before - Asks.COLD_NO)) > 1e-6:
		return "a no to a live ask costs %.1f (%.1f -> %.1f)" % [Asks.COLD_NO, before, after]
	return _problems(w)


func a_healed_ask_lapses_on_the_hour_for_nothing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var r := _sick_ask(w)
	Petitions.arrive(w, defs, r[0])
	var asker = r[2]
	var home := String(r[0].place)
	var before := {}
	for m in Places.members(w, home):
		before[m.id] = Social.opinion(w, m.id, pc.id)
	_cure(w, r[1])   # she got better before the player answered
	Petitions.hour(w, defs)
	if pc.ai.has("petition"):
		return "the ask should have lapsed on the hour"
	var ev: Dictionary = w.events[-1]
	if String(ev.kind) != "petition_passed" or String(ev.data.get("why", "")).find("past needing it") < 0:
		return "the lapse is said: %s" % [ev]
	for m in Places.members(w, home):
		if absf(Social.opinion(w, m.id, pc.id) - float(before[m.id])) > 1e-6:
			return "%s thinks differently of the player for an ask that passed" % m.name
	if pc.ai.has("let_down"):
		return "nobody was let down"
	# and past its time it stays gone: no lapse-as-refusal later
	w.time += 2 * Clock.DAY
	Petitions.hour(w, defs)
	if absf(Social.opinion(w, asker.id, pc.id) - float(before[asker.id])) > 1e-6:
		return "nothing more is owed later"
	return _problems(w)


func a_stale_ask_shows_one_free_answer() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var r := _sick_ask(w)
	Petitions.arrive(w, defs, r[0])
	_cure(w, r[1])   # passed, and the sheet is opened before the hour's look
	var opts: Array = Petitions.options(w, defs, Petitions.pending(w))
	if opts.size() != 1 or String(opts[0].id) != "passed" or not bool(opts[0].can):
		return "a stale ask's one answer: %s" % [opts]
	if Petitions.stale(w, defs, Petitions.pending(w)) == "":
		return "the sheet can tell it's stale"
	var before := Social.opinion(w, r[2].id, pc.id)
	if Petitions.answer(w, defs, "no") == "":
		return "a costly no isn't on offer once it's passed"
	if Petitions.answer(w, defs, "passed") != "":
		return "All right answers it"
	if absf(Social.opinion(w, r[2].id, pc.id) - before) > 1e-6 or pc.ai.has("petition") or pc.ai.has("let_down"):
		return "nothing owed either way"
	# a no arriving as the need passed (the screen raced the sim) is free too
	var w2 := _world()
	var r2 := _sick_ask(w2)
	Petitions.arrive(w2, defs, r2[0])
	var p2: Dictionary = Petitions.pending(w2)
	_cure(w2, r2[1])
	var b2 := Social.opinion(w2, r2[2].id, w2.pc)
	Asks.answered(w2, defs, p2, "no")
	if absf(Social.opinion(w2, r2[2].id, w2.pc) - b2) > 1e-6 or String(w2.events[-1].data.get("choice", "")) != "passed":
		return "a no on a passed ask is taken as passed: %s" % [w2.events[-1]]
	return _problems(w) + _problems(w2)


func every_kind_of_ask_goes_stale() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	var home := Places.home_id(w, bree)
	# the one in need dead
	var r := _sick_ask(w)
	r[1].alive = false
	if Asks.stale(w, defs, r[0]).find("died") < 0:
		return "the sick one dead: %s" % Asks.stale(w, defs, r[0])
	r[1].alive = true
	# the asker dead
	orrin.alive = false
	if Asks.stale(w, defs, r[0]).find("died") < 0:
		return "the asker dead: %s" % Asks.stale(w, defs, r[0])
	orrin.alive = true
	# hungry, fed
	bree.needs["nutrition"] = 100.0
	var ph := {"kind": Asks.KIND, "need": "hungry", "from": orrin.id, "nm": orrin.name, "who": bree.id, "place": home}
	if Asks.stale(w, defs, ph) == "":
		return "a fed Bree's ask for food is past"
	# short of food, the stores full
	var ps := {"kind": Asks.KIND, "need": "short_food", "from": orrin.id, "nm": orrin.name, "who": -1, "place": home}
	if Places.food_at(w, defs, Places.area(w, home)) > 50.0 and Asks.stale(w, defs, ps) == "":
		return "Brackenford with food in store isn't short: %s" % Asks.stale(w, defs, ps)
	# a quarrel made up, and one with a party dead
	Social.shift(w, orrin.id, bree.id, -200.0)
	Social.shift(w, bree.id, orrin.id, -200.0)
	var pq := {"kind": Asks.KIND, "need": "quarrel", "from": orrin.id, "nm": orrin.name, "a": orrin.id, "b": bree.id, "who": bree.id, "place": home}
	if Asks.stale(w, defs, pq) != "":
		return "a quarrel at -100 stands: %s" % Asks.stale(w, defs, pq)
	Social.shift(w, orrin.id, bree.id, 95.0)   # -5: drifted well past the quarrel's line, both ways
	Social.shift(w, bree.id, orrin.id, 95.0)
	if Asks.stale(w, defs, pq) == "":
		return "a quarrel made up is past"
	# an orphan taken in
	var po := {"kind": Asks.KIND, "need": "orphan", "from": orrin.id, "nm": orrin.name, "child": "Wat", "ck": "Wat|5", "place": home}
	if Asks.stale(w, defs, po) == "":
		return "an orphan nobody waits on is past"
	w.pending.append({"name": "Wat", "born": 5, "parents": [], "home": "eastmere"})
	if Asks.stale(w, defs, po) != "":
		return "an orphan waiting stands: %s" % Asks.stale(w, defs, po)
	w.pending[-1]["foster"] = [orrin.id]
	if Asks.stale(w, defs, po) == "":
		return "an orphan fostered is past"
	w.pending.pop_back()
	return ""


func an_ask_walked_over_is_not_brought_once_passed() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var r := _sick_ask(w)
	var orrin = r[2]
	var c := {"from": w.time, "until": w.time + 6 * Clock.HOUR, "met": false, "seek": r[0]}
	orrin.ai["calling"] = c
	_cure(w, r[1])   # better by the time he gets there
	Repute.arrived(w, defs, orrin, pc, c)
	if pc.ai.has("petition"):
		return "a passed ask shouldn't be brought"
	var so: Dictionary = {}
	for ev in w.events:
		if String(ev.kind) == "sought_out":
			so = ev
	if int(so.get("data", {}).get("passed", 0)) != 1:
		return "the visit says it had passed: %s" % [so]
	# word sent instead (the player away): not brought either
	Repute.gave_up(w, defs, orrin, c)
	if pc.ai.has("petition"):
		return "a passed ask sent as word shouldn't arrive"
	return _problems(w)


func a_stale_offer_lapses_for_nothing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	# an offer of a hand with a plan that has since been built (no such plan now)
	Offers.make(w, defs, hale, {"what": "help_me", "plan": 99999})
	if Offers.stale(w, defs, pc.ai.offer) == "":
		return "an offer of a hand with a plan that's gone is stale"
	var before := Social.opinion(w, hale.id, pc.id)
	if Offers.answer(w, defs, false) != "":
		return "declining answers it"
	if absf(Social.opinion(w, hale.id, pc.id) - before) > 1e-6:
		return "declining a stale offer costs nothing (%.1f -> %.1f)" % [before, Social.opinion(w, hale.id, pc.id)]
	if String(w.events[-1].kind) != "offer_lapsed" or int(w.events[-1].data.get("passed", 0)) != 1:
		return "it lapsed: %s" % [w.events[-1]]
	# on the hour, before its time
	Offers.make(w, defs, hale, {"what": "help_me", "plan": 99999})
	Offers.hour(w, defs)
	if pc.ai.has("offer"):
		return "a stale offer lapses on the hour"
	# a live lesson offer still costs a no
	hale.ai.erase("offered_at")
	Offers.make(w, defs, hale, {"what": "teach", "skill": "medicine"})
	if Offers.stale(w, defs, pc.ai.offer) != "":
		return "a lesson offer stands"
	var b2 := Social.opinion(w, hale.id, pc.id)
	Offers.answer(w, defs, false)
	if absf(Social.opinion(w, hale.id, pc.id) - (b2 - Offers.DECLINE_COST)) > 1e-6:
		return "declining a live offer costs %.1f" % Offers.DECLINE_COST
	return _problems(w)


# --- 2. the sliding age penalty -------------------------------------------------------------------

func age_slows_blows_a_year_at_a_time() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c: Dictionary = defs.config.combat.elders
	var base := Combat.strike_seconds(defs, w)
	var old_at := float(defs.config.chronicle.old_age[0])
	var last := 0
	for years in [30.0, old_at - 1.0, old_at, old_at + 6.0, old_at + 12.0, old_at + 25.0, old_at + 40.0]:
		_age(w, hale, years)
		var s := Combat.strike_seconds(defs, w, false, hale)
		var want := roundi(float(base) * minf(float(c.strike_most), 1.0 + float(c.strike_per_year) * maxf(0.0, years - old_at)))
		if absi(s - want) > 1:
			return "at %d years a blow every %d s, want %d" % [int(years), s, want]
		if s < last:
			return "slower with age, never quicker"
		last = s
	if last != roundi(float(base) * float(c.strike_most)):
		return "the floor: at most %sx (%d)" % [c.strike_most, last]
	# a shot too
	_age(w, hale, old_at + 10.0)
	if Combat.strike_seconds(defs, w, true, hale) <= Combat.strike_seconds(defs, w, true):
		return "an old archer draws slower too"
	# in a real fight: the gap between Hale's blows
	_age(w, hale, old_at + 10.0)
	hale.combat = {"strike_at": 0}
	var wolf_t = _who(w, "Tamsin")
	Combat._blow(w, defs, hale, wolf_t)
	if int(hale.combat.strike_at) - w.time != Combat.strike_seconds(defs, w, false, hale):
		return "a blow waits the elder's time: %d" % (int(hale.combat.strike_at) - w.time)
	return ""


func age_takes_hp_a_few_years_at_a_time() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c: Dictionary = defs.config.combat.elders
	var whole := int(hale.hp_max)
	var old_at := float(defs.config.chronicle.old_age[0])
	var least: int = ceili(float(whole) * float(c.hp_least_share) - 1e-9)
	var seen := []
	for years in [40.0, old_at + 1.0, old_at + float(c.hp_years_a_point), old_at + 2.0 * float(c.hp_years_a_point) + 0.5, old_at + 30.0, old_at + 60.0]:
		_age(w, hale, years)
		hale.hp = hale.hp_max
		Body.day(w, defs)
		var want: int = maxi(least, whole - int(floor(maxf(0.0, years - old_at) / float(c.hp_years_a_point))))
		if int(hale.hp_max) != want or int(hale.hp) > int(hale.hp_max):
			return "at %d years most HP %d (hp %d), want %d" % [int(years), hale.hp_max, hale.hp, want]
		seen.append(int(hale.hp_max))
	if int(hale.ai.get(Elders.KEY, 0)) != whole - int(hale.hp_max):
		return "what age took is kept: %s" % hale.ai.get(Elders.KEY, 0)
	# the player too (Body.day is the day's turn live, in tiers 2 and 3, and in the day step)
	var pc := w.pc_entity()
	var pc_whole := int(pc.hp_max)
	_age(w, pc, old_at + 12.0)
	Body.day(w, defs)
	if int(pc.hp_max) >= pc_whole:
		return "the player ages too (%d of %d)" % [pc.hp_max, pc_whole]
	# undone exactly if they were younger (a check's rewind): nothing lost for good
	_age(w, hale, 30.0)
	Body.day(w, defs)
	if int(hale.hp_max) != whole or hale.ai.has(Elders.KEY):
		return "back to %d, got %d" % [whole, hale.hp_max]
	return _problems(w) if seen.size() > 0 else "no ages tried"


func elders_count_for_less_not_nothing() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var old_at := float(defs.config.chronicle.old_age[0])
	_age(w, hale, 40.0)
	var young := Threat.fighter(w, defs, hale)
	var home := Places.home_id(w, hale)
	var s_young := Threat.strength(w, defs, home)
	var last := young
	for years in [old_at + 1.0, old_at + 6.0, old_at + 15.0, old_at + 30.0]:
		_age(w, hale, years)
		Body.day(w, defs)
		var f := Threat.fighter(w, defs, hale)
		if f <= 0.0:
			return "at %d years Hale should still count (%.2f)" % [int(years), f]
		if f > last + 1e-9:
			return "older is never worth more (%.2f after %.2f)" % [f, last]
		last = f
	if last < young * 0.2 or last > young * 0.35:
		return "at the floors an elder counts about a quarter: %.2f of %.2f" % [last, young]
	_age(w, hale, old_at + 6.0)
	Body.day(w, defs)
	var at66 := Threat.fighter(w, defs, hale) / young
	if at66 < 0.55 or at66 > 0.8:
		return "six years past old age about two-thirds: %.2f" % at66
	if Threat.strength(w, defs, home) <= s_young - young + 1e-9:
		return "the home's strength counts the elder"
	# a child still counts nothing
	var cub = Chronicle._new_adult(w, defs, "Cub", w.time - 8 * _year(), home)
	if Threat.fighter(w, defs, cub) != 0.0:
		return "a child doesn't fight"
	return _problems(w)


func elders_fight_in_the_arena_and_go_out() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var old = Chronicle._new_adult(w, defs, "Dunn", w.time - 66 * _year(), home)
	if not Arena.fighters(w, defs).has(old):
		return "a 66-year-old of the household fights in the Arena"
	old.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	old.tier = 1
	old.action = null
	old.stance = {"intent": "defensive", "method": "melee"}
	var why := Sally.why_not(w, defs, old, pc)
	if why != "":
		return "a 66-year-old comes out with the player: %s" % why
	if not Defend.able(w, defs, old):
		return "a 66-year-old can be sent to a levy"
	# the player old: still fights
	_age(w, pc, 80.0)
	if Threat.fighter(w, defs, pc) <= 0.0 or not Arena.fighters(w, defs).has(pc):
		return "an old player still fights"
	return _problems(w)


func the_old_still_die_of_old_age_as_before() -> String:
	if defs.config.chronicle.old_age != [60, 95]:
		return "old age's span is the data's own: %s" % [defs.config.chronicle.old_age]
	var w := _world()
	var hale = _who(w, "Hale")
	_age(w, hale, 50.0)
	for i in 200:
		if Chronicle._dies_of_old_age(w, defs, hale):
			return "nobody dies of old age at 50"
	return ""


# --- 3. plans taken apart ---------------------------------------------------------------------------

func _a_plan_key(w: World, e) -> String:
	for k in Calligraphy.learnable(defs):
		if Calligraphy.kind_of(String(k)) == "structure":
			return String(k)
	return ""


func _run_until_free(w: World, e, most_minutes := 120) -> void:
	for i in most_minutes * 12:
		if e.action == null:
			return
		Sim.step(w, defs)


func a_plan_comes_apart_by_its_key() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var keys := Calligraphy.learnable(defs).filter(func(k): return Calligraphy.kind_of(String(k)) == "structure")
	if keys.size() < 2:
		return "two plans to tell apart"
	var a := String(keys[0])
	var b := String(keys[1])
	_give(w, pc.inventory, Calligraphy.ITEM, 2, a)
	_give(w, pc.inventory, Calligraphy.ITEM, 1, b)
	var paper0 := Inventory.count(pc.inventory, "paper")
	var ink0 := Inventory.count(pc.inventory, "ink")
	if Commands.apply(w, defs, {"type": "take_apart", "item": Calligraphy.ITEM}) == "":
		return "which plan must be said"
	var err := Commands.apply(w, defs, {"type": "take_apart", "item": Calligraphy.ITEM, "plan": b})
	if err != "":
		return "taking apart a plan: %s" % err
	_run_until_free(w, pc)
	if pc.action != null:
		return "still at it: %s" % [pc.action]
	if Inventory.count_plan(pc.inventory, Calligraphy.ITEM, b) != 0 or Inventory.count_plan(pc.inventory, Calligraphy.ITEM, a) != 2:
		return "only the one asked for goes, one copy: %s" % [pc.inventory.filter(func(s): return String(s.item) == Calligraphy.ITEM)]
	if Inventory.count(pc.inventory, "ink") != ink0:
		return "never the ink"
	var got := Inventory.count(pc.inventory, "paper") - paper0
	var ev: Dictionary = {}
	for e in w.events:
		if String(e.kind) == "took_apart" and String(e.data.get("plan", "")) == b:
			ev = e
	if ev.is_empty() or int(ev.data.got.get("paper", 0)) != got:
		return "the event says what came back: %s (paper %d)" % [ev, got]
	if Commands.apply(w, defs, {"type": "take_apart", "item": Calligraphy.ITEM, "plan": b}) == "":
		return "no copy left of that one"
	return _problems(w)


func paper_sometimes_ink_never() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var key := _a_plan_key(w, pc)
	var n := 600
	_give(w, pc.inventory, Calligraphy.ITEM, n, key)
	var back := {}
	for i in n:
		var got := Unmake.complete_writing(w, defs, pc, Calligraphy.ITEM, key, pc.inventory, pc.inventory)
		for k in got:
			back[k] = int(back.get(k, 0)) + int(got[k])
	var share := float(back.get("paper", 0)) / float(n)
	var want := 0.0
	for p in defs.get_def("items", Calligraphy.ITEM).apart:
		if String(p.item) == "paper":
			want = float(p.chance)
		if String(p.item) == "ink" and float(p.chance) != 0.0:
			return "ink's chance is nought in the data"
	if want <= 0.0 or want > 0.3:
		return "paper's chance is small: %.2f" % want
	if absf(share - want) > 0.05 or back.has("ink"):
		return "paper back %.3f of the time (want %.2f), ink %d" % [share, want, int(back.get("ink", 0))]
	if Inventory.count(pc.inventory, Calligraphy.ITEM) != 0:
		return "all used"
	print("  %d plans apart: %d paper (%.1f%%), %d ink" % [n, int(back.get("paper", 0)), 100.0 * share, int(back.get("ink", 0))])
	return _problems(w)


func a_plan_on_the_shelf_comes_apart() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var key := _a_plan_key(w, pc)
	var home := Places.area(w, Places.home_id(w, pc))
	var st = Places.stores(w, defs, home)[0]
	_give(w, st.storage, Calligraphy.ITEM, 1, key)
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(st.pos[0]), int(st.pos[1])), Vector2i.ONE), Vector2i(int(st.pos[0]), int(st.pos[1])))
	pc.action = null
	var err := Commands.apply(w, defs, {"type": "take_apart", "item": Calligraphy.ITEM, "plan": key})
	if err != "":
		return "from the home store beside: %s" % err
	_run_until_free(w, pc)
	if Inventory.count_plan(st.storage, Calligraphy.ITEM, key) != 0:
		return "the shelf's copy is gone"
	return _problems(w)


## Brackenford holding three copies of a plan Orrin knows, short of paper, with a calligrapher.
func _spare_copies(w: World) -> Array:
	var orrin = _who(w, "Orrin")
	var key := ""
	for k in Calligraphy.learnable(defs):
		if Calligraphy.kind_of(String(k)) != Calligraphy.SPELL and Calligraphy.knows(w, defs, orrin, String(k)):
			key = String(k)
			break
	var home := Places.home_id(w, orrin)
	var stores: Array = Places.stores(w, defs, Places.area(w, home))
	for s in stores:
		_empty(w, s.storage, "paper")
		_empty(w, s.storage, Calligraphy.ITEM)
	for o in Places.members(w, home):
		_empty(w, o.inventory, Calligraphy.ITEM)
	_give(w, stores[0].storage, Calligraphy.ITEM, Unmake.SPARE_KEEP + 1, key)
	orrin.skills[Calligraphy.SKILL] = 3.0
	return [orrin, key, stores[0], home]


func villagers_take_apart_spare_copies() -> String:
	var w := _world()
	var r := _spare_copies(w)
	var orrin = r[0]
	var key: String = r[1]
	if key == "":
		return "nothing Orrin knows to write"
	var st = r[2]
	var home: String = r[3]
	var place := {}
	for p in w.map.places:
		if String(p.id) == home:
			place = p
	var done := Unmake.household_day(w, defs, place, Places.members(w, home))
	if done != Calligraphy.ITEM or Inventory.count_plan(st.storage, Calligraphy.ITEM, key) != Unmake.SPARE_KEEP:
		return "one spare copy taken apart (%s): %d left" % [done, Inventory.count_plan(st.storage, Calligraphy.ITEM, key)]
	# down to SPARE_KEEP: kept (to sell)
	if Unmake.household_day(w, defs, place, Places.members(w, home)) == Calligraphy.ITEM:
		return "the copies kept to sell are kept"
	# paper enough at home: kept
	_give(w, st.storage, Calligraphy.ITEM, 2, key)
	_give(w, st.storage, "paper", Unmake.WANT_BELOW)
	if Unmake.household_day(w, defs, place, Places.members(w, home)) == Calligraphy.ITEM:
		return "with paper enough, plans are worth more whole"
	_empty(w, st.storage, "paper")
	# nobody there writes: no want of paper
	orrin.skills[Calligraphy.SKILL] = 0.0
	for o in Places.members(w, home):
		o.skills[Calligraphy.SKILL] = 0.0
	if Unmake.household_day(w, defs, place, Places.members(w, home)) == Calligraphy.ITEM:
		return "a household that doesn't write has no want of paper"
	# never the player's household
	var w2 := _world()
	var pc := w2.pc_entity()
	var hhome := Places.home_id(w2, pc)
	var hst = Places.stores(w2, defs, Places.area(w2, hhome))[0]
	_empty(w2, hst.storage, "paper")
	var hk := _a_plan_key(w2, pc)
	Calligraphy.learn(w2, defs, pc, hk, "read")
	pc.skills[Calligraphy.SKILL] = 5.0
	_give(w2, hst.storage, Calligraphy.ITEM, 5, hk)
	var hp := {}
	for p in w2.map.places:
		if String(p.id) == hhome:
			hp = p
	if Unmake.household_day(w2, defs, hp, Places.members(w2, hhome)) != "":
		return "the player's household's plans are theirs"
	return _problems(w) + _problems(w2)


func villagers_take_apart_in_every_tier() -> String:
	var w := _world()
	var r := _spare_copies(w)
	var orrin = r[0]
	var key: String = r[1]
	var st = r[2]
	var j := Unmake.job(w, defs, orrin)
	if String(j.get("plan", "")) != key or int(j.get("store", -1)) != int(st.id):
		return "the AI's job: %s" % [j]
	# the hourly tier
	Unmake.act_away(w, defs, orrin, j)
	if Inventory.count_plan(st.storage, Calligraphy.ITEM, key) != Unmake.SPARE_KEEP:
		return "away, one taken apart at once"
	# the bubble: walk to the store, take it apart beside it
	_give(w, st.storage, Calligraphy.ITEM, 1, key)
	orrin.tier = 1
	orrin.action = null
	orrin.combat = {}
	orrin.pos = Places.free_beside(w, Rect2i(Vector2i(int(st.pos[0]), int(st.pos[1])), Vector2i.ONE), Vector2i(int(st.pos[0]), int(st.pos[1])))
	var AI = load("res://sim/systems/ai.gd")
	AI._take_apart(w, defs, orrin, Unmake.job(w, defs, orrin))
	if orrin.action == null or String(orrin.action.type) != "unmake" or String(orrin.action.get("plan", "")) != key:
		return "in the bubble, beside the store, at it: %s" % [orrin.action]
	for i in 12 * 60:
		if orrin.action == null or String(orrin.action.type) != "unmake":
			break
		Unmake.tick(w, defs, orrin)
		w.time += 5
	if Inventory.count_plan(st.storage, Calligraphy.ITEM, key) != Unmake.SPARE_KEEP:
		return "in the bubble, taken from the shelf: %d left" % Inventory.count_plan(st.storage, Calligraphy.ITEM, key)
	return _problems(w)


func the_words_say_so() -> String:
	var cal: String = Help.text("calligraphy", defs)
	if cal == "":
		return "the calligraphy help page (Help.text)"
	if cal.find("Taking a plan apart") < 0 or cal.find("15%") < 0 or cal.find("ink pot never") < 0:
		return "Help says how a plan comes apart: %s" % cal.right(400)
	var fight: String = Help.text("fighting", defs)
	if fight.find("[b]Age[/b]") < 0:
		return "Help says how age tells in a fight"
	var talk: String = Help.text("talking", defs)
	if talk.find("the ask lapses") < 0:
		return "Help says a passed ask lapses"
	return ""
