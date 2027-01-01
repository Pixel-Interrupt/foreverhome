extends SceneTree
## Companions (0.31, systems/companion.gd): a stray won over by food trusts, then follows its
## person, stands with them in a fight, survives a save, and leaves when unfed.
## tests/test_companion.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Sim := preload("res://sim/sim.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["a_stray_is_won_over_by_food", "a_drifted_stray_shown_at_60_follows", "a_companion_keeps_at_heel_and_stays", "a_companion_stands_with_you", "unfed_it_leaves", "starving_it_is_a_stray_again_and_a_meal_wins_it_back", "a_starving_cat_leaves_too", "a_companion_survives_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _setup() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	var pc := w.pc_entity()
	var spot: Vector2i = pc.pos + Vector2i(3, 0)
	while not w.map.walkable(spot):
		spot += Vector2i(0, 1)
	var dog = Animals.spawn_at(w, defs, "dog", spot)
	Inventory.add(pc.inventory, "dried_meat", 10)
	w.ledger_change("dried_meat", 10)
	return [w, pc, dog]


func _feeds(w, pc, dog, n: int) -> String:
	for i in n:
		dog.pos = pc.pos + Vector2i(2, 0) if w.map.walkable(pc.pos + Vector2i(2, 0)) else pc.pos + Vector2i(0, 2)
		var why := Commands.apply(w, defs, {"type": "toss_food", "target": dog.id})
		if why != "":
			return why
		w.time += Companion.FEED_REST
	return ""


func a_stray_is_won_over_by_food() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	if Companion.trusts(w, defs, dog, pc):
		return "a stray starts wary"
	var why := _feeds(w, pc, dog, 2)
	if why != "":
		return why
	if not Companion.trusts(w, defs, dog, pc) or Companion.keeper(w, dog) != null:
		return "two meals: it trusts, but doesn't follow yet (regard %s)" % Social.opinion(w, dog.id, pc.id)
	why = _feeds(w, pc, dog, 1)
	if why != "":
		return why
	w.time -= Companion.FEED_REST   # (as if straight after that third meal)
	if Commands.apply(w, defs, {"type": "toss_food", "target": dog.id}) == "":
		return "it has just eaten: no more yet"
	w.time += Companion.FEED_REST
	why = _feeds(w, pc, dog, 1)
	if why != "":
		return why
	if Companion.keeper(w, dog) != pc or not dog.persistent:
		return "four meals (60): it follows (regard %s)" % Social.opinion(w, dog.id, pc.id)
	if Inventory.count(pc.inventory, "dried_meat") != 6:
		return "each meal is one item eaten"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.97 (the designer: "it says 'It trusts you (60)... At 60 it would follow you'", and it didn't): their
## stray had drifted half a point between meals, so the fourth came to 59.5, shown as 60. The lines
## are the whole number the sheet shows.
func a_drifted_stray_shown_at_60_follows() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	Social.shift(w, dog.id, pc.id, 44.5)   # three meals of 15 and a day's drift of half a point
	var why := _feeds(w, pc, dog, 1)
	if why != "":
		return why
	var regard := Social.opinion(w, dog.id, pc.id)
	if roundi(regard) != 60:
		return "the setup: regard %s, not shown as 60" % regard
	if Companion.keeper(w, dog) != pc:
		return "shown as 60 (%s), and it doesn't follow" % regard
	return ""


func a_companion_keeps_at_heel_and_stays() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	_feeds(w, pc, dog, 4)
	dog.pos = pc.pos + Vector2i(8, 0) if w.map.walkable(pc.pos + Vector2i(8, 0)) else pc.pos + Vector2i(0, 8)
	for i in 10:
		Animals.ai_tick(w, defs, dog)
	if Combat.dist(dog.pos, pc.pos) > Companion.HEEL:
		return "a companion comes to heel: %s from the player" % Combat.dist(dog.pos, pc.pos)
	dog.born = w.time - 3 * Clock.DAY
	Animals.purge(w, defs)
	return "" if w.entities.has(dog.id) else "a companion isn't purged like a passing animal"


func a_companion_stands_with_you() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	_feeds(w, pc, dog, 4)
	dog.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
	var spot: Vector2i = pc.pos + Vector2i(-2, 0)
	while not w.map.walkable(spot):
		spot += Vector2i(0, 1)
	var wolf = Animals.spawn_at(w, defs, "wolf", spot)
	Combat.engage(w, defs, wolf, pc)
	return "" if int(dog.combat.get("target", -1)) == wolf.id else "the companion should go for the wolf that attacks its person (%s)" % [dog.combat]


func unfed_it_leaves() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	_feeds(w, pc, dog, 4)
	for d in 15:
		w.time += Clock.DAY
		Companion.day(w, defs)
		if Companion.keeper(w, dog) == null:
			break
	if Companion.keeper(w, dog) != null:
		return "unfed for days, it goes its own way (regard %s)" % Social.opinion(w, dog.id, pc.id)
	return "" if w.events.any(func(e): return e.kind == "companion_left") else "its leaving is recorded"


## 1.6 (starving_pets_leave; the designer: "they should both just leave if they're starving and find their own food and
## become strays again"): two days to empty and three starving, however well it thought of its keeper; alive, a stray
## that keeps about where it left them, that a meal wins back; and unfed on, it forgets them in the end.
func starving_it_is_a_stray_again_and_a_meal_wins_it_back() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	_feeds(w, pc, dog, 4)
	Social.shift(w, dog.id, pc.id, 100.0)
	var days := 0
	while Companion.keeper(w, dog) != null and days < 20:
		w.time += Clock.DAY
		days += 1
		Companion.day(w, defs)
	print("   gone after %d days; %s; \"%s\"" % [days, dog.name, load("res://view/event_text.gd").told(w.events.filter(func(e): return e.kind == "companion_left")[-1], w, defs)])
	if days != 5 or not dog.alive or dog.name != "Stray dog" or not dog.persistent or not dog.ai.has("patch"):
		return "five days unfed, it is a stray and about: %d days, %s, %s" % [days, dog.name, dog.ai]
	_feeds(w, pc, dog, 1)
	if Companion.keeper(w, dog) != pc or dog.name != "Dog":
		return "a meal wins it back (regard %s)" % Social.opinion(w, dog.id, pc.id)
	return ""


func a_starving_cat_leaves_too() -> String:
	var Livestock = load("res://sim/systems/livestock.gd")
	var Feral = load("res://sim/systems/feral.gd")
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var home: String = Places.home_id(w, pc)
	var goat = null
	var cat = null
	for kind in ["cat", "goat"]:
		var a = Animals.spawn_at(w, defs, kind, pc.pos)
		a.owner = int(w.place_ids[home])
		a.persistent = true
		a.needs["food"] = 0.0
		a.ai["starving_since"] = w.time
		a.ai["sought"] = 1 << 40
		if kind == "cat":
			cat = a
			a.name = "Mog"
			a.ai["named"] = 1
		else:
			goat = a
	pc.inventory.clear()
	for s in w.structures:
		if s.has("storage"):
			s.storage.clear()
	print("   \"%s\"" % Livestock.state_words(w, defs, cat))
	for h in 71:
		w.time += Clock.HOUR
		Livestock._live(w, defs, cat, Clock.HOUR, false)
	if int(cat.owner) < 0:
		return "it gives them three days"
	for h in 2:
		w.time += Clock.HOUR
		Livestock.hour(w, defs, cat)
	var said: Array = w.events.filter(func(e): return e.kind == "strayed" and int(e.who[0]) == cat.id)
	if not cat.alive or int(cat.owner) >= 0 or not Feral.is_feral(cat) or said.size() != 1 or w.events.any(func(e): return e.kind == "livestock_starved"):
		return "three days starving, a cat is a stray, alive: %s, %s, %s" % [cat.alive, cat.owner, cat.ai]
	print("   \"%s\"; %s" % [load("res://view/event_text.gd").told(said[0], w, defs), load("res://sim/systems/pets.gd").starving(defs, cat)])
	if load("res://sim/systems/pets.gd").starving(defs, cat):
		return "a stray finds its own food"
	if Livestock.leaves_starving(defs, goat) or Livestock.starves_after(defs, goat) != 4.0:
		return "a goat is no pet"
	return ""


func a_companion_survives_a_save() -> String:
	var r := _setup()
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	_feeds(w, pc, dog, 4)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	var d2 = again.entities.get(dog.id)
	if d2 == null or Companion.keeper(again, d2) == null or not d2.persistent:
		return "the companion and its bond are saved"
	Sim.run(again, defs, 3 * Clock.HOUR)
	var p := Invariants.check(again, defs)
	return "" if p.is_empty() else "%s" % [p]
