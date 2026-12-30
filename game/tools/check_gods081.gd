extends SceneTree
## 0.81 Gods & religion (sim/systems/gods.gd; the designer, 2026-12-05: "religion is personal, not
## village-based"). Who follows whom (traits, aims, the people at home they think well of); the
## godless; villagers' offerings from the household's stores with no walk; favour by the shrine's
## level; shrines laid and raised by followers only; answered prayers real but rare, and each
## answer's effect; every god's taboo and its downside; belonging by fellow worshippers; moving for
## faith; pacts and levies readier between heads of one god; the player choosing and changing
## (favour resets) and offering by hand; no draws on world.rng; saves and loads; an older world (the
## designer's) gets faiths on load, once.
## tests/test_gods081.py runs it.
##   godot --headless --path game --script res://tools/check_gods081.gd -- [--only name] [--playtest <world file>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Sim := preload("res://sim/sim.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Defend := preload("res://sim/systems/defend.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Building := preload("res://sim/systems/building.gd")
const Aims := preload("res://sim/systems/aims.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-07T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var failed := 0
	var names := ["six_gods_in_the_data", "everyone_takes_up_a_faith", "nature_and_aims_pull", "regarded_people_pull",
			"the_godless", "offerings_from_the_stores", "offerings_leave_the_smiths_charcoal", "favour_by_shrine_level", "no_offering_when_short",
			"shrines_laid_and_raised_by_followers", "answered_prayers_are_rare", "answers_do_what_they_say",
			"every_taboo_has_its_cost", "belonging_scales", "moving_for_faith", "pacts_and_levies_readier",
			"the_player_chooses", "the_player_offers", "no_draws_when_nothing_happens", "the_day_step_too",
			"it_saves_and_loads", "the_shield_spares_the_yielded", "on_the_playtest_world"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	return w


func _folk(w: World, pid: String, n: int, traits: Array, aim := "", tag := "Folk") -> Array:
	var out := []
	var y := Clock.year_seconds(defs.config.calendar)
	for i in n:
		var e = Chronicle._new_adult(w, defs, "%s %s %d" % [tag, pid, i], w.time - (30 + i % 7) * y, pid)
		e.ai["traits"] = traits.duplicate()
		if aim != "":
			e.ai["aim"] = {"id": aim, "skill": "", "since": w.time}
		out.append(e)
	return out


## Everyone of `pid` follows no god (a clean slate for the scenario's own).
func _clear(w: World, pid: String) -> void:
	_follow(Places.members(w, pid).filter(func(o): return o.kind == "person"), "")


func _follow(people: Array, g: String, f := 0) -> void:
	for e in people:
		e.ai[Gods.KEY] = {"g": g, "f": f, "d": 0}


func _best(ws: Array) -> String:
	var best := ""
	var bv := -1.0
	for x in ws:
		if float(x[1]) > bv:
			bv = float(x[1])
			best = String(x[0])
	return best


func _weight(ws: Array, g: String) -> float:
	for x in ws:
		if String(x[0]) == g:
			return float(x[1])
	return 0.0


func _shrine(w: World, pid: String, type: String, g: String) -> Dictionary:
	var at := Priorities.site_for(w, defs, Places.area(w, pid), type)
	if at.x < 0:
		return {}
	var s := w.add_structure(defs, type, at)
	s["god"] = g
	return s


func _stock(w: World, pid: String, item: String, n: int) -> void:
	var st: Array = Places.stores(w, defs, Places.area(w, pid))
	Inventory.add(st[0].storage, item, n)
	w.ledger_change(item, n)


func _food(w: World, pid: String) -> void:
	_stock(w, pid, "rye_bread", 200)
	_stock(w, pid, "berries", 100)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _bel_c() -> Dictionary:
	for id in defs.ids("needs"):
		var ch: Dictionary = defs.get_def("needs", id).change
		if String(ch.driver) == "from_bonds":
			return ch
	return {}


func _day(w: World) -> void:
	w.time += Clock.DAY
	Gods.day(w, defs)


# --- scenarios --------------------------------------------------------------------------------------

func six_gods_in_the_data() -> String:
	var ids := Gods.ids(defs)
	if ids.size() != 6:
		return "%d gods" % ids.size()
	var taboos := {}
	for g in ids:
		taboos[String(Gods.god(defs, g).taboo)] = true
	if taboos.size() != 6:
		return "each god its own taboo: %s" % [taboos.keys()]
	return ""


func everyone_takes_up_a_faith() -> String:
	var w := _world()
	var seen := {}
	for e in w.living_people():
		if e.id == w.pc:
			if e.ai.has(Gods.KEY):
				return "the player was given a faith: they choose"
			continue
		if e.kind == "person" and not e.ai.has("undead") and not e.ai.has("trader"):
			if not e.ai.has(Gods.KEY):
				return "%s has no faith after founding" % e.name
			seen[Gods.of(e)] = true
	var folk := _folk(w, "brackenford", 40, ["steady", "caring"], "", "New")
	_day(w)
	for e in folk:
		if not e.ai.has(Gods.KEY):
			return "a newcomer took up no faith on their first day"
		seen[Gods.of(e)] = true
	if seen.size() < 3:
		return "everyone follows the same few: %s" % [seen.keys()]
	return ""


func nature_and_aims_pull() -> String:
	var w := _world()
	var cases := [[["bold", "ambitious"], "warrior", "shield"], [["caring", "devout"], "care", "mender"],
			[["ambitious", "steady"], "forge", "anvil"], [["curious", "timid"], "hunt", "green"],
			[["steady", "caring"], "land", "sower"], [["devout", "timid"], "no_magic", "quiet"]]
	for c in cases:
		var e = _folk(w, "eastmere", 1, c[0], String(c[1]), "Pull")[0]
		var best := _best(Gods.weights(w, defs, e))
		if best != String(c[2]):
			return "%s living for %s leans to %s, not %s" % [c[0], c[1], best, c[2]]
	# many such people: most take up the god their nature calls them to (a hash, not every one)
	var n := 0
	var folk := _folk(w, "eastmere", 60, ["bold", "ambitious"], "warrior", "Brave")
	for e in folk:
		Gods.assign(w, defs, e)
		if Gods.of(e) == "shield":
			n += 1
	if n < 25:
		return "only %d of 60 bold would-be warriors follow the Shield" % n
	return ""


func regarded_people_pull() -> String:
	var w := _world()
	var e = _folk(w, "eastmere", 1, ["lazy", "timid"], "", "Pulled")[0]
	var others := _folk(w, "eastmere", 3, ["steady", "steady"], "", "Smith")
	_follow(others, "anvil")
	var before := _weight(Gods.weights(w, defs, e), "anvil")
	for o in others:
		Social.shift(w, e.id, o.id, 50.0)
	var after := _weight(Gods.weights(w, defs, e), "anvil")
	var want := before * minf(float(Gods.cfg(defs).pull_most), 1.0 + float(Gods.cfg(defs).pull_per) * 3)
	if absf(after - want) > 0.001:
		return "the Anvil's pull with 3 regarded smiths at home: %.3f -> %.3f, wanted %.3f" % [before, after, want]
	return ""


func the_godless() -> String:
	var w := _world()
	var e = _folk(w, "eastmere", 1, ["curious", "lazy"], "dark_arts", "Doubter")[0]
	if _best(Gods.weights(w, defs, e)) != "":
		return "a curious, lazy dark artist leans to a god: %s" % [Gods.weights(w, defs, e)]
	var folk := _folk(w, "eastmere", 40, ["curious", "ambitious"], "dark_arts", "Sceptic")
	var none := 0
	for o in folk:
		Gods.assign(w, defs, o)
		none += 1 if Gods.of(o) == "" else 0
	if none < 15:
		return "only %d of 40 sceptics follow no god" % none
	_follow([e], "")
	if Gods.belonging(defs, e) != 0.0:
		return "the godless feel faith in their belonging"
	Gods.broke(w, defs, e, "rot")
	if e.moodlets.any(func(m): return m.why == "broken_taboo"):
		return "the godless broke a taboo"
	return ""


func offerings_from_the_stores() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var folk := _folk(w, "eastmere", 3, ["devout", "steady"], "", "Sower")
	_follow(folk, "sower")
	_food(w, "eastmere")
	var s := _shrine(w, "eastmere", "god_sticks", "sower")
	if s.is_empty():
		return "no room for a shrine"
	var bread := Places.count_at(w, defs, Places.area(w, "eastmere"), "rye_bread")
	var at := folk.map(func(e): return e.pos)
	_day(w)
	var per := int(Gods.cfg(defs).per_offering[0])
	for e in folk:
		if Gods.favour(e) != per:
			return "%s's favour after one offering at sticks: %d, wanted %d" % [e.name, Gods.favour(e), per]
	var after := Places.count_at(w, defs, Places.area(w, "eastmere"), "rye_bread")
	if bread - after != folk.size():
		return "the stores gave %d bread for %d offerings" % [bread - after, folk.size()]
	for i in folk.size():
		if folk[i].pos != at[i]:
			return "%s walked to offer" % folk[i].name
	_day(w)
	if Gods.favour(folk[0]) <= per:
		return "favour didn't grow on the second day: %d" % Gods.favour(folk[0])
	# a household of other gods' followers offers nothing at the Sower's shrine
	var green := _folk(w, "eastmere", 1, ["curious", "timid"], "", "Green")
	_follow(green, "green")
	_day(w)
	if Gods.favour(green[0]) != 0:
		return "a follower of the Green made an offering at the Sower's sticks"
	return _problems(w)


## 1.1 (the Alderthorpe charcoal): an offering from the stores leaves what the household keeps for its
## own crafts (the smelt's charcoal, its iron) and goes on down the god's list. Before, the Anvil's
## followers offered the charcoal every night and a smith with ore at home never smelted.
func offerings_leave_the_smiths_charcoal() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var folk := _folk(w, "eastmere", 3, ["ambitious", "steady"], "", "Anvil")
	_follow(folk, "anvil")
	_food(w, "eastmere")
	if _shrine(w, "eastmere", "god_sticks", "anvil").is_empty():
		return "no room for a shrine"
	var area := Places.area(w, "eastmere")
	var keep := Gods._kept_for_crafts(defs, "charcoal", Places.members(w, "eastmere").size())
	if keep < 2:
		return "the household keeps %d charcoal for its crafts, wanted the smelt's 2 at least" % keep
	_stock(w, "eastmere", "charcoal", 30)   # 1.5 (offerings_spare_materials): however much there is
	_stock(w, "eastmere", "iron", 12)
	_stock(w, "eastmere", "cheese", 20)
	_day(w)
	var coal := Places.count_at(w, defs, area, "charcoal")
	var cheese := Places.count_at(w, defs, area, "cheese")
	if coal != 30 or Places.count_at(w, defs, area, "iron") != 12:
		return "after three offerings: %d charcoal of 30, %d iron of 12: none is given from the stores" % [coal, Places.count_at(w, defs, area, "iron")]
	if cheese != 17:
		return "cheese after three offerings: %d, wanted 17 (they go down the list)" % cheese
	for e in folk:
		if Gods.favour(e) <= 0:
			return "%s made no offering" % e.name
	return _problems(w)


func favour_by_shrine_level() -> String:
	var got := []
	var c := Gods.cfg(defs)
	for i in 3:
		var w := _world()
		var folk := _folk(w, "eastmere", 2, ["devout", "steady"], "", "Faithful")
		_follow(folk, "quiet")
		_food(w, "eastmere")
		_stock(w, "eastmere", "cheese", 20)
		if _shrine(w, "eastmere", String(c.shrines[i]), "quiet").is_empty():
			return "no room for a %s" % c.shrines[i]
		_day(w)
		got.append(Gods.favour(folk[0]))
	if got != c.per_offering:
		return "favour from one offering at sticks, shrine, temple: %s, wanted %s" % [got, c.per_offering]
	return ""


func no_offering_when_short() -> String:
	var w := _world()
	var folk := _folk(w, "eastmere", 2, ["devout", "steady"], "", "Hungry")
	_follow(folk, "sower")
	for st in Places.stores(w, defs, Places.area(w, "eastmere")):
		for x in st.storage.duplicate():
			w.ledger_change(String(x.item), -int(x.qty))
		st.storage.clear()
	_stock(w, "eastmere", "rye_bread", 1)
	_shrine(w, "eastmere", "god_sticks", "sower")
	_day(w)
	if Gods.favour(folk[0]) != 0 or Places.count_at(w, defs, Places.area(w, "eastmere"), "rye_bread") != 1:
		return "a hungry household gave its last bread to the god"
	return ""


func shrines_laid_and_raised_by_followers() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var c := Gods.cfg(defs)
	var folk := _folk(w, "eastmere", int(c.build_at), ["ambitious", "steady"], "", "Smith")
	_follow(folk, "anvil")
	var people: Array = Places.members(w, "eastmere")
	var want := Gods.shrine_want(w, defs, "eastmere", people)
	if String(want.get("type", "")) != String(c.shrines[0]) or String(want.get("god", "")) != "anvil":
		return "%d followers and no shrine: wanted %s" % [int(c.build_at), want]
	var by = w.entities[int(want.by)]
	if Priorities.plan(w, defs, by, String(want.type)) != "":
		return "laying the sticks: %s" % Priorities.plan(w, defs, by, String(want.type))
	var pl: Dictionary = w.plans[-1]
	if String(pl.get("god", "")) != "anvil":
		return "the plan is to %s" % pl.get("god", "nobody")
	if not Gods.shrine_want(w, defs, "eastmere", people).is_empty():
		return "a second shrine wanted while one is planned"
	# built: the shrine is the Anvil's
	w.plans.erase(pl)
	var s := w.add_structure(defs, String(pl.type), Vector2i(int(pl.pos[0]), int(pl.pos[1])))
	s["god"] = "anvil"
	var more := _folk(w, "eastmere", int(c.raise_at[1]), ["ambitious", "steady"], "", "Smithy")
	_follow(more, "anvil")
	people = Places.members(w, "eastmere")
	want = Gods.shrine_want(w, defs, "eastmere", people)
	if String(want.get("type", "")) != String(c.shrines[1]) or int(want.get("on", -1)) != int(s.id):
		return "%d followers and sticks: wanted %s" % [people.size(), want]
	var other = _folk(w, "eastmere", 1, ["caring", "devout"], "", "Healer")[0]
	_follow([other], "mender")
	if Upgrades.refusal(w, defs, other, s) == "":
		return "a follower of the Mender may raise the Anvil's shrine"
	if Upgrades.refusal(w, defs, more[0], s) != "":
		return "a follower can't raise their god's shrine: %s" % Upgrades.refusal(w, defs, more[0], s)
	if Priorities.plan(w, defs, more[0], String(want.type), int(s.id)) != "":
		return "raising it"
	if str(w.plans[-1].get("on", -1)) != str(int(s.id)):
		return "the raise isn't laid over the sticks"
	# the player can't lay one with no god
	var pc = w.pc_entity()
	pc.ai.erase(Gods.KEY)
	var pat := Priorities.site_for(w, defs, Places.area(w, Places.home_id(w, pc)), String(c.shrines[0]))
	if Building.place(w, defs, String(c.shrines[0]), pat, pc.id) == "":
		return "the godless player laid a shrine"
	# and Upgrades' own want leaves shrines alone
	var uw := Upgrades.want(w, defs, "eastmere", Places.area(w, "eastmere"), Places.members(w, "eastmere"))
	if String(uw.get("type", "")) in c.shrines:
		return "Upgrades raised a shrine itself"
	return _problems(w)


func answered_prayers_are_rare() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var c := Gods.cfg(defs)
	var folk := _folk(w, "eastmere", 50, ["devout", "steady"], "", "Pious")
	_follow(folk, "quiet", int(c.favour_most))
	var answers := 0
	var days := 0
	for d in 40:
		for e in folk:
			e.ai[Gods.KEY]["f"] = int(c.favour_most)   # (kept at full: the chance at its highest)
		var n0 := w.events.size()
		_day(w)
		days += folk.size()
		for i in range(n0, w.events.size()):
			if w.events[i].kind == "prayer_answered":
				answers += 1
	var rate := float(answers) / float(days)
	var want := float(c.answer_chance) * (1.0 - float(c.fade))
	if rate > want * 2.0 or rate < want * 0.4:
		return "%d answers in %d person-days at full favour (%.4f a day; about %.4f wanted)" % [answers, days, rate, want]
	# none without favour
	_follow(folk, "quiet", 0)
	for d in 30:
		var n0 := w.events.size()
		_day(w)
		for i in range(n0, w.events.size()):
			if w.events[i].kind == "prayer_answered":
				return "a prayer answered with no favour"
	print("  (%d answers in %d person-days at full favour: %.1f%% a day)" % [answers, days, 100.0 * rate])
	return ""


func answers_do_what_they_say() -> String:
	var w := _world()
	var c := Gods.cfg(defs)
	var e = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Blessed")[0]
	_follow([e], "sower", 100)
	Gods._answer(w, defs, e, "sower")
	if Aims.yield_mult(e, "farming") < float(c.answer_mult) - 0.001 or Aims.yield_mult(e, "smithing") > 1.0 + 0.001 and not e.ai.has("aim"):
		return "the Sower's answer: farming x%.2f" % Aims.yield_mult(e, "farming")
	if Gods.favour(e) != 100 - int(c.answer_cost):
		return "an answer costs %d favour, not %d" % [100 - Gods.favour(e), int(c.answer_cost)]
	_follow([e], "anvil", 100)
	Gods._answer(w, defs, e, "anvil")
	if Aims.pace_mult(e, "smithing") < float(c.answer_mult) - 0.001:
		return "the Anvil's answer: smithing pace x%.2f" % Aims.pace_mult(e, "smithing")
	_follow([e], "shield", 100)
	Gods._answer(w, defs, e, "shield")
	if Gods.nerve(e) != int(c.answer_nerve):
		return "the Shield's answer: nerve +%d" % Gods.nerve(e)
	_follow([e], "quiet", 100)
	Gods._answer(w, defs, e, "quiet")
	if not e.moodlets.any(func(m): return m.why == "prayer_answered"):
		return "the Quiet's answer lifted no mood"
	# the Mender: a household's sick made well; with nobody sick, no answer and no favour spent
	_follow([e], "mender", 100)
	var n0 := w.events.size()
	Gods._answer(w, defs, e, "mender")
	if Gods.favour(e) != 100 or w.events.size() != n0:
		return "the Mender answered with nobody sick"
	var sick = _folk(w, "eastmere", 1, ["timid", "steady"], "", "Sick")[0]
	sick.hp = maxi(1, int(sick.hp_max) - 3)
	sick.conditions.append({"id": "chill", "stage": 0, "since": w.time})
	Gods._answer(w, defs, e, "mender")
	if int(sick.hp) != int(sick.hp_max) or not sick.conditions.all(func(x): return bool(x.get("treated", false))):
		return "the Mender's answer left them hurt or untreated"
	# and it wears off
	_follow([e], "sower", 100)
	Gods._answer(w, defs, e, "sower")
	for d in int(c.answer_days) + 1:
		_day(w)
	if e.ai.has(Gods.BLESS):
		return "an answer lasted past its days"
	return ""


func every_taboo_has_its_cost() -> String:
	var c := Gods.cfg(defs)
	for g in Gods.ids(defs):
		var w := _world()
		var e = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Breaker")[0]
		var fellow = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Fellow")[0]
		var other = _folk(w, "eastmere", 1, ["steady", "caring"], "", "Other")[0]
		_follow([e, fellow], g, 60)
		var og := "green" if g != "green" else "sower"
		_follow([other], og, 60)
		var regard := Social.opinion(w, fellow.id, e.id)
		var t := w.time
		match String(Gods.god(defs, g).taboo):
			"rot":
				Gods.from_event(w, defs, {"t": t, "kind": "rotted", "who": [e.id], "data": {"item": "rye_bread", "qty": 3}})
			"bare":
				Gods.worked(w, defs, e, 0.2)
			"flee":
				Gods.from_event(w, defs, {"t": t, "kind": "engaged", "who": [e.id, other.id], "data": {}})
				Gods.from_event(w, defs, {"t": t + 600, "kind": "ran_from_fight", "who": [e.id], "data": {}})
			"dark":
				Gods.from_event(w, defs, {"t": t, "kind": "cast", "who": [e.id], "data": {"spell": "firebolt", "from": other.id}})
			"word":
				Gods.from_event(w, defs, {"t": t, "kind": "obligation_broken", "who": [e.id, other.id], "data": {}})
			"sick":
				Gods.from_event(w, defs, {"t": t, "kind": "help_answered", "who": [e.id, other.id], "data": {"need": "sick", "choice": "no"}})
		if Gods.favour(e) != 60 - int(c.taboo_favour):
			return "%s's taboo: favour %d, wanted %d" % [g, Gods.favour(e), 60 - int(c.taboo_favour)]
		if not e.moodlets.any(func(m): return m.why == "broken_taboo" and int(m.value) == int(c.taboo_mood)):
			return "%s's taboo: no bad mood" % g
		if Social.opinion(w, fellow.id, e.id) > regard - float(c.taboo_regard) + 0.01:
			return "%s's taboo: a fellow follower thinks no less of them (%.1f -> %.1f)" % [g, regard, Social.opinion(w, fellow.id, e.id)]
		if not w.events.any(func(ev): return ev.kind == "taboo_broken" and int(ev.who[0]) == e.id):
			return "%s's taboo: not recorded" % g
		# the same again that day costs nothing more; another god's follower is untouched
		Gods.broke(w, defs, e, String(Gods.god(defs, g).taboo))
		if Gods.favour(e) != 60 - int(c.taboo_favour):
			return "%s's taboo cost twice in a day" % g
		if String(Gods.god(defs, g).taboo) != String(c.get("every_taboo", "")):   # 0.85: every god's taboo binds all
			Gods.broke(w, defs, other, String(Gods.god(defs, g).taboo))
			if Gods.favour(other) != 60:
				return "a follower of %s paid for %s's taboo" % [og, g]
	# 0.85 (the designer: "make dark magic taboo for every god"): a dark cast costs every god's follower
	for g in ["sower", "green", "shield", "quiet", "anvil", "mender"]:
		var wd := _world()
		var dk = _folk(wd, "eastmere", 2, ["steady", "kind"], "", "Dabbler")
		_follow([dk[0]], g, 60)
		Gods.from_event(wd, defs, {"t": wd.time, "kind": "cast", "who": [dk[0].id], "data": {"spell": "firebolt", "from": dk[1].id}})
		if Gods.favour(dk[0]) != 60 - int(c.taboo_favour):
			return "a dark cast cost %s's follower nothing (favour %d)" % [g, Gods.favour(dk[0])]
		var said := ""
		for ev in wd.events:
			if ev.kind == "taboo_broken":
				said = preload("res://view/event_text.gd").told(ev, wd, defs)
		if not "hollow magic" in said:
			return "%s's broken dark taboo reads: %s" % [g, said]
	# the Shield: a blow at someone fleeing in panic
	var w2 := _world()
	var a = _folk(w2, "eastmere", 1, ["bold", "steady"], "", "Brute")[0]
	var b = _folk(w2, "eastmere", 1, ["timid", "steady"], "", "Fleer")[0]
	_follow([a], "shield", 60)
	b.combat = {"panic": true}
	Gods.struck(w2, defs, a, b)
	if Gods.favour(a) != 60 - int(c.taboo_favour):
		return "striking the yielded cost the Shield's follower nothing"
	# a fight they were set upon in, then fled: no taboo
	var w3 := _world()
	var v = _folk(w3, "eastmere", 1, ["bold", "steady"], "", "Set upon")[0]
	var r = _folk(w3, "eastmere", 1, ["bold", "steady"], "", "Raider")[0]
	_follow([v], "shield", 60)
	Gods.from_event(w3, defs, {"t": w3.time, "kind": "engaged", "who": [r.id, v.id], "data": {}})
	Gods.from_event(w3, defs, {"t": w3.time + 60, "kind": "ran_from_fight", "who": [v.id], "data": {}})
	if Gods.favour(v) != 60:
		return "fleeing a fight they didn't start broke the Shield's taboo"
	return ""


func belonging_scales() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var c := Gods.cfg(defs)
	var e = _folk(w, "eastmere", 1, ["devout", "steady"], "", "Lone")[0]
	_follow([e], "quiet")
	_day(w)
	if absf(Gods.belonging(defs, e) + float(c.belonging_alone)) > 0.001:
		return "alone in their faith at home: %.2f, wanted -%s" % [Gods.belonging(defs, e), c.belonging_alone]
	var last := Gods.belonging(defs, e)
	var bel0 := Needs.belonging_target(w, defs, e, _bel_c())
	for n in [1, 2, 4, 8]:
		var more := _folk(w, "eastmere", n - (Places.members(w, "eastmere").filter(func(o): return Gods.of(o) == "quiet").size() - 1), ["devout", "steady"], "", "Q%d" % n)
		_follow(more, "quiet")
		_day(w)
		var b := Gods.belonging(defs, e)
		var want: float = float(c.belonging_per) * n / (n + float(c.belonging_company))
		if absf(b - want) > 0.01 or b <= last:
			return "with %d others of their god at home: %.2f, wanted %.2f (rising)" % [n, b, want]
		last = b
	if Needs.belonging_target(w, defs, e, _bel_c()) <= bel0:
		return "belonging's target didn't rise with fellow worshippers"
	var g = _folk(w, "eastmere", 1, ["curious", "lazy"], "", "Godless")[0]
	_follow([g], "")
	_day(w)
	if Gods.belonging(defs, g) != 0.0:
		return "the godless feel it"
	return ""


func moving_for_faith() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var e = _folk(w, "eastmere", 1, ["devout", "steady"], "faith", "Pilgrim")[0]
	_follow([e], "quiet")
	var there := _folk(w, "brackenford", 3, ["devout", "steady"], "", "Brother")
	_follow(there, "quiet")
	_food(w, "brackenford")
	var to := ""
	for d in 90:
		_day(w)
		to = Gods.move_to(w, defs, e, {})
		if to != "":
			break
	if to != "brackenford":
		return "a pilgrim alone in their faith went to %s" % (to if to != "" else "nowhere in 90 days")
	# Moving.day takes them, for faith
	var moved := false
	e.ai.erase("moved_at")
	for d in 120:
		w.time += Clock.DAY
		Gods.day(w, defs)
		Moving.day(w, defs)
		if Places.home_id(w, e) != "eastmere":
			moved = true
			break
	if not moved:
		return "Moving.day never took the pilgrim"
	var ev = w.events.filter(func(x): return x.kind == "moved" and int(x.who[0]) == e.id)
	if ev.is_empty() or String(ev[-1].data.why) != "faith":
		return "moved, but not for faith: %s" % [ev]
	# someone who doesn't live for their faith stays
	var w2 := _world()
	var s = _folk(w2, "eastmere", 1, ["devout", "steady"], "land", "Farmer")[0]
	_follow([s], "quiet")
	_follow(_folk(w2, "brackenford", 3, ["devout", "steady"], "", "Brother"), "quiet")
	for d in 60:
		_day(w2)
		if Gods.move_to(w2, defs, s, {}) != "":
			return "a farmer moved for faith"
	return ""


func pacts_and_levies_readier() -> String:
	var w := _world()
	var a = Pacts.head_of(w, defs, "brackenford")
	var b = Pacts.head_of(w, defs, "eastmere")
	if a == null or b == null:
		return "no heads"
	_follow([a], "anvil")
	_follow([b], "green")
	var apart: Dictionary = Pacts.weigh(w, defs, "brackenford", "eastmere", "ally", 0)
	_follow([b], "anvil")
	var one: Dictionary = Pacts.weigh(w, defs, "brackenford", "eastmere", "ally", 0)
	if absf(float(one.score) - float(apart.score) - float(Gods.cfg(defs).pact_lean)) > 0.001:
		return "an alliance between heads of one god: %.2f against %.2f" % [float(one.score), float(apart.score)]
	var t_one: Dictionary = Pacts.weigh(w, defs, "brackenford", "eastmere", "offer", 10)
	_follow([b], "")
	var t_apart: Dictionary = Pacts.weigh(w, defs, "brackenford", "eastmere", "offer", 10)
	if float(t_one.score) <= float(t_apart.score):
		return "a tithe for protection isn't readier between heads of one god"
	# a levy: the call answered more willingly
	var spare: Array = Places.members(w, "eastmere").filter(func(o): return o != b and o.kind == "person")
	var call := {"k": "levy", "p": "brackenford", "d": "eastmere", "n": 3, "pact": -1}
	var w_apart := Defend.will(w, defs, call, b, spare)
	_follow([b], "anvil")
	var w_one := Defend.will(w, defs, call, b, spare)
	if absf(w_one - w_apart - float(Gods.cfg(defs).levy_lean)) > 0.001:
		return "a levy answered: %.2f against %.2f" % [w_one, w_apart]
	return ""


func the_player_chooses() -> String:
	var w := _world()
	var pc = w.pc_entity()
	for d in 3:
		_day(w)
	if pc.ai.has(Gods.KEY):
		return "the player was given a god"
	if Commands.apply(w, defs, {"type": "set_god", "god": "nobody"}) == "":
		return "a god that isn't"
	var why := Commands.apply(w, defs, {"type": "set_god", "god": "mender"})
	if why != "" or Gods.of(pc) != "mender":
		return "choosing the Mender: %s" % why
	pc.ai[Gods.KEY]["f"] = 55
	_day(w)
	if Gods.favour(pc) >= 55 or Gods.favour(pc) <= 0:
		return "the player's favour doesn't fade: %d" % Gods.favour(pc)
	if Commands.apply(w, defs, {"type": "set_god", "god": "shield"}) != "" or Gods.favour(pc) != 0 or Gods.of(pc) != "shield":
		return "changing god kept favour %d" % Gods.favour(pc)
	if Commands.apply(w, defs, {"type": "set_god", "god": ""}) != "" or Gods.of(pc) != "" or not pc.ai.has(Gods.KEY):
		return "following no god"
	for d in 10:
		_day(w)
	if Gods.of(pc) != "":
		return "the player's faith was chosen for them"
	return ""


func the_player_offers() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Commands.apply(w, defs, {"type": "set_god", "god": "green"})
	var home := Places.home_id(w, pc)
	var s := _shrine(w, home, "god_shrine", "green")
	if s.is_empty():
		return "no room"
	# (0.85: layout085 builds inside the village now, so the shrine may go up beside the player: stand off)
	pc.pos = Vector2i(int(s.pos[0]) + 8, int(s.pos[1]))
	if Gods.offer_refusal(w, defs, pc) == "":
		return "an offering away from the shrine"
	pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)
	if Gods.offer_refusal(w, defs, pc) == "" and Gods.pack_offering(defs, pc, "green") == "":
		return "an offering with nothing to offer"
	Inventory.add(pc.inventory, "berries", 3)
	w.ledger_change("berries", 3)
	var had := Inventory.count(pc.inventory, "berries")
	var why := Commands.apply(w, defs, {"type": "offer"})
	if why != "":
		return "offering: %s" % why
	if Gods.favour(pc) != int(Gods.cfg(defs).per_offering[1]) or Inventory.count(pc.inventory, "berries") != had - 1:
		return "the offering: favour %d, %d berries left" % [Gods.favour(pc), Inventory.count(pc.inventory, "berries")]
	if Commands.apply(w, defs, {"type": "offer"}) == "":
		return "two offerings in a day"
	Commands.apply(w, defs, {"type": "set_god", "god": "mender"})
	w.time += Clock.DAY
	if Gods.offer_refusal(w, defs, pc) == "":
		return "an offering at another god's shrine"
	return _problems(w)


func no_draws_when_nothing_happens() -> String:
	var w := _world()
	for d in 2:
		_day(w)
	var st = w.rng.state
	for d in 20:
		_day(w)
	if w.rng.state != st:
		return "Gods.day drew on world.rng"
	return ""


func the_day_step_too() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var folk := _folk(w, "eastmere", 3, ["devout", "steady"], "", "Stepper")
	_follow(folk, "sower")
	_food(w, "eastmere")
	_shrine(w, "eastmere", "god_sticks", "sower")
	w.skipping = true
	Chronicle.run_days(w, defs, 3)
	w.skipping = false
	if folk.filter(func(e): return e.alive).any(func(e): return Gods.favour(e) <= 0):
		return "no favour after three days of the day step: %s" % [folk.map(func(e): return Gods.favour(e))]
	return ""


func it_saves_and_loads() -> String:
	var w := _world()
	_clear(w, "eastmere")
	_clear(w, "brackenford")
	var folk := _folk(w, "eastmere", 3, ["devout", "steady"], "", "Saved")
	_follow(folk, "anvil", 30)
	_food(w, "eastmere")
	var s := _shrine(w, "eastmere", "god_shrine", "anvil")
	Gods._answer(w, defs, folk[0], "anvil")
	var pc = w.pc_entity()
	Commands.apply(w, defs, {"type": "set_god", "god": "quiet"})
	var people: Array = Places.members(w, "eastmere")
	var more := _folk(w, "eastmere", 4, ["devout", "steady"], "", "More")
	_follow(more, "anvil")
	var want := Gods.shrine_want(w, defs, "eastmere", Places.members(w, "eastmere"))
	if not want.is_empty():
		Priorities.plan(w, defs, w.entities[int(want.by)], String(want.type), int(want.get("on", -1)))
	_day(w)
	var d1 := Codec.to_dict(w, defs, "check")
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(d1)), defs)
	if back.world == null:
		return "reload: %s" % back.error
	var w2: World = back.world
	for e in folk + [pc]:
		if str(e.ai.get(Gods.KEY)) != str(w2.entities[e.id].ai.get(Gods.KEY)):
			return "%s's faith: %s vs %s" % [e.name, e.ai.get(Gods.KEY), w2.entities[e.id].ai.get(Gods.KEY)]
	if str(folk[0].ai.get(Gods.BLESS)) != str(w2.entities[folk[0].id].ai.get(Gods.BLESS)):
		return "an answer's blessing comes back changed"
	var s2 = Upgrades.structure(w2, int(s.id))
	if s2 == null or String(s2.get("god", "")) != "anvil":
		return "the shrine's god is lost"
	var d2 := Codec.to_dict(w2, defs, "check")
	d1.erase("saved_at_utc")   # (the clock on the wall, not the world)
	d2.erase("saved_at_utc")
	var j1 := Codec.to_json(d1)
	var j2 := Codec.to_json(d2)
	if j1 != j2:
		var at := 0
		while at < mini(j1.length(), j2.length()) and j1[at] == j2[at]:
			at += 1
		return "the world saved again isn't the same, from %d: %s | %s" % [at, j1.substr(maxi(0, at - 150), 300), j2.substr(maxi(0, at - 150), 300)]
	var _p := people
	return _problems(w2)


## 0.94 (playtest: "Broke taboo, striking someone who has yielded. How do I not do this"): fights are
## watched, so a follower of the Shield (the player as anyone) never strikes a foe whose nerve has broken.
func the_shield_spares_the_yielded() -> String:
	for as_pc in [true, false]:
		var w := _world()
		var a = w.pc_entity() if as_pc else _folk(w, "eastmere", 1, ["bold", "steady"], "", "Shieldbearer")[0]
		var b = _folk(w, "eastmere", 1, ["timid", "steady"], "", "Yielder")[0]
		_follow([a], "shield", 60)
		if not as_pc:   # (in the bubble: fights are fought there)
			a.pos = w.pc_entity().pos + Vector2i(0, 3)
			a.tier = 1
		b.tier = 1
		a.stance = {"intent": "aggressive", "method": "melee"}
		b.pos = a.pos + Vector2i(1, 0)
		Combat.engage(w, defs, a, b)
		b.combat["panic"] = true
		b.combat["rally_at"] = w.time + Clock.DAY
		var from := w.events.size()
		for k in 30:
			Sim.step(w, defs)
		for i in range(from, w.events.size()):
			var ev = w.events[i]
			if ev.kind == "attacked" and int(ev.who[0]) == a.id and int(ev.who[1]) == b.id:
				return "%s struck the yielded" % ("the player" if as_pc else "a villager")
		if Gods.favour(a) != 60:
			return "%s lost favour beside the yielded (%d)" % ["the player" if as_pc else "a villager", Gods.favour(a)]
		if not a.combat.is_empty():
			return "the fight went on with only the yielded left (%s, %s, b %s)" % [as_pc, a.combat, b.combat]
	return ""


func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var raw = JSON.parse_string(f.get_as_text())
	var d := Codec.from_dict(raw, defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var by := {}
	var n := 0
	for e in w.living_people():
		if e.kind != "person" or e.ai.has("undead") or e.ai.has("trader"):
			continue
		if e.id == w.pc:
			if e.ai.has(Gods.KEY):
				return "the player was given a god"
			continue
		if not e.ai.has(Gods.KEY):
			return "%s has no faith after loading" % e.name
		by[Gods.of(e)] = int(by.get(Gods.of(e), 0)) + 1
		n += 1
	print("  (the playtest world: %d people, %s)" % [n, by])
	if by.size() < 4:
		return "too few faiths: %s" % [by]
	# once: a second load gives the same faiths
	var again := Codec.from_dict(Codec.to_dict(w, defs, "check"), defs)
	for e in w.living_people():
		if str(e.ai.get(Gods.KEY)) != str(again.world.entities[e.id].ai.get(Gods.KEY)):
			return "%s's faith changed on a second load" % e.name
	# a few days on (the day step): shrines are wanted, offerings made, nothing breaks
	w.skipping = true
	Chronicle.run_days(w, defs, 5)
	w.skipping = false
	var planned := w.plans.filter(func(pl): return int(defs.get_def("structures", pl.type).get("god_shrine", 0)) > 0).size()
	var shrines := w.structures.filter(func(s): return int(defs.get_def("structures", s.type).get("god_shrine", 0)) > 0).size()
	print("  (five days on: %d shrines planned, %d standing)" % [planned, shrines])
	if planned + shrines == 0:
		return "five days and no household wants a shrine"
	return ""
