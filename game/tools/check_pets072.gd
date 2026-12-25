extends SceneTree
## 0.72: pets come to you when they're hungry (sim/systems/pets.gd; playtest: "I forgot to feed my
## cat and it died - let's have the cat walk up to and around you when it's hungry, and then if it's
## starving get it to meow at you in a talk dialogue with some 'maybe it's hungry' text. Do it for
## dogs too, and any other pets we add"). A hungry cat comes to the player and stays round them; a
## fed one doesn't; a starving one calls once a spell (again after its hours), never in a fight;
## Feed it feeds it, from the pack or the stores at home, and fixes its hunger; a dog has its own
## words and is fed the companion's way; a village's hungry cat goes to its own people, who feed it
## when it calls; a kind made a pet in the data alone gets all of it. tests/test_pets072.py runs it.
##   godot --headless --path game --script res://tools/check_pets072.gd -- [--only name]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Pets := preload("res://sim/systems/pets.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs

const NAMES := ["a_hungry_cat_comes_to_the_player_and_goes_round", "a_fed_cat_does_not_come", "a_cat_away_from_home_does_not_seek",
		"a_starving_cat_calls_once", "not_in_a_fight_nor_asleep", "feed_it_feeds_it", "feed_it_from_the_stores_at_home",
		"nothing_to_feed_it_says_so", "a_dog_uses_its_own_words", "a_villagers_hungry_cat_goes_to_its_keeper",
		"a_villager_feeds_a_starving_cat_that_calls", "any_pet_from_the_data", "the_words",
		"a_hungry_dog_eats_from_the_stores_near_its_keeper", "cats_and_dogs_eat_salted_meat_and_fish"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names: Array = NAMES.duplicate()
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(x): return x == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 400 * Clock.DAY   # (no offers in the way)
	_season(w, 1, 4, 11)
	return w


## `index` 0 spring .. 3 winter, `day_in` days into it, at `hour`.
func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time on a minute at a time, the player standing still, fed, watered and rested.
func _run(w: World, minutes: int, each := Callable()) -> void:
	var pc := w.pc_entity()
	for i in minutes:
		for nid in ["food", "water", "warmth", "rest"]:
			pc.needs[nid] = 100.0
		Sim.run(w, defs, Clock.MINUTE)
		if each.is_valid():
			each.call(i)


func _open(w: World, at: Vector2i) -> Vector2i:
	var p := at
	for i in 40:
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
		p += Vector2i(1, 0) if i % 2 == 0 else Vector2i(0, 1)
	return p


## The player in the middle of home, a cat of home `off` tiles from them.
func _player_and_cat(w: World, off := Vector2i(6, 0), food := 40.0):
	var pc := w.pc_entity()
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, area.get_center())
	pc.action = null
	var cat := Livestock.keep(w, defs, "cat", "homestead", _open(w, pc.pos + off))
	cat.needs["food"] = food
	Tiers.update(w, defs)
	return cat


func _companion_dog(w: World):
	var pc := w.pc_entity()
	var dog = load("res://sim/systems/animals.gd").spawn_at(w, defs, "dog", _open(w, pc.pos + Vector2i(2, 0)))
	_give(w, pc.inventory, "dried_meat", 6)
	for k in 6:
		_go(w, {"type": "toss_food", "target": dog.id})
		w.time += Companion.FEED_REST
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var left := Inventory.count(pc.inventory, "dried_meat")
	Inventory.take(pc.inventory, "dried_meat", left)
	w.ledger_change("dried_meat", -left)
	return dog


## Nothing a cat eats at home or in the household's packs (so nobody feeds it while the check
## watches its calls: the household fishes and hunts, and puts it by).
func _no_cat_food(w: World) -> void:
	var lists: Array = []
	for s in Places.stores(w, defs, Places.area(w, "homestead")):
		lists.append(s.storage)
	for m in Places.members(w, "homestead"):
		lists.append(m.inventory)
	for fp in Livestock.feed_processes(defs, "cat"):
		for inp in defs.get_def("processes", fp).inputs:
			for l in lists:
				var n := Inventory.count(l, String(inp.item))
				if n > 0:
					Inventory.take(l, String(inp.item), n)
					w.ledger_change(String(inp.item), -n)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


# --- scenarios ---------------------------------------------------------------------------------

func a_hungry_cat_comes_to_the_player_and_goes_round() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(7, 0))
	if Combat.dist(cat.pos, pc.pos) < 6:
		return "the cat starts off away from the player: %d" % Combat.dist(cat.pos, pc.pos)
	var reached := [-1]
	_run(w, 15, func(i):
		if reached[0] < 0 and Combat.dist(cat.pos, pc.pos) <= 2:
			reached[0] = i)
	if reached[0] < 0:
		return "the hungry cat came to the player within 15 minutes: %d away" % Combat.dist(cat.pos, pc.pos)
	if int(cat.ai.get("seek", -1)) != pc.id:
		return "it seeks the player (not a housemate): %s" % cat.ai.get("seek", -1)
	var far := [0]
	var seen := {}
	var steps := [0]
	var last := [cat.pos]
	_run(w, 60, func(_i):
		if Combat.dist(cat.pos, pc.pos) > 2:
			far[0] += 1
		if Combat.dist(cat.pos, last[0]) > 2:
			steps[0] += 1
		last[0] = cat.pos
		seen[cat.pos] = true)
	if far[0] > 0:
		return "it stays round the player for an hour: %d minutes further than 2 tiles" % far[0]
	if seen.size() < 4:
		return "it goes round them, not stands: %d tiles in an hour" % seen.size()
	if steps[0] > 0:
		return "no jumps: %d minutes moved more than its pace" % steps[0]
	if not Pets.hungry(defs, cat):
		return "still hungry (nothing has fed it)"
	return _problems(w)


func a_fed_cat_does_not_come() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(7, 0), 90.0)
	var sought := [0]
	_run(w, 60, func(_i):
		if cat.ai.has("seek"):
			sought[0] += 1)
	if sought[0] > 0:
		return "a fed cat doesn't seek the player: %d minutes" % sought[0]
	if Pets.pending(w, defs).size() > 0 or _events(w, "pet_called").size() > 0:
		return "nor calls"
	# Hungry, it comes; fed, it stops.
	cat.needs["food"] = 40.0
	_run(w, 15)
	if int(cat.ai.get("seek", -1)) != pc.id:
		return "hungry, it seeks the player"
	cat.needs["food"] = 100.0
	_run(w, 2)
	if cat.ai.has("seek"):
		return "fed, it stops"
	return _problems(w)


func a_cat_away_from_home_does_not_seek() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(3, 0))
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, Vector2i(area.end.x + Places.OUTSKIRTS + 4, area.get_center().y))   # past the outskirts
	cat.pos = _open(w, Vector2i(area.end.x - 1, area.get_center().y))
	if Combat.dist(cat.pos, pc.pos) > 16:
		return "(set up: the cat within reach: %d)" % Combat.dist(cat.pos, pc.pos)
	_run(w, 5)
	if int(cat.ai.get("seek", -1)) == pc.id:
		return "a cat doesn't follow its keeper off from home"
	return _problems(w)


func a_starving_cat_calls_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
	_run(w, 3)
	var c := Pets.pending(w, defs)
	if c.is_empty() or int(c.animal) != cat.id:
		return "beside the player, starving, it calls on them: %s" % [pc.ai.get("pet_call", {})]
	if _events(w, "pet_called").size() != 1:
		return "one call: %d" % _events(w, "pet_called").size()
	_run(w, 30, func(_i): _no_cat_food(w))
	if _events(w, "pet_called").size() != 1:
		return "not again while it stands: %d" % _events(w, "pet_called").size()
	if _go(w, {"type": "pet_call", "choice": "not_now"}) != "":
		return "Not now: %s" % _go(w, {"type": "pet_call", "choice": "not_now"})
	if pc.ai.has("pet_call"):
		return "Not now puts it by"
	_run(w, 4 * 60, func(_i): _no_cat_food(w))
	if _events(w, "pet_called").size() != 1:
		return "once a starving spell: %d calls in 4 h" % _events(w, "pet_called").size()
	if not Pets.hungry(defs, cat) or int(cat.ai.get("seek", -1)) != pc.id:
		return "it keeps on at them meanwhile: food %.1f, seek %s, %d away, alive %s, pc action %s combat %s break %s tier %d, cat combat %s" % [float(cat.needs.food), cat.ai.get("seek", -1), Combat.dist(cat.pos, pc.pos), cat.alive, pc.action, pc.combat, pc.in_break, pc.tier, cat.combat]
	_run(w, 2 * 60 + 5, func(_i): _no_cat_food(w))
	if _events(w, "pet_called").size() != 2:
		return "again after %d hours: %d calls" % [int(Pets.CALL_AGAIN_HOURS), _events(w, "pet_called").size()]
	# Fed and starving again: a new spell, a call at once.
	_go(w, {"type": "pet_call", "choice": "not_now"})
	cat.needs["food"] = 100.0
	_run(w, 1)
	cat.needs["food"] = 8.0
	_run(w, 2)
	if _events(w, "pet_called").size() != 3:
		return "a new starving spell calls at once: %d" % _events(w, "pet_called").size()
	# An unanswered call goes by itself.
	_run(w, 62)
	if not Pets.pending(w, defs).is_empty():
		return "an unanswered call goes after an hour"
	return _problems(w)


func not_in_a_fight_nor_asleep() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
	pc.combat = {"target": cat.id}
	Pets.tick(w, defs, cat, 2)
	pc.combat = {}
	if int(cat.ai.get("seek", -1)) == pc.id or pc.ai.has("pet_call"):
		return "not to someone in a fight"
	pc.action = {"type": "sleep"}
	Pets.tick(w, defs, cat, 2)
	pc.action = null
	if int(cat.ai.get("seek", -1)) == pc.id or pc.ai.has("pet_call"):
		return "not to someone asleep"
	pc.in_break = true
	Pets.tick(w, defs, cat, 2)
	pc.in_break = false
	if int(cat.ai.get("seek", -1)) == pc.id or pc.ai.has("pet_call"):
		return "not to someone in a break"
	var k = w.entities.get(int(cat.ai.get("seek", -1)))
	if k == null or Places.home_id(w, k) != "homestead":
		return "(it goes to a housemate instead)"
	var wolf = load("res://sim/systems/animals.gd").spawn_at(w, defs, "wolf", _open(w, pc.pos + Vector2i(-3, 0)))
	wolf.hostile = true
	Pets.tick(w, defs, cat, 2)
	if pc.ai.has("pet_call"):
		return "nor with a hostile near"
	return ""


func feed_it_feeds_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
	_give(w, pc.inventory, "dried_fish", 2)
	_run(w, 3)
	if Pets.pending(w, defs).is_empty():
		return "it calls"
	var src := Pets.source(w, defs, pc, cat)
	if String(src.get("from", "")) != "pack":
		return "the meal is from the pack: %s" % [src]
	var why := _go(w, {"type": "pet_call", "choice": "feed"})
	if why != "":
		return "Feed it: %s" % why
	if float(cat.needs.food) < 99.0 or Pets.hungry(defs, cat) or cat.ai.has("starving_since"):
		return "fed, its hunger is gone: %.1f" % float(cat.needs.food)
	if Inventory.count(pc.inventory, "dried_fish") != 1:
		return "one dried fish went: %d left" % Inventory.count(pc.inventory, "dried_fish")
	if pc.ai.has("pet_call"):
		return "the call is answered"
	if _events(w, "fed_animal").filter(func(ev): return int(ev.who[0]) == pc.id and int(ev.who[1]) == cat.id).size() != 1:
		return "fed_animal recorded"
	var sought := [0]
	_run(w, 30, func(_i):
		if cat.ai.has("seek"):
			sought[0] += 1)
	if sought[0] > 0:
		return "fed, it goes about its business"
	cat.pos = pc.pos + Vector2i(1, 0)   # 0.91.1: its half hour's ambling (four ways now) may take it past arm's reach
	if _go(w, {"type": "feed_pet", "animal": cat.id}) != "They aren't hungry.":
		return "a fed cat isn't fed again: %s" % _go(w, {"type": "feed_pet", "animal": cat.id})
	return _problems(w)


## 1.0.1 (playtest: "Cats and dogs should be able to eat salted meat and salted fish").
func cats_and_dogs_eat_salted_meat_and_fish() -> String:
	for item in ["salted_meat", "salted_fish"]:
		var w := _world()
		var pc := w.pc_entity()
		var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
		_no_cat_food(w)
		_give(w, pc.inventory, item, 2)
		var why := _go(w, {"type": "feed_pet", "animal": cat.id})
		if why != "":
			return "a cat fed %s: %s" % [item, why]
		if Inventory.count(pc.inventory, item) != 1 or Pets.hungry(defs, cat):
			return "the cat ate one %s (%d left, food %.1f)" % [item, Inventory.count(pc.inventory, item), float(cat.needs.food)]
		var w2 := _world()
		var pc2 := w2.pc_entity()
		var dog = _companion_dog(w2)
		dog.needs["food"] = 8.0
		dog.pos = pc2.pos + Vector2i(1, 0)
		_give(w2, pc2.inventory, item, 2)
		why = _go(w2, {"type": "feed_pet", "animal": dog.id})
		if why != "":
			return "a dog fed %s: %s" % [item, why]
		if Inventory.count(pc2.inventory, item) != 1:
			return "the dog ate one %s" % item
	return ""


func feed_it_from_the_stores_at_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
	var store = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	_give(w, store.storage, "smoked_meat", 2)
	var src := Pets.source(w, defs, pc, cat)
	if String(src.get("from", "")) != "store":
		return "nothing in the pack: from the stores: %s" % [src]
	if _go(w, {"type": "feed_pet", "animal": cat.id}) != "":
		return "feed_pet: %s" % _go(w, {"type": "feed_pet", "animal": cat.id})
	if Pets.hungry(defs, cat) or Inventory.count(store.storage, "smoked_meat") != 1:
		return "fed from the store: food %.0f, %d left" % [float(cat.needs.food), Inventory.count(store.storage, "smoked_meat")]
	# Away from home the stores are out of reach.
	cat.needs["food"] = 8.0
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, Vector2i(area.end.x + Places.OUTSKIRTS + 3, area.get_center().y))
	cat.pos = _open(w, pc.pos + Vector2i(1, 0))
	if not Pets.source(w, defs, pc, cat).is_empty():
		return "away from home, the stores aren't to hand"
	return _problems(w)


func nothing_to_feed_it_says_so() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var cat = _player_and_cat(w, Vector2i(1, 0), 8.0)
	var why := Pets.refusal(w, defs, pc, cat)
	if not why.begins_with("Nothing they eat") or not why.contains("fish"):   # (0.98: a kept cat is "they")
		return "says what it eats: %s" % why
	if _go(w, {"type": "feed_pet", "animal": cat.id}) != why:
		return "the command refuses"
	var orrin = _who(w, "Orrin")
	orrin.pos = _open(w, cat.pos + Vector2i(0, 1))
	_give(w, orrin.inventory, "dried_fish", 1)
	if Pets.refusal(w, defs, orrin, cat) != "They aren't yours to feed.":
		return "not someone else's cat: %s" % Pets.refusal(w, defs, orrin, cat)
	return ""


## Nothing a dog eats in the home's stores (0.98: else a hungry dog fetches its own meal there).
func _no_dog_food(w: World) -> void:
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for item in defs.get_def("animals", "dog").tames.eats:
			var n := Inventory.count(st.storage, String(item))
			if n > 0:
				Inventory.take(st.storage, String(item), n)
				w.ledger_change(String(item), -n)


## 0.98 (the designer: "companion/tame cats and dogs should feed themselves from huts/storehouses/root
## cellars... if I'm too far away she doesn't go and then when I come within say 6 tiles she runs off,
## eats, runs back"): hungry, with its keeper within 6 tiles of a home store holding meat, the dog goes
## and eats one; fed for the day, no regard won; far from home it goes round its keeper as before.
func a_hungry_dog_eats_from_the_stores_near_its_keeper() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, area.get_center())
	var dog = _companion_dog(w)
	if Companion.keeper(w, dog) != pc:
		return "(set up: the dog follows the player)"
	_no_dog_food(w)
	var store = Places.stores(w, defs, area)[0]
	_give(w, store.storage, "dried_meat", 2)
	pc.pos = _open(w, Vector2i(int(store.pos[0]), int(store.pos[1])) + Vector2i(0, 3))
	dog.pos = _open(w, pc.pos + Vector2i(4, 0))
	dog.needs["food"] = 40.0
	dog.ai["fed_day"] = Clock.day(w.time) - 3
	var regard: float = load("res://sim/systems/social.gd").opinion(w, dog.id, pc.id)
	Tiers.update(w, defs)
	var went := [false]
	_run(w, 30, func(_i): if int(dog.ai.get("larder", -1)) == store.id: went[0] = true)
	if not went[0]:
		return "the hungry dog set out for the store"
	if Inventory.count(store.storage, "dried_meat") != 1 or Pets.hungry(defs, dog):
		return "it ate one from the store: %d left, food %.0f" % [Inventory.count(store.storage, "dried_meat"), float(dog.needs.food)]
	if int(dog.ai.get("fed_day", -1)) != Clock.day(w.time):
		return "a meal from the stores counts as fed today"
	if absf(load("res://sim/systems/social.gd").opinion(w, dog.id, pc.id) - regard) > 1.0:
		return "it wins no regard by feeding itself: %.1f -> %.1f" % [regard, load("res://sim/systems/social.gd").opinion(w, dog.id, pc.id)]
	if _events(w, "fed_itself").filter(func(ev): return int(ev.who[0]) == dog.id).is_empty():
		return "its meal is told"
	_run(w, 20)
	if Combat.dist(dog.pos, pc.pos) > Companion.HEEL + 1:
		return "and then it is back at heel: %d away" % Combat.dist(dog.pos, pc.pos)
	# Too far from home, it goes round its keeper instead.
	pc.pos = _open(w, Vector2i(area.end.x + Places.OUTSKIRTS + 8, area.get_center().y))
	dog.pos = _open(w, pc.pos + Vector2i(4, 0))
	dog.needs["food"] = 40.0
	Tiers.update(w, defs)
	_run(w, 8)
	if Inventory.count(store.storage, "dried_meat") != 1 or dog.ai.has("larder"):
		return "far from home it doesn't go for the stores"
	if int(dog.ai.get("seek", -1)) != pc.id:
		return "far from home it goes round its keeper: seek %s" % dog.ai.get("seek", -1)
	return _problems(w)


func a_dog_uses_its_own_words() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, area.get_center())
	var dog = _companion_dog(w)
	_no_dog_food(w)   # (0.98: else it goes to the stores)
	if Companion.keeper(w, dog) != pc or not Pets.is_pet(w, defs, dog):
		return "(set up: the dog follows the player)"
	dog.pos = _open(w, pc.pos + Vector2i(5, 0))
	dog.needs["food"] = 40.0
	Tiers.update(w, defs)
	_run(w, 6)
	if int(dog.ai.get("seek", -1)) != pc.id or Combat.dist(dog.pos, pc.pos) > 2:
		return "a hungry dog goes round its keeper: %s, %d away" % [dog.ai.get("seek", -1), Combat.dist(dog.pos, pc.pos)]
	dog.needs["food"] = 8.0
	_run(w, 2)
	var c := Pets.pending(w, defs)
	if c.is_empty() or int(c.animal) != dog.id:
		return "starving, it calls"
	var words := Pets.call_words(defs, dog)
	if words != "The dog whines and barks at you, over and over.":
		return "in its own words: %s" % words
	if Pets.sound(defs, "dog") != "Woof!" or Pets.sound(defs, "cat") != "Meow!":
		return "its own sound"
	var cat := Livestock.keep(w, defs, "cat", "homestead", _open(w, pc.pos + Vector2i(-2, 0)))
	if Pets.call_words(defs, cat) != "The cat meows at you, over and over.":
		return "and a cat's: %s" % Pets.call_words(defs, cat)
	if _go(w, {"type": "pet_call", "choice": "feed"}) == "":
		return "nothing it eats in the pack: no feeding"
	_give(w, pc.inventory, "raw_meat", 1)
	if _go(w, {"type": "pet_call", "choice": "feed"}) != "":
		return "Feed it: %s" % _go(w, {"type": "pet_call", "choice": "feed"})
	if Pets.hungry(defs, dog) or int(dog.ai.get("fed_day", -1)) != Clock.day(w.time):
		return "the dog is fed as a companion: food %.0f, fed_day %s" % [float(dog.needs.food), dog.ai.get("fed_day", -1)]
	# From the stores at home too.
	dog.needs["food"] = 8.0
	dog.ai.erase("fed_at")
	var store = Places.stores(w, defs, area)[0]
	_give(w, store.storage, "dried_fish", 1)
	if _go(w, {"type": "feed_pet", "animal": dog.id}) != "" or Inventory.count(store.storage, "dried_fish") != 0:
		return "a dog fed from the stores at home"
	return _problems(w)


func a_villagers_hungry_cat_goes_to_its_keeper() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	pc.pos = _open(w, area.get_center() + Vector2i(0, 4))
	Tiers.update(w, defs)
	var members := Places.members(w, "brackenford").filter(func(m): return m.tier == 1)
	if members.is_empty():
		return "(set up: Brackenford's people in the bubble)"
	var keeper = members[0]
	keeper.pos = _open(w, area.get_center())
	var cat := Livestock.keep(w, defs, "cat", "brackenford", _open(w, keeper.pos + Vector2i(6, 0)))
	cat.needs["food"] = 40.0
	var came := [false]
	_run(w, 20, func(_i):
		var k = w.entities.get(int(cat.ai.get("seek", -1)))
		if k != null and Combat.dist(k.pos, cat.pos) <= 2:
			came[0] = true)
	var k = w.entities.get(int(cat.ai.get("seek", -1)))
	if k == null or Places.home_id(w, k) != "brackenford":
		return "it seeks one of its own household: %s" % [k.name if k != null else "nobody"]
	if not came[0]:
		return "and comes round them: %d away" % Combat.dist(k.pos, cat.pos)
	if pc.ai.has("pet_call") or int(cat.ai.get("seek", -1)) == pc.id:
		return "never the player"
	return _problems(w)


func a_villager_feeds_a_starving_cat_that_calls() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	pc.pos = _open(w, area.get_center() + Vector2i(0, 6))
	Tiers.update(w, defs)
	var members := Places.members(w, "brackenford").filter(func(m): return m.tier == 1)
	if members.is_empty():
		return "(set up: Brackenford's people in the bubble)"
	var cat := Livestock.keep(w, defs, "cat", "brackenford", _open(w, members[0].pos + Vector2i(1, 0)))
	cat.needs["food"] = 8.0
	for m in members:
		_give(w, m.inventory, "dried_fish", 1)
	_run(w, 2)
	var called := _events(w, "pet_called")
	if called.size() != 1:
		return "it called on one of them: %d" % called.size()
	if int(called[0].data.get("fed", 0)) != 1 or Pets.hungry(defs, cat):
		return "who fed it at once: %s, food %.0f" % [called[0].data, float(cat.needs.food)]
	var told := EventText.told(called[0], w, defs)
	if not told.contains("who fed it"):
		return "said: %s" % told
	if pc.ai.has("pet_call"):
		return "the player isn't called for it"
	return _problems(w)


## A kind made a pet in the data alone (here the goat, by the tag) comes, calls and is fed.
func any_pet_from_the_data() -> String:
	var gd: Dictionary = defs.get_def("animals", "goat")
	var had: Array = gd.get("tags", []).duplicate()
	gd["tags"] = had + ["pet"]
	var msg := _any_pet()
	gd["tags"] = had
	return msg


func _any_pet() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.area(w, "homestead")
	pc.pos = _open(w, area.get_center())
	var goat := Livestock.keep(w, defs, "goat", "homestead", _open(w, pc.pos + Vector2i(5, 0)))
	_season(w, 3, 4, 11)   # (winter: no grazing)
	goat.needs["food"] = 40.0
	Tiers.update(w, defs)
	_run(w, 10)
	if int(goat.ai.get("seek", -1)) != pc.id or Combat.dist(goat.pos, pc.pos) > 2:
		return "a goat tagged pet comes to the player: %s, %d away" % [goat.ai.get("seek", -1), Combat.dist(goat.pos, pc.pos)]
	goat.needs["food"] = 8.0
	_run(w, 2)
	if Pets.pending(w, defs).is_empty() or Pets.call_words(defs, goat) != "The goat %s." % Pets.CALL:
		return "and calls in the default words: %s" % Pets.call_words(defs, goat)
	_give(w, pc.inventory, "hay", 1)
	if _go(w, {"type": "pet_call", "choice": "feed"}) != "" or Pets.hungry(defs, goat):
		return "fed by its own feed (hay)"
	var plain := Livestock.keep(w, defs, "sheep", "homestead", _open(w, pc.pos + Vector2i(-2, 0)))
	plain.needs["food"] = 8.0
	_run(w, 3)
	if plain.ai.has("seek") or Pets.is_pet(w, defs, plain):
		return "a kind that isn't a pet doesn't"
	return _problems(w)


func the_words() -> String:
	var help := Help.text("livestock", defs)
	if not help.contains("Pets come to you when they're hungry") or not help.contains("cats and dogs"):
		return "Help's Livestock page says pets come to you when hungry: %s" % help.substr(help.find("Pets"), 300)
	for bad in ["0.72", "playtest"]:
		if help.contains(bad):
			return "Help has no versions or provenance: %s" % bad
	return ""
