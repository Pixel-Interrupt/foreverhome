extends SceneTree
## Villagers' own social lives (0.31, systems/fellowship.gd): friendships, partners and
## lessons between villagers, children of partners, the player asking a friend to be
## partners, and witnesses thinking less of someone who breaks their word.
## tests/test_fellowship.py runs it.
##   godot --headless --path game --script res://tools/check_fellowship.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const AI := preload("res://sim/systems/ai.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["warm_villagers_become_friends", "friends_who_think_the_world_of_each_other_become_partners",
			"housemates_teach_each_other", "a_spell_passes_on_at_its_price", "the_dark_art_is_never_passed_on_quietly",
			"partners_have_children", "the_player_can_ask_a_friend", "witnesses_think_less_of_a_broken_word", "a_bad_spell_steals_food", "the_hungry_can_ask_for_food", "an_employer_feeds_a_hungry_worker", "nobody_goes_for_wood_after_dark_in_wolf_season", "no_errand_leaves_home_after_dark_in_wolf_season",
			"the_same_seed_the_same_lives", "a_year_of_it_keeps_the_world_whole"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _mutual(w: World, a, b, v: float) -> void:
	w.opinions[Vector2i(a.id, b.id)] = v
	w.opinions[Vector2i(b.id, a.id)] = v


func _days(w: World, n: int) -> void:
	for d in n:
		w.time += Clock.DAY
		Fellowship.day(w, defs)


func warm_villagers_become_friends() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Tamsin")   # (Orrin and Bree are friends on the map)
	if not Social.bonds_between(w, orrin.id, bree.id, "friend").is_empty():
		return "the test wants them not yet friends"
	_mutual(w, orrin, bree, 20.0)
	_days(w, 40)
	if not Social.bonds_between(w, orrin.id, bree.id, "friend").is_empty():
		return "lukewarm (20) shouldn't make friends"
	_mutual(w, orrin, bree, 50.0)
	_days(w, 60)
	if Social.bonds_between(w, orrin.id, bree.id, "friend").is_empty():
		return "two who each think 50 of the other should become friends within 60 days"
	if not _events(w, "bond_formed").any(func(e): return e.data.type == "friend" and orrin.id in e.who and bree.id in e.who):
		return "the friendship should be recorded"
	return ""


func friends_who_think_the_world_of_each_other_become_partners() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	var year := Clock.year_seconds(defs.config.calendar)
	orrin.born = w.time - 30 * year
	bree.born = w.time - 28 * year
	Social.form(w, "friend", orrin.id, bree.id)
	for d in 120:   # (0.40: housemates warm to each other: held at 50 here, the point is the threshold)
		_mutual(w, orrin, bree, 50.0)
		_days(w, 1)
	if Fellowship.partner_of(w, orrin) != null:
		return "friends at 50 shouldn't become partners"
	_mutual(w, orrin, bree, 80.0)
	_days(w, 200)
	if Fellowship.partner_of(w, orrin) != bree:
		return "friends at 80, of an age, should become partners within 200 days"
	var w2 := _world()
	var o2 = _who(w2, "Orrin")
	var b2 = _who(w2, "Bree")
	o2.born = w2.time - 70 * year
	b2.born = w2.time - 25 * year
	Social.form(w2, "friend", o2.id, b2.id)
	_mutual(w2, o2, b2, 90.0)
	_days(w2, 200)
	return "" if Fellowship.partner_of(w2, o2) == null else "forty-five years apart, they stay friends"


func housemates_teach_each_other() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	_mutual(w, hale, tamsin, 40.0)
	if float(hale.skills.get("medicine", 0.0)) < 1.0:
		return "the test wants Hale to know medicine"
	tamsin.skills.erase("medicine")
	tamsin.learning.erase("medicine")
	var what := Fellowship.lesson_for(w, defs, hale, tamsin)
	if what.get("skill", "") != "medicine":
		return "a gated skill the student lacks comes first: %s" % [what]
	_days(w, 120)
	if not tamsin.skills.has("medicine"):
		return "over 120 days Hale should have taught Tamsin medicine (learning %s)" % [tamsin.learning]
	if not _events(w, "learned").any(func(e): return e.data.skill == "medicine" and e.who[0] == tamsin.id):
		return "the learning should be in the history"
	if _events(w, "taught").is_empty():
		return "lessons are recorded"
	return ""


func a_spell_passes_on_at_its_price() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	var hale = _who(w, "Hale")
	if Magic.known(maud).is_empty():
		return "the test wants Maud to know spells"
	Social.form(w, "friend", maud.id, hale.id)
	_mutual(w, maud, hale, 40.0)
	hale.skills["magic"] = 2.0
	if Fellowship.lesson_for(w, defs, maud, hale).has("spell"):
		return "Hale thinks 40 of Maud: too little to take on a spell's price"
	_mutual(w, maud, hale, 70.0)
	var what := Fellowship.lesson_for(w, defs, maud, hale)
	if not what.has("spell"):
		return "trusted, a spell is offered: %s" % [what]
	var mods: int = hale.modifiers.size()
	# 0.57: a learn cost may be more than one lasting need (Keep: water and food) and/or a point
	# of an attribute for good (Knit: Strength): every part of it is paid.
	var lc: Dictionary = defs.get_def("spells", String(what.spell)).learn_cost
	var parts: int = Magic.learn_parts(defs, String(what.spell)).size()
	var body: String = String(lc.get("attribute", {}).get("id", ""))
	var had: int = int(hale.attributes.get(body, 10)) if body != "" else 0
	for i in 5:
		Fellowship.give(w, defs, maud, hale, what, Fellowship.LESSON_HOURS)
	if not Magic.knows(hale, String(what.spell)):
		return "five evenings (10 h) should teach a spell (8 h)"
	if parts == 0 and body == "":
		return "a spell has a price to learn (%s)" % what.spell
	if hale.modifiers.size() != mods + parts:
		return "the learn cost is paid (%s: %d lasting needs, %d taken on)" % [what.spell, parts, hale.modifiers.size() - mods]
	if body != "" and not lc.attribute.has("chance") and int(hale.attributes.get(body, 10)) >= had and had > Magic.SPENT_FLOOR:
		return "the learn cost is paid (%s: %s for good)" % [what.spell, body]
	if not _events(w, "learned_spell").any(func(e): return e.who.size() > 1 and e.who[1] == maud.id):
		return "and Maud named as the teacher"
	for sp in defs.ids("spells"):
		if not Magic.knows(hale, sp) and sp != "dark_art":
			hale.spells.append(sp)
	for sp in Fellowship.MAX_SPELLS:
		pass
	hale.spells = hale.spells.slice(0, Fellowship.MAX_SPELLS)
	return "" if not Fellowship.lesson_for(w, defs, maud, hale).has("spell") else "no more than %d spells' price" % Fellowship.MAX_SPELLS


func the_dark_art_is_never_passed_on_quietly() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	var hale = _who(w, "Hale")
	maud.spells = ["dark_art"]
	hale.skills["magic"] = 2.0
	hale.spells = []
	_mutual(w, maud, hale, 100.0)
	Social.form(w, "friend", maud.id, hale.id)
	return "" if not Fellowship.lesson_for(w, defs, maud, hale).has("spell") else "the dark art shouldn't be taught by the day's lessons"


func partners_have_children() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	var year := Clock.year_seconds(defs.config.calendar)
	orrin.born = w.time - 30 * year
	bree.born = w.time - 28 * year
	Social.form(w, "partner", orrin.id, bree.id)
	# 0.84: a child is born at home and grows up there (sim/systems/children.gd), and needs a bed free.
	var Children = preload("res://sim/systems/children.gd")
	var before: int = Children.count(w)
	# (0.54) The way to a child, not its odds: at 0.25 a year three years missed half the time, and
	# cloth054's feral flocks moved the draws onto a miss. 2 a year for this, and back after.
	var chance0 = defs.config.chronicle.offspring_chance_per_year
	defs.config.chronicle.offspring_chance_per_year = 2.0
	for d in 3 * Clock.year_days(defs.config.calendar):
		w.time += Clock.DAY
		Fellowship.births(w, defs)
	defs.config.chronicle.offspring_chance_per_year = chance0
	var born := _events(w, "born").filter(func(e): return orrin.id in e.who and bree.id in e.who)
	if Children.count(w) <= before or born.is_empty():
		return "partners at home together should have a child within three years (chance 2 a year)"
	var child = w.entities.get(int(born[0].data.get("child", -1)))
	if child == null or not orrin.id in Children.parents_of(child) or not bree.id in Children.parents_of(child):
		return "the child is theirs"
	if Social.bonds_between(w, orrin.id, child.id, "parent").is_empty():
		return "bonded to their parents from birth"
	# Grown, they are of their home like anyone, the same one.
	w.time = int(child.born) + int(defs.config.chronicle.come_of_age_years) * year
	Children.day(w, defs)
	if child.kind != "person" or not w.living_people().has(child):
		return "the child comes of age at home"
	return ""


func the_player_can_ask_a_friend() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	if Social.bonds_between(w, pc.id, hale.id, "friend").is_empty():
		return "the test wants Hale to be the player's friend"
	var row: Array = Requests.options(w, defs, pc, hale).filter(func(o): return o[0] == "partner")
	if row.size() != 1:
		return "a friend can be asked to be partners: %s" % [row]
	w.opinions[Vector2i(hale.id, pc.id)] = 40.0
	row = Requests.options(w, defs, pc, hale).filter(func(o): return o[0] == "partner")
	if not "needs 65" in String(row[0][2]):
		return "short of regard, the row says what it takes: '%s'" % row[0][2]
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.tier = 1
	hale.action = null
	var tries := 0
	while Fellowship.partner_of(w, pc) == null and tries < 30:
		tries += 1
		hale.ai.erase("asked_partner")
		Requests.ask(w, defs, pc, hale, "partner")
	if Fellowship.partner_of(w, pc) != hale:
		return "asked by someone they think the world of, they say yes in the end"
	var tamsin = _who(w, "Tamsin")
	if not Social.bonds_between(w, pc.id, tamsin.id, "friend").is_empty():
		w.opinions[Vector2i(tamsin.id, pc.id)] = 100.0
		if not "already have a partner" in Requests.partner_refusal(w, defs, pc, tamsin):
			return "one partner at a time"
	return ""


func witnesses_think_less_of_a_broken_word() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	hale.tier = 1
	tamsin.tier = 1
	pc.tier = 1
	hale.pos = pc.pos + Vector2i(1, 0)
	tamsin.pos = pc.pos + Vector2i(2, 0)
	var bond: Dictionary = Social.bonds_between(w, pc.id, hale.id, "friend")[0]
	var before: float = Social.opinion(w, tamsin.id, hale.id)
	Social.broke(w, defs, bond, hale.id, "defend_from_aggressor", pc.id)
	var after: float = Social.opinion(w, tamsin.id, hale.id)
	if after >= before:
		return "Tamsin, beside them, saw Hale let Wren down: %s -> %s" % [before, after]
	if int(_events(w, "obligation_broken")[-1].data.get("seen", 0)) < 1:
		return "the record says it was seen"
	return ""


func _run_year(p_seed: int) -> World:
	var w := _world(p_seed)
	for a in w.entity_ids():
		for b in w.entity_ids():
			if a != b and w.entities[a].kind == "person" and w.entities[b].kind == "person":
				w.opinions[Vector2i(a, b)] = 55.0
	w.skipping = true
	Chronicle.run_days(w, defs, Clock.year_days(defs.config.calendar))
	w.skipping = false
	return w


func the_same_seed_the_same_lives() -> String:
	var a := _run_year(11)
	var b := _run_year(11)
	var ka := JSON.stringify(Codec.to_dict(a, defs, "t").bonds)
	var kb := JSON.stringify(Codec.to_dict(b, defs, "t").bonds)
	return "" if ka == kb else "the same seed should give the same friendships and partners"


func a_year_of_it_keeps_the_world_whole() -> String:
	var w := _run_year(5)
	var friends: int = w.bonds.filter(func(b): return b.type == "friend").size()
	var taught: int = _events(w, "taught").size()
	print("  a year: %d friendships, %d partners, %d lessons, %d pending children" % [friends, w.bonds.filter(func(b): return b.type == "partner").size(), taught, w.pending.size()])
	if taught == 0:
		return "a year of the day step should see some lessons"
	w.skipping = true   # the invariants allow the player character in the day step while skipping
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.31 (design 4.3: a break pursues survival by any means): someone in a bad spell with
## nothing at home steals from a neighbouring household's store, and it is theft.
func a_bad_spell_steals_food() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home = Raids.store_in(w, Places.area(w, "homestead"))
	for st in home.storage.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -Inventory.take(home.storage, st.item, 99999).qty)
	for st in hale.inventory.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -Inventory.take(hale.inventory, st.item, 99999).qty)
	var theirs = Raids.store_in(w, Places.area(w, "brackenford"))
	Inventory.add(theirs.storage, "dried_berries", 20)
	w.ledger_change("dried_berries", 20)
	hale.tier = 1
	hale.action = null
	hale.needs["food"] = 10.0
	# Calm, he gathers rather than steals.
	hale.pos = Vector2i(theirs.pos[0], theirs.pos[1]) + Vector2i(0, 2)
	if not w.map.walkable(hale.pos):
		hale.pos = Vector2i(theirs.pos[0], theirs.pos[1]) + Vector2i(0, -1)
	var before := Inventory.count(theirs.storage, "dried_berries")
	AI._satisfy(w, defs, hale, "food")
	if Inventory.count(theirs.storage, "dried_berries") != before:
		return "in his right mind, Hale doesn't take Brackenford's food"
	hale.action = null
	hale.in_break = true
	hale.break_state = {"why": "a test", "until": w.time + 3600}
	for i in 6:   # walk over if need be, then take
		AI._satisfy(w, defs, hale, "food")
		for t in 60:
			if hale.action == null:
				break
			load("res://sim/sim.gd").step(w, defs)
		if Inventory.count(theirs.storage, "dried_berries") < before:
			break
	if Inventory.count(theirs.storage, "dried_berries") >= before:
		return "in a bad spell with nothing at home, Hale should steal from Brackenford's store (action %s, at %s)" % [hale.action, hale.pos]
	if _events(w, "theft").is_empty():
		return "and it is theft"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.31 (design 4.3: early food from begging).
func the_hungry_can_ask_for_food() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	orrin.pos = Places.area(w, "brackenford").get_center()
	orrin.tier = 1
	orrin.action = null
	pc.needs["food"] = 90.0
	var row: Array = Requests.options(w, defs, pc, orrin).filter(func(o): return o[0] == "ask_food")
	if not row.is_empty():
		return "fed, there's no asking for food: %s" % [row]
	pc.needs["food"] = 30.0
	w.opinions[Vector2i(orrin.id, pc.id)] = 90.0
	pc.pos = orrin.pos + Vector2i(1, 0)   # asked face to face
	pc.action = null
	var store = Raids.store_in(w, Places.area(w, "brackenford"))
	Inventory.add(store.storage, "dried_berries", 200)
	w.ledger_change("dried_berries", 200)
	var before := AI.food_in(defs, pc.inventory)
	var tries := 0
	while AI.food_in(defs, pc.inventory) <= before and tries < 10:
		tries += 1
		orrin.ai.erase("asked_food")
		Requests.ask(w, defs, pc, orrin, "ask_food")
	if AI.food_in(defs, pc.inventory) <= before:
		return "someone who thinks well of you, with food to spare, gives you some"
	if AI.food_in(defs, pc.inventory) - before > Raids.per_day_food(defs) * 2.0:
		return "a day's food or so, not the store: got %s" % (AI.food_in(defs, pc.inventory) - before)
	if Requests.food_refusal(w, defs, pc, orrin).find("today") < 0:
		return "once a day: '%s'" % Requests.food_refusal(w, defs, pc, orrin)
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.31: the provide_food obligation in the bond data now does something.
func an_employer_feeds_a_hungry_worker() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	if Social.bonds_between(w, orrin.id, bree.id, "employer").is_empty():
		return "the test wants Bree working for Orrin"
	var store = Raids.store_in(w, Places.area(w, "brackenford"))
	Inventory.add(store.storage, "dried_berries", 200)
	w.ledger_change("dried_berries", 200)
	orrin.pos = Places.area(w, "brackenford").get_center()
	w.opinions[Vector2i(orrin.id, bree.id)] = 100.0
	bree.needs["food"] = 80.0
	var before := AI.food_in(defs, bree.inventory)
	Fellowship.provide(w, defs)
	if AI.food_in(defs, bree.inventory) != before:
		return "a fed worker isn't handed food"
	bree.needs["food"] = 20.0
	for i in 5:
		Fellowship.provide(w, defs)
		if AI.food_in(defs, bree.inventory) > before:
			break
	if AI.food_in(defs, bree.inventory) <= before:
		return "a hungry worker is fed by an employer who thinks well of them"
	if _events(w, "provided").is_empty():
		return "it is recorded"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.31 (the player's world: Hale and Tamsin killed by wolves at night, out for firewood).
func nobody_goes_for_wood_after_dark_in_wolf_season() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	var winter_day: int = 3 * int(cal.season_days) + 2
	w.time = winter_day * Clock.DAY + 23 * Clock.HOUR
	if not AI.woods_unsafe(w, defs):
		return "a winter night is no time for the woods"
	w.time = winter_day * Clock.DAY + 12 * Clock.HOUR
	if AI.woods_unsafe(w, defs):
		return "a winter noon is"
	w.time = 1 * Clock.DAY + 23 * Clock.HOUR   # a spring night: no wolves about
	if AI.woods_unsafe(w, defs):
		return "spring nights are safe enough"
	w.time = winter_day * Clock.DAY + 23 * Clock.HOUR
	var hale = _who(w, "Hale")
	hale.tier = 1
	var home := Places.area(w, "homestead")
	hale.pos = Vector2i(home.end.x + 6, home.position.y)
	while not w.map.walkable(hale.pos):
		hale.pos += Vector2i(1, 0)
	hale.action = null
	hale.inventory = hale.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0)) <= 0.0)
	AI._tend_fire(w, defs, hale)
	if hale.action == null or hale.action.type != "walk":
		return "out of doors at night, Hale should head for shelter: %s" % [hale.action]
	var to: Array = hale.action.path[-1]
	return "" if home.has_point(Vector2i(to[0], to[1])) else "...home, not the woods: %s" % [to]


## 0.35 (the player's world, autumn: Tamsin out at 01:36 a little hungry, mauled; out again at
## 03:07 for wood, killed). Every errand keeps to the home area after dark in wolf season;
## out already, they come home; a need past its first stage may still go out.
func no_errand_leaves_home_after_dark_in_wolf_season() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	var winter_day: int = 3 * int(cal.season_days) + 2
	w.time = winter_day * Clock.DAY + 2 * Clock.HOUR
	var hale = _who(w, "Hale")
	hale.tier = 1
	var home := Places.area(w, "homestead")
	var out := Vector2i(home.end.x + 6, home.position.y)
	while not w.map.walkable(out):
		out += Vector2i(1, 0)
	for g in [{"name": "gather_food"}, {"name": "stock_clothes"}, {"name": "idle"}, {"name": "satisfy", "need": "food"}]:
		if not AI.keeps_in(w, defs, hale, g):
			return "after dark in winter, %s should keep Hale in" % g.name
	hale.needs["food"] = 30.0   # past its first stage: hunger won't wait for dawn
	if AI.keeps_in(w, defs, hale, {"name": "satisfy", "need": "food"}):
		return "real hunger may go out"
	for g in [{"name": "raid"}, {"name": "sleep"}, {"name": "come"}]:
		if AI.keeps_in(w, defs, hale, g):
			return "%s isn't an errand" % g.name
	hale.needs["food"] = 100.0
	hale.pos = out
	hale.action = null
	AI.act(w, defs, hale, {"name": "gather_food"})
	if hale.action == null or hale.action.type != "walk" or not home.has_point(Vector2i(hale.action.path[-1][0], hale.action.path[-1][1])):
		return "out at night on an errand, Hale comes home: %s" % [hale.action]
	hale.pos = Vector2i(home.position.x + home.size.x / 2, home.position.y + home.size.y / 2)
	while not w.map.walkable(hale.pos):
		hale.pos += Vector2i(1, 0)
	hale.action = null
	AI.act(w, defs, hale, {"name": "gather_food"})
	if hale.action != null and hale.action.type == "walk" and not home.has_point(Vector2i(hale.action.path[-1][0], hale.action.path[-1][1])):
		return "at home at night, gathering doesn't take Hale out: %s" % [hale.action.path[-1]]
	if AI._keeping_in:
		return "the keep-in flag is left down after acting"
	w.time = winter_day * Clock.DAY + 12 * Clock.HOUR
	if AI.keeps_in(w, defs, hale, {"name": "gather_food"}):
		return "by day, errands go where they go"
	return ""
