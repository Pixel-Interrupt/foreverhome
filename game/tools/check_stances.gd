extends SceneTree
## Villagers' stances (0.41, sim/systems/stances.gd): they choose to fit who they are, the
## player can see it and ask for another, and they refuse what isn't them or from someone
## they don't think enough of. tests/test_stances.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Social := preload("res://sim/systems/social.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["the_map_gives_people_a_build", "the_strong_smith_fights_close_and_wont_cast", "a_nimble_slinger_takes_protect_from_a_friend",
			"not_from_someone_they_dont_think_enough_of", "the_timid_wont_go_in_hard", "the_day_settles_stances_and_keeps_what_was_agreed",
			"a_learned_bolt_changes_it_at_once", "an_agreed_stance_survives_a_save", "the_ask_command_needs_you_beside_them"]:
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
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func the_map_gives_people_a_build() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	return "" if int(orrin.attributes.strength) == 13 and orrin.ai.has("map_build") else "Orrin the smith is strong: %s" % [orrin.attributes]


func the_strong_smith_fights_close_and_wont_cast() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	w.opinions[Vector2i(orrin.id, pc.id)] = 95.0
	if Stances.preferred(w, defs, orrin).method != "melee":
		return "Orrin fights close: %s" % [Stances.preferred(w, defs, orrin)]
	var r := Stances.refusal(w, defs, pc, orrin, "aggressive", "magic")
	if not r.contains("no bolt"):
		return "no bolt, however much he likes you: '%s'" % r
	Magic.learn(w, defs, orrin, "firebolt")   # even knowing one, a bolt isn't his way
	orrin.attributes["willpower"] = 8
	r = Stances.refusal(w, defs, pc, orrin, "aggressive", "magic")
	return "" if r.contains("not how I fight") else "a weak bolt isn't his way: '%s' (scores %s)" % [r, Stances.method_scores(defs, orrin)]


func a_nimble_slinger_takes_protect_from_a_friend() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	bree.attributes["dexterity"] = 14
	bree.skills["ranged"] = 4.0
	Inventory.add(bree.inventory, "sling", 1)
	w.ledger_change("sling", 1)
	if Stances.best_method(defs, bree) != "ranged":
		return "a nimble slinger fights at range: %s" % [Stances.method_scores(defs, bree)]
	w.opinions[Vector2i(bree.id, pc.id)] = 60.0
	bree.stance = {"intent": "aggressive", "method": "ranged"}
	var r := Stances.refusal(w, defs, pc, bree, "protect", "ranged")
	if r != "":
		return "a friend asks Protect, ranged: '%s'" % r
	Stances.ask(w, defs, pc, bree, "protect", "ranged")
	return "" if bree.stance.intent == "protect" and bree.ai.has("stance_asked") else "she agreed: %s" % [bree.stance]


func not_from_someone_they_dont_think_enough_of() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 5.0
	var r := Stances.refusal(w, defs, pc, hale, "defensive", "melee")
	return "" if r.contains("won't take your word") else "not liked enough: '%s'" % r


func the_timid_wont_go_in_hard() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	bree.attributes["willpower"] = 8
	bree.attributes["strength"] = 9
	w.opinions[Vector2i(bree.id, pc.id)] = 90.0
	var r := Stances.refusal(w, defs, pc, bree, "aggressive", "melee")
	return "" if r.contains("stomach") else "no nerve: '%s'" % r


func the_day_settles_stances_and_keeps_what_was_agreed() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Stances.day(w, defs)
	var orrin = _who(w, "Orrin")
	var p: Dictionary = Stances.preferred(w, defs, orrin)
	if orrin.stance.intent != p.intent or orrin.stance.method != p.method:
		return "the day gives Orrin his own: %s vs %s" % [orrin.stance, p]
	if pc.stance.get("intent", "defensive") != "defensive":
		return "the player's own is never touched"
	w.opinions[Vector2i(orrin.id, pc.id)] = 80.0
	var other := "subdue" if p.intent != "subdue" else "defensive"
	Stances.ask(w, defs, pc, orrin, other, "melee")
	Stances.day(w, defs)
	if orrin.stance.intent != other:
		return "what he agreed to stands: %s" % [orrin.stance]
	w.opinions[Vector2i(orrin.id, pc.id)] = -10.0
	Stances.day(w, defs)
	return "" if orrin.stance.intent == p.intent and not orrin.ai.has("stance_asked") else "souring on you, back to his own: %s" % [orrin.stance]


func a_learned_bolt_changes_it_at_once() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.attributes["willpower"] = 15
	hale.skills["magic"] = 6.0
	Magic.learn(w, defs, hale, "firebolt")
	Magic.reflex(w, defs, hale)   # (0.41: settled quietly, then any casting goes on)
	return "" if String(hale.stance.get("method", "")) == "magic" else "a strong bolt and the will: magic at once: %s" % [hale.stance]


func an_agreed_stance_survives_a_save() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	w.opinions[Vector2i(orrin.id, pc.id)] = 80.0
	Stances.ask(w, defs, pc, orrin, "subdue", "melee")
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var o2 = null
	for id in r.world.entity_ids():
		if r.world.entities[id].name == "Orrin":
			o2 = r.world.entities[id]
	return "" if o2.stance.intent == "subdue" and o2.ai.has("stance_asked") else "after a save: %s %s" % [o2.stance, o2.ai.keys()]


func the_ask_command_needs_you_beside_them() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var err: String = Commands.apply(w, defs, {"type": "ask_stance", "of": orrin.id, "intent": "defensive", "method": "melee"})
	return "" if err.contains("Walk over") else "from afar: '%s'" % err
