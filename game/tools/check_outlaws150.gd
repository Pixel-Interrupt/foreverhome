extends "res://tools/check_char130.gd"
## 1.5 (banditry_drivers; the designer: "make banditry a 1.5 ask. Greed, Outcasts, Rumours, Jealousy - actual
## very prosperous neighbours who don't share"): systems/outlaws.gd. tests/test_outlaws150.py runs it.
##   godot --headless --path game --script res://tools/check_outlaws150.gd [-- --only name]

const Outlaws := preload("res://sim/systems/outlaws.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Traits := preload("res://sim/systems/traits.gd")
const News := preload("res://sim/systems/news.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Forays := preload("res://sim/systems/forays.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Far := preload("res://sim/systems/far.gd")
const A := "brackenford"
const MINE := ["riches_are_known_by_word_of_mouth", "greed_is_by_nature", "the_greedy_and_little_esteemed_take_to_the_road", "never_alone",
		"the_content_and_the_bound_stay", "an_outcast_goes_to_the_band", "a_fed_band_goes_for_the_rich_and_unguarded", "a_stingy_rich_neighbour_is_resented",
		"sharing_ends_it", "a_jealous_village_raids_sooner", "a_new_trait_changes_nobody_elses",
		"word_goes_home_with_the_traders", "the_far_greedy_come_for_it", "a_band_keeps_warm_at_its_own_camp"]

var rich := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in MINE:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A world with one village grown very rich (`rich`, the nearest to Brackenford), and Brackenford's folk free
## of ties, in tier 2, thinking themselves little esteemed.
func _uneven() -> World:
	var w := _world()
	var at := Vector2(Places.area(w, A).get_center())
	var d := INF
	for p in w.map.places:
		var pid := String(p.id)
		if pid == A or Places.members(w, pid).is_empty() or w.homestead == int(w.place_ids.get(pid, -2)):
			continue
		var dd := Vector2(Places.area(w, pid).get_center()).distance_to(at)
		if dd < d:
			d = dd
			rich = pid
	var st = Places.stores(w, defs, Places.area(w, rich))[0]
	_give(w, st.storage, "iron_sword" if defs.has("items", "iron_sword") else "axe", 400)
	_give(w, st.storage, "barley", 400)
	for i in 5:
		var e = Chronicle._new_adult(w, defs, "Settler %d" % i, w.time - 25 * Clock.year_seconds(defs.config.calendar), A)
		e.tier = 2
		e.action = null
	_fresh(w)
	return w


func _fresh(w: World) -> void:
	Prosperity._memo = {}
	Prosperity._memo_hour = -1


func _tell(w: World, people: Array) -> void:
	for e in people:
		News.learn(w, e, {"k": "ways", "p": rich, "s": "", "t": w.time, "n": 0, "m": 5, "b": 4})


func _loose(w: World, e, tr: Array) -> void:
	e.tier = 2
	e.ai["traits"] = tr
	e.needs["esteem"] = 5.0
	e.needs["belonging"] = 10.0
	for t in ["partner", "parent"]:
		for b in Social.bonds_of(w, e.id, t):
			w.bonds.erase(b)
	w.touch_bonds()


func riches_are_known_by_word_of_mouth() -> String:
	var w := _uneven()
	var folk := Places.members(w, A)
	for e in folk:
		e.ai["news"] = []
	if Outlaws.riches(w, defs, rich) < 0.9:
		return "setup: %s is rich: %.2f" % [rich, Outlaws.riches(w, defs, rich)]
	if Outlaws.heard(w, defs, folk, rich) != 0.0:
		return "nobody has heard yet"
	_tell(w, [folk[0]])
	if Outlaws.heard(w, defs, folk, rich) < 0.9 or Outlaws.heard(w, defs, [folk[1]], rich) != 0.0:
		return "the one who has heard knows it"
	w.skipping = true
	var r := Outlaws.heard(w, defs, [folk[1]], rich)
	w.skipping = false
	return "" if r >= 0.9 else "a skip has no news: known"


func greed_is_by_nature() -> String:
	var w := _world()
	var e = Places.members(w, A)[0]
	var got := []
	for tr in [["greedy", "bold"], ["ambitious", "curious"], ["steady", "curious"], ["caring", "timid"]]:
		e.ai["traits"] = tr
		got.append(Outlaws.greed(defs, e))
	return "" if got[0] > got[1] and got[1] > got[2] and got[2] > got[3] and got[3] == 0.0 else "greedy most, caring none: %s" % [got]


func the_greedy_and_little_esteemed_take_to_the_road() -> String:
	var w := _uneven()
	var folk := Places.members(w, A)
	for e in folk:
		_loose(w, e, ["greedy", "bold"])
	_tell(w, folk)
	var n0 := folk.size()
	for d in 60:
		w.time += Clock.DAY
		_tell(w, Places.members(w, A))
		_fresh(w)
		Outlaws.day(w, defs)
		Groups._wanderers(w, defs)
	var left := _events(w, "took_road")
	var bands := _events(w, "band_formed")
	print("   of %d greedy folk, %d took to the road in 60 days, and formed %d band%s" % [n0, left.size(), bands.size(), "" if bands.size() == 1 else "s"])
	if left.is_empty() or bands.is_empty():
		return "they go, and band together: %d, %d" % [left.size(), bands.size()]
	return "" if Places.members(w, A).size() >= Outlaws.STAY_LEAST else "a village is never emptied: %d" % Places.members(w, A).size()


func never_alone() -> String:
	var w := _uneven()
	var folk := Places.members(w, A)
	for p in w.map.places:
		for e in Places.members(w, String(p.id)):
			e.ai["traits"] = ["caring", "timid"]
	_loose(w, folk[1], ["greedy", "bold"])
	for d in 60:
		w.time += Clock.DAY
		_tell(w, folk)
		_fresh(w)
		Outlaws.day(w, defs)
	return "" if _events(w, "took_road").is_empty() else "one alone, with no band in reach, stays"


func the_content_and_the_bound_stay() -> String:
	var w := _uneven()
	var e = Places.members(w, A)[1]
	_loose(w, e, ["greedy", "bold"])
	var p := Outlaws.road_chance(w, defs, e, 1.0)
	e.needs["esteem"] = 90.0
	e.needs["belonging"] = 90.0
	var q := Outlaws.road_chance(w, defs, e, 1.0)
	print("   a week's chance: little thought of %.2f, well thought of %.2f, and none with nobody richer: %.2f" % [p, q, Outlaws.road_chance(w, defs, e, 0.2)])
	if p < 0.2 or q > p * 0.3 or Outlaws.road_chance(w, defs, e, 0.2) != 0.0:
		return "esteem and belonging hold people"
	var pc = w.pc_entity()
	return "" if not Outlaws._free(w, defs, pc, Places.home_id(w, pc)) else "never the player"


func _band(w: World, n: int, tr: Array) -> Variant:
	var folk := Places.members(w, A)
	var party := folk.slice(1, 1 + n)
	for e in party:
		_loose(w, e, tr)
		Groups.leave(w, e, A)
	if not Groups.found_band(w, defs, party):
		return null
	return Groups.groups(w)[-1]


## A band that breaks up and begins again a few tiles off sleeps in the new camp's shelter, not the old one's,
## its fire long out; and a pack full of food doesn't stop its fire being fed (two froze with 254 hazelnuts each).
func a_band_keeps_warm_at_its_own_camp() -> String:
	var w := _uneven()
	var g = _band(w, 2, ["bold", "ambitious"])
	if g == null:
		return "setup: a band"
	var party: Array = Groups.members(w, g)
	Groups.disband(w, defs, g, "down to one")
	if not Groups.found_band(w, defs, party):
		return "setup: the band again"
	var g2 = Groups.groups(w)[-1]
	var camp := Groups.camp_rect(g2)
	for e in party:
		if e.bed == null or not camp.has_point(e.bed):
			return "%s is bedded at %s, the camp is %s" % [e.name, e.bed, camp]
		var n: int = Inventory.room_for(defs, e, "hazelnuts")
		Inventory.add(e.inventory, "hazelnuts", n)
		w.ledger_change("hazelnuts", n)
	var fire = Groups.camp_fire(w, g2)
	fire.fuel = 0.0
	w.index_structures(defs)
	Groups._band_day(w, defs, g2, Groups.kind_of(defs, g2))
	print("  packs full of hazelnuts, the fire out at dawn: %.1f of fuel in it by night" % float(fire.fuel))
	if float(fire.fuel) <= 0.0:
		return "the fire is fed though their packs are full"
	return "" if party.all(func(e): return camp.has_point(e.pos)) else "they sleep at the camp"


func an_outcast_goes_to_the_band() -> String:
	var w := _uneven()
	var folk := Places.members(w, A)
	var e = folk[-1]
	_loose(w, e, ["greedy", "bold"])
	if Outlaws.takes_road(w, defs, e, A):
		return "no band in reach: to another village as ever"
	if _band(w, 2, ["bold", "ambitious"]) == null:
		return "setup: a band"
	var p := Outlaws.outcast_chance(w, defs, e, A)
	e.ai["traits"] = ["caring", "timid"]
	var q := Outlaws.outcast_chance(w, defs, e, A)
	e.ai["traits"] = ["greedy", "bold"]
	if p < 0.5 or q > 0.5 * p:
		return "the greedy likelier than the caring: %.2f, %.2f" % [p, q]
	var went := 0
	for d in 40:
		w.time += Clock.DAY
		went += 1 if Outlaws.takes_road(w, defs, e, A) else 0
	return "" if absf(went / 40.0 - p) < 0.25 else "as often as its chance: %d of 40 for %.2f" % [went, p]


func a_fed_band_goes_for_the_rich_and_unguarded() -> String:
	var w := _uneven()
	var g = _band(w, 3, ["greedy", "bold"])
	if g == null:
		return "setup: a band"
	var people: Array = Groups.members(w, g)
	if people.size() < 3:
		return "setup: a band of three: %d" % people.size()
	for e in people:
		Inventory.add(e.inventory, "iron_spear" if defs.has("items", "iron_spear") else "spear", 1)
		w.ledger_change("iron_spear" if defs.has("items", "iron_spear") else "spear", 1)
	var places: Array = w.map.places.map(func(p): return String(p.id)).filter(func(p): return not Places.members(w, p).is_empty())
	for e in people:
		e.ai["news"] = []
	if not Outlaws.mark(w, defs, Vector2(g.pos), people, places).is_empty():
		return "nothing heard, nobody to go for"
	_tell(w, people)
	var m := Outlaws.mark(w, defs, Vector2(g.pos), people, places)
	if String(m.get("place", "")) != rich:
		return "word of riches picks the mark: %s" % m
	for d in Outlaws.RAID_EVERY * 12:
		w.time += Clock.DAY
		_tell(w, people)
		Outlaws._band_raid(w, defs, places)
		if g.ai.has("grudge_place"):
			print("   a fed band of %d turned on %s after %d days (worth %.2f)" % [people.size(), rich, d + 1, m.v])
			return "" if String(g.ai.grudge_place) == rich else "on the rich one: %s" % g.ai.grudge_place
	return "never went, worth %.3f, greed %.2f" % [m.v, Outlaws.greed(defs, Groups.leader(w, g))]


func _head(w: World, pid: String):
	return load("res://sim/systems/trouble.gd").decider(w, defs, pid)


func a_stingy_rich_neighbour_is_resented() -> String:
	var w := _uneven()
	var h = _head(w, rich)
	var e = Places.members(w, A).filter(func(o): return o.id != h.id)[0]
	var was := Social.opinion(w, e.id, h.id)
	for d in 30:
		w.time += Clock.DAY
		_tell(w, Places.members(w, A))
		_fresh(w)
		Outlaws.day(w, defs)
	var now := Social.opinion(w, e.id, h.id)
	print("   %s thought %.0f of %s's head, and %.0f a month on; envy %.2f" % [e.name, was, rich, now, Outlaws.envy(w, A, rich)])
	if Outlaws.envy(w, A, rich) <= 0.0 or now >= was - 3.0:
		return "resented: %.1f to %.1f" % [was, now]
	if _events(w, "resents").filter(func(ev): return String(ev.data.place) == A).size() != 1:
		return "said aloud once a year: %d" % _events(w, "resents").size()
	return "" if e.ai.get("news", []).any(func(it): return String(it.k) == "resents") else "and the word goes round"


func sharing_ends_it() -> String:
	var w := _uneven()
	_tell(w, Places.members(w, A))
	Outlaws.day(w, defs)
	if Outlaws.envy(w, A, rich) <= 0.0:
		return "setup: envied"
	Outlaws.shared(w, rich, A)
	if Outlaws.envy(w, A, rich) != 0.0:
		return "over at once"
	w.time += 10 * Clock.DAY
	_tell(w, Places.members(w, A))
	Outlaws.day(w, defs)
	if Outlaws.envy(w, A, rich) != 0.0:
		return "and for a year after"
	w.time += Outlaws.SHARED_DAYS * Clock.DAY
	_tell(w, Places.members(w, A))
	_fresh(w)
	Outlaws.day(w, defs)
	return "" if Outlaws.envy(w, A, rich) > 0.0 else "then it is forgotten"


func a_jealous_village_raids_sooner() -> String:
	var w := _uneven()
	var pe = Outlaws._pe(w, A)
	for e in Places.members(w, A):
		e.ai.erase("raid")
		_give(w, e.inventory, "spear", 1)
	var a := Forays.weigh(w, defs, A)
	pe.ai[Outlaws.ENVY] = {rich: 1000}
	var b := Forays.weigh(w, defs, A)
	print("   a day's chance of a war party: %.4f, and jealous %.4f" % [float(a.get("p", 0.0)), float(b.get("p", 0.0))])
	return "" if not b.is_empty() and String(b.to) == rich and float(b.p) > float(a.get("p", 0.0)) * 1.2 else "%s, %s" % [a.get("to"), b.get("to")]


func a_new_trait_changes_nobody_elses() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var n := 0
	var greedy := 0
	for i in range(1000, 3000):
		pc.ai.erase("trait_marks")
		pc.ai.erase("traits")
		pc.id = i
		var with := Traits.of(defs, pc).duplicate()
		var row: Dictionary = Traits.def_of(defs, "greedy")
		var every: int = row.draw_every
		row.erase("draw_every")
		row["draw_every"] = 0
		pc.ai.erase("traits")
		Traits._drawn_defs = null
		var list: Array = defs.config.traits
		defs.config["traits"] = list.filter(func(t): return String(t.id) != "greedy")
		var without := Traits.of(defs, pc).duplicate()
		defs.config["traits"] = list
		row["draw_every"] = every
		Traits._drawn_defs = null
		if with.has("greedy"):
			greedy += 1
			if with[0] != without[0]:
				return "the first of their two kept: %s, %s" % [with, without]
		elif with != without:
			return "nobody else's changed: %s, %s" % [with, without]
		n += 1
	print("   greedy: %d of %d" % [greedy, n])
	return "" if greedy > n / 25 and greedy < n / 7 else "about one in ten: %d of %d" % [greedy, n]


func _far(w: World) -> Dictionary:
	Far.ensure(w, defs)
	return w.far.places[0]


func word_goes_home_with_the_traders() -> String:
	var w := _uneven()
	var p := _far(w)
	Outlaws.far_word(w, defs, p, A)
	Outlaws.far_word(w, defs, p, rich)
	Outlaws.far_word(w, defs, p, A)
	if String(p.get("word_p", "")) != rich:
		return "the best mark is what is told: %s" % p.get("word_p")
	print("   told at %s: %s, riches %d, guard %d, worth going %.2f" % [p.name, p.word_p, p.word_b, p.word_g, Outlaws._worth_going(p.word_b / 100.0, p.word_g / 100.0)])
	if Outlaws._worth_going(0.9, 0.5) <= Outlaws._worth_going(0.9, 20.0) or Outlaws._worth_going(0.3, 0.0) != 0.0:
		return "a strong guard, or little to take, puts them off"
	w.time += Outlaws.WORD_DAYS * Clock.DAY
	for d in 300:
		if not Outlaws.far_mark(w, defs, p).is_empty():
			return "old word brings nobody"
		w.time += Clock.DAY
	return ""


func the_far_greedy_come_for_it() -> String:
	var w := _uneven()
	var p := _far(w)
	p.people = 20
	p.hungry = 0
	Outlaws.far_word(w, defs, p, rich)
	for d in 600:
		w.time += Clock.DAY
		p["word_t"] = Clock.day(w.time)
		if not p.has("word_p"):
			return "gone, but no band"
		Far._maybe_band(w, defs, defs.config.far, p)
		var ev := _events(w, "far_band")
		if ev.is_empty():
			continue
		if String(ev[0].data.get("why", "")) != "greed":
			return "for greed: %s" % ev[0].data
		var g = Groups.groups(w)[-1]
		var folk: Array = Groups.members(w, g)
		if folk.size() < 2 or p.people != 20 - folk.size() or not folk.all(func(e): return Traits.has(defs, e, "greedy")):
			return "greedy folk of that place, %d" % folk.size()
		print("   on day %d, %d came from %s" % [d + 1, folk.size(), p.name])
		if Outlaws.heard(w, defs, folk, rich) <= Outlaws.RICH_FROM:
			return "they know what they came for"
		var bad: String = _problems(w)
		if bad == "" and g.pos != null:   # 1.6: another place's greedy keep off what a far band is working, and not off a village far from it
			var at: Vector2i = Places.area(w, rich).get_center()
			g.pos = at + Vector2i(20, 0)
			if not Far._worked(w, {"place": rich}):
				return "a second far band comes for the same village"
			g.pos = at + Vector2i(int(Far.FAR_APART) + 5, 0)
			if Far._worked(w, {"place": rich}) or not Far._worked(w, {}):
				return "one far off keeps the greedy away, or doesn't keep the starving"
		return bad
	return "nobody in 600 days"
