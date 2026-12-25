extends SceneTree
## 0.50: who needs you (sim/systems/sight.gd) and being asked (sim/systems/asks.gd). The reading
## comes from the world as it stands and grows with what you know (bonds, word, medicine);
## it ranks by urgency x nearness x what you could do, groups by household and keeps the few that
## matter; NPCs choose whom to ask by the same test of ability, the player among them, more often
## as they're thought well of; a yes is a pledge kept by doing it, a no or silence costs regard
## and is remembered if the one who asked dies; quarrels and orphans go to the respected; the
## player's asks are bounded; nothing draws on world.rng with nothing to ask; a save mid-ask goes
## on exactly. tests/test_sight050.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Story := preload("res://sim/systems/story.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const SightText := preload("res://view/sight_text.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")

const EXPORT := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_reading_comes_from_the_world", "notice_grows_with_bonds_word_and_medicine", "ranked_by_urgency_nearness_and_ability",
			"the_same_test_chooses_the_healer", "a_household_can_itself_by_the_same_test", "a_household_that_can_asks_nobody", "the_player_is_asked_and_keeps_their_word",
			"silence_costs_and_a_death_is_remembered", "a_no_goes_to_someone_else", "asked_more_as_standing_grows",
			"asks_to_the_player_are_bounded", "food_goes_from_those_who_can_spare_it", "a_quarrel_is_brought_to_the_respected",
			"an_orphan_is_taken_in", "no_draws_with_nothing_to_ask", "a_save_mid_ask_goes_on_exactly", "a_crowded_world_reads_a_few",
			"the_words_for_it"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


func _sicken(w: World, e, stage := 1, disease := "fever") -> void:
	Disease.fall_ill(w, defs, e, disease)
	for c in e.conditions:
		if c.id == disease:
			c.stage = stage


## The fresh world with the healers' medicine taken away, so only the player could treat.
func _no_healers(w: World) -> void:
	for n in ["Hale", "Maud"]:
		_who(w, n).skills["medicine"] = 0.5   # (taken away entirely, the map gives it back on a load)


func _regard(w: World, a: int, b: int, v: float) -> void:
	w.opinions[Vector2i(a, b)] = v


func _case(cs: Array, k: String, who: int) -> Dictionary:
	for c in cs:
		if String(c.k) == k and int(c.who) == who:
			return c
	return {}


func _at_hour(w: World, h: int) -> void:
	w.time = (w.time / Clock.DAY + 1) * Clock.DAY + h * Clock.HOUR


## Asks.day on successive mornings until the player has an ask (up to `days`).
func _until_asked(w: World, days := 12) -> Dictionary:
	for i in days:
		_at_hour(w, Asks.ASK_HOUR)
		_fresh(w)
		Asks.state(w).asked = {}
		Asks.day(w, defs)
		if w.pc_entity().ai.has("petition"):
			return w.pc_entity().ai.petition
	return {}


## The clock jumps a day at a time here without the sickness running its course: keep every
## case as fresh as it was made (still in its window to treat).
func _fresh(w: World) -> void:
	for e in w.living_people():
		for c in e.conditions:
			c.since = w.time
			c.stage_since = w.time


## Empties a village's larders and its people's food, through the ledger.
func _empty_larders(w: World, place: String) -> void:
	for s in Places.stores(w, defs, Places.area(w, place)):
		for st in s.storage:
			w.ledger_change(st.item, -int(st.qty))
		s.storage.clear()
	for m in Places.members(w, place):
		var keep := []
		for st in m.inventory:
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -int(st.qty))
			else:
				keep.append(st)
		m.inventory = keep


func _run(w: World, hours: int) -> void:
	var pc := w.pc_entity()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		pc.hp = pc.hp_max


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- the reading ------------------------------------------------------------------------------------

func the_reading_comes_from_the_world() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	if not _case(Sight.cases(w, defs, pc), "sick", tamsin.id).is_empty():
		return "nobody is sick yet"
	_sicken(w, tamsin, 0)
	var c := _case(Sight.cases(w, defs, pc), "sick", tamsin.id)
	if c.is_empty():
		return "a sick housemate should show, first signs and all"
	if float(c.can) >= Sight.ABLE:
		return "without medicine or a remedy the player can only keep them company (%s)" % c.how
	pc.skills["medicine"] = 2.0
	c = _case(Sight.cases(w, defs, pc), "sick", tamsin.id)
	if String(c.how) != "treat" or float(c.can) < 1.0 or not c.has("left"):
		return "with medicine 2 the player can treat, and sees how long is left (%s)" % [c]
	pc.skills.erase("medicine")
	tamsin.needs["food"] = 20.0
	var cs := Sight.cases(w, defs, pc)
	if _case(cs, "hungry", tamsin.id).is_empty():
		return "someone weak from hunger should show"
	var bree = _who(w, "Bree")
	_empty_larders(w, "brackenford")
	Social.shift(w, bree.id, pc.id, 30.0)   # Bree would tell you
	cs = Sight.cases(w, defs, pc)
	var short := {}
	for x in cs:
		if String(x.k) == "short_food" and String(x.home) == "brackenford":
			short = x
	if short.is_empty():
		return "an empty larder at a village whose people think well of you should show"
	return ""


func notice_grows_with_bonds_word_and_medicine() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	_regard(w, bree.id, pc.id, 0.0)
	_regard(w, pc.id, bree.id, 0.0)
	_sicken(w, bree, 0)
	if not _case(Sight.cases(w, defs, pc), "sick", bree.id).is_empty():
		return "a stranger's first signs, far off, unknown to you, shouldn't show"
	_regard(w, bree.id, pc.id, 25.0)
	if not _case(Sight.cases(w, defs, pc), "sick", bree.id).is_empty():
		return "someone who thinks well of you, at the first signs, takes a healer's eye to notice"
	pc.skills["medicine"] = 1.0
	if _case(Sight.cases(w, defs, pc), "sick", bree.id).is_empty():
		return "with medicine, the first signs show in anyone you know of"
	_regard(w, bree.id, pc.id, 0.0)
	if not _case(Sight.cases(w, defs, pc), "sick", bree.id).is_empty():
		return "medicine 1 hears of the sick only about %d tiles off: Brackenford is further" % (Sight.HEALER_REACH + Sight.HEALER_REACH_PER)
	pc.skills["medicine"] = 7.0
	var c := _case(Sight.cases(w, defs, pc), "sick", bree.id)
	if c.is_empty():
		return "a good healer hears of the sick at Brackenford"
	if not c.has("grave") or not c.has("left"):
		return "a good healer sees how bad it is and how long is left (%s)" % [c]
	# those at risk before it shows: in contact with a contagious case
	var orrin = _who(w, "Orrin")
	orrin.pos = bree.pos + Vector2i(1, 0)   # (a fresh world is all in the bubble: contact is a couple of tiles)
	orrin.tier = bree.tier
	var cs := Sight.cases(w, defs, pc)
	var risk := _case(cs, "risk", orrin.id)
	pc.skills["medicine"] = 2.0
	if not _case(Sight.cases(w, defs, pc), "risk", orrin.id).is_empty():
		return "below medicine %d, nobody is seen at risk" % int(Sight.MED_RISK)
	if risk.is_empty():
		return "a healer of 7 sees Orrin at risk (a housemate with fever)"
	# word: a news piece about the sick reaches you
	pc.skills.erase("medicine")
	bree.conditions[0].stage = 1
	var heard := {"k": "fell_ill", "p": "brackenford", "t": w.time, "a": bree.id, "nm": bree.name, "s": "fever"}
	Lazy_news().learn(w, pc, heard, orrin.id)
	if _case(Sight.cases(w, defs, pc), "sick", bree.id).is_empty():
		return "news of a sickness lets you know of it"
	return ""


func Lazy_news():
	return load("res://sim/systems/news.gd")


func ranked_by_urgency_nearness_and_ability() -> String:
	var a := {"k": "sick", "who": 1, "home": "x", "u": 1.0, "d": 10, "can": 1.0}
	var b := {"k": "sick", "who": 2, "home": "y", "u": 0.5, "d": 10, "can": 1.0}
	var c := {"k": "sick", "who": 3, "home": "z", "u": 1.0, "d": 150, "can": 1.0}
	var d := {"k": "sick", "who": 4, "home": "q", "u": 1.0, "d": 10, "can": 0.15}
	for x in [a, b, c, d]:
		x["score"] = Sight.score(x)
	if not (float(a.score) > float(b.score) and float(a.score) > float(c.score) and float(a.score) > float(d.score)):
		return "the urgent, near and helpable first (%.2f %.2f %.2f %.2f)" % [a.score, b.score, c.score, d.score]
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 7.0
	var tamsin = _who(w, "Tamsin")
	var bree = _who(w, "Bree")
	_sicken(w, tamsin, 0, "gripe")
	_sicken(w, bree, 2)   # sinking: may die
	var cs := Sight.cases(w, defs, pc)
	if cs.is_empty() or int(cs[0].who) != bree.id:
		return "someone who may die comes before a griping housemate (%s)" % [cs.slice(0, 2)]
	return ""


func the_same_test_chooses_the_healer() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	_sicken(w, bree, 1)
	var c := _case(Sight.cases(w, defs, null), "sick", bree.id)
	for o in w.living_people():
		var listed := false
		for r in Asks.candidates(w, defs, orrin, c):
			if r[0] == o:
				listed = true
		var able: bool = float(Sight.able(w, defs, o, c).can) >= Sight.ABLE and Places.home_id(w, o) != "brackenford" and o != bree
		if listed != able and o.id != w.pc:
			return "%s: asked %s, able %s" % [o.name, listed, able]
	# the household's own care picks its healer by the same rule
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	_sicken(w, tamsin, 0)
	Disease._care(w, defs, w.living_people().filter(func(o): return o.kind == "person" and o.alive))
	if not bool(tamsin.conditions[0].get("treated", false)):
		return "Hale (medicine %.0f, Sight.can_treat %s) treats a housemate as before" % [float(hale.skills.get("medicine", 0)), Sight.can_treat(hale)]
	return ""


## Asks._can_itself (worked out from what the household has between them) gives the very answer
## of asking Sight.able of each other member, over many households and cases.
func a_household_can_itself_by_the_same_test() -> String:
	var checked := 0
	for p_seed in [7, 8, 9]:
		var w := _world(p_seed)
		var n := 0
		for e in w.living_people():
			if e.kind != "person" or e == w.pc_entity():
				continue
			match n % 5:
				0: _sicken(w, e, n % 3)
				1: e.needs["food"] = 10.0
				2: e.needs["water"] = 10.0
				3: e.hp = 1
				4: _sicken(w, e, 0, "gripe")
			n += 1
		_who(w, "Tamsin").skills["medicine"] = 2.0 if p_seed == 8 else 0.0
		for p in w.map.places:
			var members: Array = Sight._members(w, String(p.id))
			if members.is_empty():
				continue
			for c in Sight.household_cases(w, defs, String(p.id), members):
				var brute := false
				for m in members:
					if m.id != int(c.who) and float(Sight.able(w, defs, m, c).can) >= Sight.ABLE:
						brute = true
				if String(c.k) == "short_food":
					brute = false
				var fast: bool = Asks._can_itself(w, defs, members, c)
				checked += 1
				if fast != brute:
					return "%s at %s: the household reckons %s, each of them asked says %s" % [c.k, p.id, fast, brute]
	return "" if checked >= 10 else "only %d cases checked" % checked


func a_household_that_can_asks_nobody() -> String:
	var w := _world()
	var tamsin = _who(w, "Tamsin")
	_sicken(w, tamsin, 1)
	var before := w.events.size()
	for i in 5:
		_at_hour(w, Asks.ASK_HOUR)
		Asks.state(w).asked = {}
		Asks.day(w, defs)
	for i in range(before, w.events.size()):
		if w.events[i].kind == "asked_help" and int(w.events[i].data.get("for", -1)) == tamsin.id:
			return "the homestead has Hale: it asks nobody for Tamsin"
	if w.pc_entity().ai.has("petition"):
		return "nor the player"
	return ""


func the_player_is_asked_and_keeps_their_word() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_no_healers(w)
	pc.skills["medicine"] = 3.0
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	_sicken(w, bree, 1)
	var p := _until_asked(w)
	if p.is_empty():
		return "Brackenford has no healer and the player has medicine: they should be asked"
	if String(p.kind) != "help" or String(p.need) != "sick" or int(p.who) != bree.id:
		return "the ask should be for Bree's sickness (%s)" % [p]
	var opts := Petitions.options(w, defs, p)
	if opts.is_empty() or not bool(opts[0].can) or String(opts[0].id) != "go":
		return "the player can say they'll come (%s)" % [opts]
	var asker: int = int(p.from)
	var r0: float = Social.opinion(w, asker, pc.id)
	if Petitions.answer(w, defs, "go") != "":
		return "the answer should be taken"
	if not pc.ai.has("pledge"):
		return "a yes is a pledge"
	var c := _case(Sight.person_cases(w, defs, bree), "sick", bree.id)
	if not Asks.help(w, defs, pc, c, "treat"):
		return "the player treats Bree"
	Asks.hour(w, defs)
	if pc.ai.has("pledge"):
		return "treating them keeps the pledge"
	if Social.opinion(w, asker, pc.id) < r0 + Asks.WARM_YES + Asks.WARM_KEPT - 0.01:
		return "the asker thinks better of you (%.1f -> %.1f)" % [r0, Social.opinion(w, asker, pc.id)]
	if w.events.filter(func(ev): return ev.kind == "pledge_kept").is_empty():
		return "pledge_kept recorded"
	var _o = orrin
	return _problems(w)


func silence_costs_and_a_death_is_remembered() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_no_healers(w)
	pc.skills["medicine"] = 3.0
	var bree = _who(w, "Bree")
	_sicken(w, bree, 1)
	var p := _until_asked(w)
	if p.is_empty():
		return "no ask came"
	var asker: int = int(p.from)
	var r0: float = Social.opinion(w, asker, pc.id)
	w.time = int(p.until)
	Asks.hour(w, defs)
	if pc.ai.has("petition"):
		return "it should lapse"
	if Social.opinion(w, asker, pc.id) > r0 - Asks.COLD_LAPSE + 0.01:
		return "silence costs regard (%.1f -> %.1f)" % [r0, Social.opinion(w, asker, pc.id)]
	if pc.ai.get("let_down", []).is_empty():
		return "the let-down is remembered"
	var others := Places.members(w, "brackenford").filter(func(m): return m.id != bree.id)
	var before: float = Social.opinion(w, others[0].id, pc.id)
	load("res://sim/systems/needs.gd").die(w, defs, bree, "fever")
	Asks.hour(w, defs)
	if w.events.filter(func(ev): return ev.kind == "let_down_died").is_empty():
		return "her death after you let them down is recorded"
	if Social.opinion(w, others[0].id, pc.id) > before - Asks.LET_DOWN_DIED + 0.01:
		return "the household thinks much less of you (%.1f -> %.1f)" % [before, Social.opinion(w, others[0].id, pc.id)]
	return ""


func a_no_goes_to_someone_else() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_who(w, "Hale").skills["medicine"] = 0.5   # Maud keeps hers
	pc.skills["medicine"] = 6.0
	var maud = _who(w, "Maud")
	var bree = _who(w, "Bree")
	for m in Places.members(w, "brackenford"):
		Social.shift(w, m.id, pc.id, 60.0)   # they'd ask you first
	var p := {}
	for i in 30:   # Maud may be asked first and see to it: then she falls ill again
		if bree.conditions.is_empty() or bool(bree.conditions[0].get("treated", false)):
			bree.conditions.clear()
			_sicken(w, bree, 1)
		p = _until_asked(w, 1)
		if not p.is_empty():
			break
	if p.is_empty():
		return "no ask came"
	var before := w.events.size()
	Petitions.answer(w, defs, "no")
	var asked := false
	for i in range(before, w.events.size()):
		var ev: Dictionary = w.events[i]
		if ev.kind == "asked_help" and int(ev.who[1]) == maud.id:
			asked = true
	if not asked:
		return "after the player's no, they ask Maud"
	return ""


func asked_more_as_standing_grows() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 6.0
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	_sicken(w, bree, 1)
	var c := _case(Sight.cases(w, defs, null), "sick", bree.id)
	var share := func() -> float:
		var tot := 0.0
		var mine := 0.0
		for r in Asks.candidates(w, defs, orrin, c):
			tot += float(r[1])
			if r[0] == pc:
				mine = float(r[1])
		return mine / tot if tot > 0.0 else 0.0
	var s0: float = share.call()
	Social.shift(w, orrin.id, pc.id, 50.0)
	var s1: float = share.call()
	for o in w.living_people():
		if o != pc and o.kind == "person":
			Social.shift(w, o.id, pc.id, 40.0)
	var s2: float = share.call()
	if not (s0 > 0.0 and s1 > s0 and s2 > s1):
		return "the player's share of the asking grows with the asker's regard and with standing (%.2f %.2f %.2f)" % [s0, s1, s2]
	return ""


func asks_to_the_player_are_bounded() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_no_healers(w)
	pc.skills["medicine"] = 6.0
	var sick := ["Bree", "Orrin", "Wynn", "Aldith", "Corbin"]
	var times := []
	var days := 30
	for d in days:
		for n in sick:   # everyone far off sick, every day
			var e = _who(w, n)
			if e.conditions.is_empty():
				_sicken(w, e, 1)
		_at_hour(w, Asks.ASK_HOUR)
		_fresh(w)
		Asks.day(w, defs)
		if pc.ai.has("petition"):
			times.append(w.time)
			Petitions.answer(w, defs, "no")
	var most: int = 1 + int(Asks.PER_DAY * days / Asks.COST_DEADLY)
	if times.size() > most or times.size() < 5:
		return "%d asks in %d days (bounded by %d, and some should come)" % [times.size(), days, most]
	for i in range(1, times.size()):
		if int(times[i]) - int(times[i - 1]) < Asks.REST_HOURS * Clock.HOUR:
			return "two asks within %d hours" % Asks.REST_HOURS
	var npc := w.events.filter(func(ev): return ev.kind == "asked_help").size()
	print("    bounded: %d asks to the player in %d days with five sick every day; %d asks among villagers" % [times.size(), days, npc])
	return ""


func food_goes_from_those_who_can_spare_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_empty_larders(w, "brackenford")
	var c := {}
	for x in Sight.cases(w, defs, null):
		if String(x.k) == "short_food" and String(x.home) == "brackenford":
			c = x
	if c.is_empty():
		return "Brackenford should read short of food"
	var orrin = _who(w, "Orrin")
	for r in Asks.candidates(w, defs, orrin, c):
		if not Sight._home_spare(w, defs, r[0], "nutrition") and Sight._carried(defs, r[0], "nutrition") < 2:
			return "%s has nothing to spare but is asked" % r[0].name
	# the player's home given plenty: a yes sends a parcel store to store, the ledger untouched
	var home := Places.home_id(w, pc)
	var st = Places.stores(w, defs, Places.area(w, home))[0]
	Inventory.add(st.storage, "dried_berries", 200)
	w.ledger_change("dried_berries", 200)
	var want := Asks._parcel_want(w, defs, "brackenford")
	var sent := Asks.send_food(w, defs, pc, "brackenford", want)
	if sent.is_empty() or Places.food_at(w, defs, Places.area(w, "brackenford")) <= 0.0:
		return "food should reach Brackenford's stores"
	return _problems(w)


func a_quarrel_is_brought_to_the_respected() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	for o in w.living_people():   # nobody else they both respect: it comes to the player
		_regard(w, orrin.id, o.id, 0.0)
		_regard(w, bree.id, o.id, 0.0)
	_regard(w, orrin.id, bree.id, -40.0)
	_regard(w, bree.id, orrin.id, -40.0)
	_regard(w, orrin.id, pc.id, 60.0)
	_regard(w, bree.id, pc.id, 60.0)
	var p := {}
	for i in 20:
		_at_hour(w, Asks.ASK_HOUR)
		Asks.state(w).asked = {}
		Asks.day(w, defs)
		if pc.ai.has("petition"):
			p = pc.ai.petition
			break
	if p.is_empty() or String(p.need) != "quarrel":
		return "a quarrel between two who think the world of you should be brought to you"
	Petitions.answer(w, defs, "go")
	w.time += 600
	Social.chatted(w, defs, pc.id, orrin.id)
	Social.chatted(w, defs, pc.id, bree.id)
	var was: float = Social.opinion(w, orrin.id, bree.id)
	Asks.hour(w, defs)
	if pc.ai.has("pledge") or Social.opinion(w, orrin.id, bree.id) < was + Asks.SETTLED - 0.01:
		return "talking with both settles it (%.1f -> %.1f)" % [was, Social.opinion(w, orrin.id, bree.id)]
	return ""


func an_orphan_is_taken_in() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var maud = _who(w, "Maud")
	load("res://sim/systems/needs.gd").die(w, defs, maud, "old age")
	for o in w.living_people():
		if o.kind == "person" and o != pc:
			Social.shift(w, o.id, pc.id, 50.0)   # the player's household the most respected by far
	w.pending.append({"name": "Pip", "born": w.time, "arrive": w.time + 40 * Clock.DAY, "home": "hermitage", "parents": [maud.id]})
	var p := {}
	for i in 30:
		_at_hour(w, Asks.ASK_HOUR)
		Asks.state(w).asked = {}
		Asks.day(w, defs)
		if pc.ai.has("petition"):
			p = pc.ai.petition
			break
		if w.pending[-1].has("foster"):
			break
	var child: Dictionary = w.pending[-1]
	if p.is_empty():
		return "" if child.has("foster") else "an orphan should be taken in by someone, or brought to the player"
	if String(p.need) != "orphan":
		return "the ask should be for the orphan (%s)" % [p]
	Petitions.answer(w, defs, "take")
	if String(child.home) != Places.home_id(w, pc) or not child.foster.has(pc.id):
		return "taken in, the child is raised in the player's household (%s)" % [child]
	w.time = int(child.arrive)
	Chronicle._arrivals(w, defs)
	var grown = _who(w, "Pip")
	if grown == null or Social.opinion(w, grown.id, pc.id) < Asks.FOSTER_WARMTH - 0.01:
		return "grown, they come home fond of who raised them"
	return ""


func no_draws_with_nothing_to_ask() -> String:
	var w := _world()
	_at_hour(w, Asks.ASK_HOUR)
	var st: int = w.rng.state
	Asks.day(w, defs)
	if w.rng.state != st:
		return "nothing to ask: no draw on world.rng"
	return ""


func a_save_mid_ask_goes_on_exactly() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_no_healers(w)
	pc.skills["medicine"] = 3.0
	_sicken(w, _who(w, "Bree"), 1)
	var p := _until_asked(w)
	if p.is_empty():
		return "no ask came"
	Petitions.answer(w, defs, "go")
	pc.ai["let_down"] = [{"who": _who(w, "Orrin").id, "place": "brackenford", "t": w.time, "k": "sick"}]
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		var a := _json(w)
		var b := _json(w2)
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "the save should round-trip exactly (at %d: ...%s... vs ...%s...)" % [i, a.substr(maxi(0, i - 120), 200), b.substr(maxi(0, i - 120), 200)]
	_run(w, 30)
	_run(w2, 30)
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly as the one that wasn't saved"
	return _problems(w2)


func a_crowded_world_reads_a_few() -> String:
	var w: World
	if FileAccess.file_exists(EXPORT):
		var r: Dictionary = Store.read_world_file(EXPORT, defs)
		w = r.world
		w._defs = defs
	else:
		w = _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 8.0
	var n := 0
	for e in w.living_people():
		if e.kind == "person" and e.alive and e != pc and n % 2 == 0:
			_sicken(w, e, n % 3)
		n += 1
	var t0 := Time.get_ticks_usec()
	var cs := Sight.cases(w, defs, pc)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	var all := Sight.cases(w, defs, null)
	var ms_all := (Time.get_ticks_usec() - t0) / 1000.0
	var groups := Sight.top(cs)
	var lines := 0
	for g in groups:
		lines += g.cases.size()
	print("    crowded: %d alive, %d cases known to the player (%d in all), %d households shown in %d lines, %d left out; reading %.1f ms, the world's %.1f ms" % [n, cs.size(), all.size(), groups.size(), lines, Sight.left_out(groups), ms, ms_all])
	if groups.size() > Sight.DEFAULT_MOST or lines > Sight.DEFAULT_MOST * Sight.GROUP_CASES:
		return "the reading keeps a few"
	for g in groups:
		var seen := {}
		for c in g.cases:
			if seen.has(int(c.who)) and int(c.who) >= 0:
				return "one line a person"
			seen[int(c.who)] = true
	if not groups.is_empty() and int(groups[0].cases[0].get("deadly", 0)) == 0:
		for c in cs:
			if int(c.get("deadly", 0)) == 1 and float(c.can) >= Sight.ABLE and int(c.d) <= int(groups[0].cases[0].d):
				return "someone who may die, as near and as helpable, comes first"
	return ""


func the_words_for_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["medicine"] = 7.0
	_sicken(w, _who(w, "Bree"), 2)
	_sicken(w, _who(w, "Tamsin"), 0, "gripe")
	_who(w, "Orrin").needs["food"] = 5.0
	var groups := Sight.top(Sight.cases(w, defs, pc))
	var out := PackedStringArray([SightText.morning(w, defs, pc, groups)])
	for g in groups:
		out.append(SightText.group_head(w, g, pc))
		for c in g.cases:
			out.append(SightText.case_line(w, defs, c))
	for need in ["sick", "hurt", "hungry", "short_food", "quarrel", "orphan"]:
		var p := {"kind": "help", "need": need, "nm": "Orrin", "from": _who(w, "Orrin").id, "who": _who(w, "Bree").id, "place": "brackenford",
				"what": "fever", "a": _who(w, "Orrin").id, "b": _who(w, "Bree").id, "child": "Pip", "want": 100, "until": w.time + 3600}
		out.append(Petitions.words(w, defs, p))
		for o in Petitions.options(w, defs, p):
			out.append(String(o.label) + ": " + String(o.sub))
	out.append(Asks.pledge_words(w, defs, {"kind": "sick", "who": _who(w, "Bree").id, "place": "brackenford", "until": w.time + 7200}))
	for k in ["asked_help", "help_answered", "pledge_kept", "pledge_broken", "pledge_released", "let_down_died", "let_down_lost", "mediated", "fostered", "sent_food"]:
		out.append(EventText.sentence({"kind": k, "who": [pc.id, _who(w, "Bree").id, _who(w, "Orrin").id], "t": w.time, "data": {"k": "sick", "yes": 1, "choice": "no", "place": "brackenford", "child": "Pip", "to": "brackenford", "items": {}}}, w, defs))
	out.append(EventText.petition_arrived(w, {"data": {"kind": "help", "nm": "Orrin", "need": "sick"}}))
	for line in out:
		if line == "" or "%" in line or "<null>" in line:
			return "words: \"%s\"" % line
	var help: String = Help.text("sickness", defs) + Help.text("talking", defs)
	if not "Need you" in help:
		return "Help says where to look"
	if not "Being asked" in Help.text("talking", defs):
		return "Help says how you come to be asked"
	print("    " + "\n    ".join(out.slice(0, 8)))
	return ""
