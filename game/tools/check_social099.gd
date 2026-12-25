extends SceneTree
## 0.99, the designer's social asks of 2026-12-21 (tests/test_social099.py runs it):
##  - chat_wears: the day's first chat with someone counts in full, each more that day half the last,
##    the fourth does nothing until tomorrow ("X is getting a bit tired of talking to you"); villagers alike;
##  - chores_regard: another household's chores, unasked, are a hand lent (water, firewood, food, or
##    their animals' feed put in their store as theirs, not kept for you; their fire fed), under the
##    day's cap; a neighbour village brings a load to one short of firewood or food;
##  - befriend_odds: "Ask to be friends" shows the chance the sim rolls (Social.honour_chance);
##  - asked_to_teach: a village's need (medicine with sick and no healer, smithing with no smith)
##    steers what villagers are taught and ask for; villagers ask each other; a friend asks the player
##    with an offer card, and yes starts the player's lesson.
##   godot --headless --path game --script res://tools/check_social099.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["chats_wear_by_half_each_time", "the_fourth_chat_does_nothing_until_tomorrow", "villagers_chats_wear_the_same",
			"a_worn_chat_survives_a_save",
			"water_stored_as_theirs_is_a_hand_lent", "kept_for_you_is_not_a_hand", "their_fire_fed_is_a_hand_lent",
			"their_animals_feed_is_their_chore", "the_day_s_cap_holds_for_chores", "a_neighbour_brings_firewood",
			"befriend_shows_the_sim_s_chance",
			"a_village_with_sick_and_no_healer_needs_medicine", "need_steers_the_lesson_a_villager_is_given",
			"villagers_ask_each_other_to_teach", "a_friend_asks_the_player_to_teach", "yes_starts_the_player_s_lesson",
			"no_ask_from_someone_not_a_friend"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

## A world (seed 7) with the player beside Hale, everyone fed, Hale with nothing in mind, at noon.
func _pair() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w.time += 12 * Clock.HOUR
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	for e in [pc, hale]:
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
	hale.action = null
	hale.ai["goal"] = "idle"
	pc.pos = hale.pos + Vector2i(1, 0)
	return [w, pc, hale]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _regard(w: World, a, b, v: float) -> void:
	w.opinions[Vector2i(a.id, b.id)] = v


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## Brackenford's store, with the player standing beside it (not their home).
func _at_their_store(w: World, pc) -> Dictionary:
	var area := Places.area(w, "brackenford")
	var store = Places.store(w, defs, _who(w, "Orrin"), area)
	if store == null:
		return {}
	var fp: Array = defs.get_def("structures", store.type).footprint
	pc.pos = Places.free_beside(w, Rect2i(int(store.pos[0]), int(store.pos[1]), int(fp[0]), int(fp[1])), pc.pos)
	return store


func _brackenford(w: World) -> Array:
	return Raids.members(w, "brackenford").filter(func(m): return m.alive and m.kind == "person")


# --- chat_wears -----------------------------------------------------------------------------------

func chats_wear_by_half_each_time() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_regard(w, hale, pc, 0.0)
	_regard(w, pc, hale, 0.0)
	var gains := []
	var practice := []
	for i in 3:
		var before := Social.opinion(w, hale.id, pc.id)
		var sk := float(pc.skills.get("social", 0.0))
		Social.chatted(w, defs, pc.id, hale.id)
		gains.append(Social.opinion(w, hale.id, pc.id) - before)
		practice.append(float(pc.skills.get("social", 0.0)) - sk)
	if float(gains[0]) <= 0.0:
		return "the first chat should warm them: %s" % [gains]
	for i in [1, 2]:
		if absf(float(gains[i]) - float(gains[i - 1]) / 2.0) > 0.001:
			return "each chat that day should count half the last: %s" % [gains]
	if float(practice[0]) > 0.0 and (float(practice[1]) > float(practice[0]) * 0.6 or float(practice[2]) > float(practice[1]) * 0.6):
		return "Social practice should wear the same way: %s" % [practice]
	var recs := _events(w, "chatted")
	if recs.size() != 3 or int(recs[2].data.get("n", 0)) != 3:
		return "three chats recorded, the third saying so: %s" % [recs.map(func(e): return e.data)]
	return _problems(w)


func the_fourth_chat_does_nothing_until_tomorrow() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	Social.chatted(w, defs, pc.id, hale.id)
	if Requests.chat_label(w, pc, hale) != "Chat for a while (counts half)":
		return "the second chat's row says it counts half: %s" % Requests.chat_label(w, pc, hale)
	Social.chatted(w, defs, pc.id, hale.id)
	if Requests.chat_label(w, pc, hale) != "Chat for a while (counts a quarter)":
		return "the third chat's row says it counts a quarter: %s" % Requests.chat_label(w, pc, hale)
	Social.chatted(w, defs, pc.id, hale.id)
	var words := "Hale is getting a bit tired of talking to you."
	var row: Array = []
	for o in Requests.options(w, defs, pc, hale):
		if String(o[0]) == "chat":
			row = o
	if row.is_empty() or String(row[2]) != words:
		return "after three chats the row should say %s: %s" % [words, row]
	var said := Requests.ask(w, defs, pc, hale, "chat")
	if said != words or (pc.action != null and String(pc.action.type) == "chat"):
		return "asking a fourth time should say they're tired and start nothing: %s" % said
	var before := Social.opinion(w, hale.id, pc.id)
	var n_ev := _events(w, "chatted").size()
	Social.chatted(w, defs, pc.id, hale.id)
	if Social.opinion(w, hale.id, pc.id) != before or _events(w, "chatted").size() != n_ev:
		return "a fourth chat should do nothing at all"
	w.time += Clock.DAY
	if Social.tired_of(w, pc, hale) or Requests.chat_label(w, pc, hale) != "Chat for a while":
		return "tomorrow they'd talk again in full"
	Social.chatted(w, defs, pc.id, hale.id)
	if Social.opinion(w, hale.id, pc.id) - before < 2.0:
		return "tomorrow's first chat counts in full: %s" % (Social.opinion(w, hale.id, pc.id) - before)
	return _problems(w)


func villagers_chats_wear_the_same() -> String:
	var t := _pair()
	var w: World = t[0]
	var folk := _brackenford(w)
	if folk.is_empty():
		return "Brackenford wants someone"
	var a = folk[0]
	var b = folk[1]
	_regard(w, a, b, 0.0)
	_regard(w, b, a, 0.0)
	var gains := []
	for i in 4:
		var before := Social.opinion(w, b.id, a.id)
		Social.chatted(w, defs, a.id, b.id)
		gains.append(Social.opinion(w, b.id, a.id) - before)
	if absf(float(gains[1]) - float(gains[0]) / 2.0) > 0.001 or absf(float(gains[2]) - float(gains[0]) / 4.0) > 0.001 or float(gains[3]) != 0.0:
		return "a villager pair wears as the player does (1, 1/2, 1/4, nothing): %s" % [gains]
	if not Social.tired_of(w, a, b) or not Social.tired_of(w, b, a):
		return "both should have talked enough for today"
	return _problems(w)


func a_worn_chat_survives_a_save() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	Social.chatted(w, defs, pc.id, hale.id)
	Social.chatted(w, defs, pc.id, hale.id)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var back = r.get("world")
	if back == null:
		return "the world didn't load back: %s" % r
	var pc2 = back.pc_entity()
	var hale2 = back.entities[hale.id]
	if Social.chats_between(back, pc2, hale2) != 2 or Requests.chat_label(back, pc2, hale2) != "Chat for a while (counts a quarter)":
		return "the day's chats should come back from a save: %d" % Social.chats_between(back, pc2, hale2)
	return ""


# --- chores_regard --------------------------------------------------------------------------------

func water_stored_as_theirs_is_a_hand_lent() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var store := _at_their_store(w, pc)
	if store.is_empty():
		return "Brackenford has no store"
	if Theft.owner(w, defs, store, pc) != "brackenford":
		return "the store should be Brackenford's, not the player's"
	var orrin = _who(w, "Orrin")
	Inventory.add(pc.inventory, "water", 6)
	w.ledger_change("water", 6)
	var before := Social.opinion(w, orrin.id, pc.id)
	var had := Inventory.count(store.storage, "water")
	var why := Commands.apply(w, defs, {"type": "store", "item": "water", "qty": Kindness.CHORE_LOAD, "at": int(store.id)})
	if why != "":
		return why
	if Inventory.count(store.storage, "water") != had + Kindness.CHORE_LOAD:
		return "the water should be in their store"
	if Theft.kept(store, pc, "water") != 0:
		return "stored as theirs, none of it is kept for you"
	var gain := Social.opinion(w, orrin.id, pc.id) - before
	if absf(gain - Kindness.HAND_TEND) > 0.001:
		return "a load of water for them is a full hand (%s), got %s" % [Kindness.HAND_TEND, gain]
	var ev := _events(w, "lent_a_hand")
	if ev.is_empty() or String(ev[-1].data.get("work", "")) != "water" or not bool(ev[-1].data.get("thanked", false)):
		return "the hand should be in the record as water: %s" % [ev.map(func(e): return e.data)]
	# half a load, half a hand
	before = Social.opinion(w, orrin.id, pc.id)
	Inventory.add(pc.inventory, "firewood", 2)
	w.ledger_change("firewood", 2)
	why = Commands.apply(w, defs, {"type": "store", "item": "firewood", "qty": 2, "at": int(store.id)})
	if why != "" and not why.begins_with("The "):
		return why
	if why == "" and absf(Social.opinion(w, orrin.id, pc.id) - before - Kindness.HAND_TEND / 2.0) > 0.001:
		return "two logs (half a load) is half a hand: %s" % (Social.opinion(w, orrin.id, pc.id) - before)
	return _problems(w)


func kept_for_you_is_not_a_hand() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var store := _at_their_store(w, pc)
	if store.is_empty():
		return "Brackenford has no store"
	var orrin = _who(w, "Orrin")
	Inventory.add(pc.inventory, "water", 6)
	w.ledger_change("water", 6)
	# (designer 2026-12-22: water, firewood, food, or feed is always theirs; anything else is kept for you, as since 0.22)
	Inventory.add(pc.inventory, "stone", 4)
	w.ledger_change("stone", 4)
	var before := Social.opinion(w, orrin.id, pc.id)
	var why := Commands.apply(w, defs, {"type": "store", "item": "stone", "qty": 4, "at": int(store.id)})
	if why != "":
		return why
	if Theft.kept(store, pc, "stone") != 4:
		return "stone stored in their store is kept for you (0.22): %d" % Theft.kept(store, pc, "stone")
	if Social.opinion(w, orrin.id, pc.id) != before or not _events(w, "lent_a_hand").is_empty():
		return "what is kept for you is no hand lent"
	# at home, nothing is anyone else's chore (your own store)
	var home_store = Places.store(w, defs, pc, Places.home_area(w, pc))
	if home_store != null:
		var fp: Array = defs.get_def("structures", home_store.type).footprint
		pc.pos = Places.free_beside(w, Rect2i(int(home_store.pos[0]), int(home_store.pos[1]), int(fp[0]), int(fp[1])), pc.pos)
		why = Commands.apply(w, defs, {"type": "store", "item": "water", "qty": 2, "at": int(home_store.id)})
		if why != "" or not _events(w, "lent_a_hand").is_empty():
			return "your own store is no one else's chore: %s" % why
	return _problems(w)


func their_fire_fed_is_a_hand_lent() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var area := Places.area(w, "brackenford")
	var fire = null
	for s in w.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if d.has("burns") and not bool(d.burns.get("magic", false)) and String(d.burns.get("fuel", "")) == "" and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			fire = s
			break
	if fire == null:
		return "Brackenford has no fire"
	var fp: Array = defs.get_def("structures", fire.type).footprint
	pc.pos = Places.free_beside(w, Rect2i(int(fire.pos[0]), int(fire.pos[1]), int(fp[0]), int(fp[1])), pc.pos)
	Inventory.add(pc.inventory, "firewood", 4)
	w.ledger_change("firewood", 4)
	var orrin = _who(w, "Orrin")
	var before := Social.opinion(w, orrin.id, pc.id)
	var why := Commands.apply(w, defs, {"type": "feed_fire", "qty": Kindness.FIRE_LOAD, "fire": int(fire.id), "item": "firewood"})
	if why != "":
		return why
	if absf(Social.opinion(w, orrin.id, pc.id) - before - Kindness.HAND_TEND) > 0.001:
		return "two logs on their fire is a hand lent: %s" % (Social.opinion(w, orrin.id, pc.id) - before)
	var ev := _events(w, "lent_a_hand")
	if ev.is_empty() or String(ev[-1].data.get("work", "")) != "fire":
		return "recorded as their fire fed"
	return _problems(w)


func their_animals_feed_is_their_chore() -> String:
	var t := _pair()
	var w: World = t[0]
	var keeps := ""
	var kind := ""
	for p in w.map.places:
		for a in Livestock.owned(w, String(p.id)):
			if not Livestock.feed_processes(defs, String(a.animal)).is_empty():
				keeps = String(p.id)
				kind = String(a.animal)
				break
		if keeps != "":
			break
	if keeps == "":
		return "no village keeps an animal that eats from the stores"
	var feed := ""
	for pid in Livestock.feed_processes(defs, kind):
		for i in defs.get_def("processes", pid).get("inputs", []):
			var props: Dictionary = defs.get_def("items", String(i.item)).get("properties", {})
			if float(props.get("fuel", 0.0)) <= 0.0:
				feed = String(i.item)
	if feed == "":
		return "the %s eats nothing from a store" % kind
	if Kindness.chore_of(w, defs, keeps, feed) != "fodder":
		return "%s in %s's store is feeding their %s: %s" % [feed, keeps, kind, Kindness.chore_of(w, defs, keeps, feed)]
	if Kindness.chore_of(w, defs, keeps, "water") != "water" or Kindness.chore_of(w, defs, keeps, "firewood") != "firewood":
		return "water and firewood are their own chores"
	if Kindness.chore_of(w, defs, keeps, "firewood") == "" or Kindness.chore_of(w, defs, keeps, "stone") != "":
		return "stone is no chore (a gift of goods): %s" % Kindness.chore_of(w, defs, keeps, "stone")
	return ""


func the_day_s_cap_holds_for_chores() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var store := _at_their_store(w, pc)
	if store.is_empty():
		return "Brackenford has no store"
	var orrin = _who(w, "Orrin")
	Inventory.add(pc.inventory, "water", 40)
	w.ledger_change("water", 40)
	var before := Social.opinion(w, orrin.id, pc.id)
	for i in 8:
		Commands.apply(w, defs, {"type": "store", "item": "water", "qty": 4, "at": int(store.id)})
	var gain := Social.opinion(w, orrin.id, pc.id) - before
	if gain > Kindness.HAND_DAY_CAP + 0.001 or gain < Kindness.HAND_DAY_CAP - 0.001:
		return "a day's chores earn the day's cap and no more (%s): %s" % [Kindness.HAND_DAY_CAP, gain]
	var last: Dictionary = _events(w, "lent_a_hand")[-1]
	if bool(last.data.get("thanked", true)):
		return "past the cap the hand is unthanked (\"That's enough help for one day\")"
	return _problems(w)


func a_neighbour_brings_firewood() -> String:
	var t := _pair()
	var w: World = t[0]
	var area := Places.area(w, "brackenford")
	for s in Places.stores(w, defs, area):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("fuel", 0.0)) > 0.0:
				w.ledger_change(String(st.item), -int(st.qty))
				Inventory.take(s.storage, String(st.item), int(st.qty))
	# plenty of firewood and food in every other village's stores
	for p in w.map.places:
		var pid := String(p.id)
		if pid == "brackenford" or not w.place_ids.has(pid):
			continue
		var ss: Array = Places.stores(w, defs, Places.area(w, pid))
		if not ss.is_empty():
			Inventory.add(ss[0].storage, "firewood", 20)
			w.ledger_change("firewood", 20)
	var c: Dictionary = defs.config.services
	var had_reach = c.get("npc_reach")
	c["npc_reach"] = 100000
	var got := false
	for i in 40:
		Kindness.neighbourly(w, defs, "brackenford")
		if not _events(w, "lent_a_hand").is_empty():
			got = true
			break
	c["npc_reach"] = had_reach
	if not got:
		return "a neighbour should bring firewood to a village with none"
	var ev: Dictionary = _events(w, "lent_a_hand")[-1]
	var helper = w.entities[int(ev.who[0])]
	if String(ev.data.get("work", "")) != "firewood" or Places.home_id(w, helper) == "brackenford" or helper.id == w.pc:
		return "a villager of another village, with firewood: %s" % [ev]
	if Places.food_at(w, defs, area, "fuel") < Kindness.CHORE_LOAD:
		return "the load should be in Brackenford's stores"
	return _problems(w)


# --- befriend_odds --------------------------------------------------------------------------------

func befriend_shows_the_sim_s_chance() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var orrin = _who(w, "Orrin")
	pc.pos = orrin.pos + Vector2i(1, 0)
	orrin.action = null
	for b in Social.bonds_between(w, pc.id, orrin.id, "friend"):
		w.bonds.erase(b)
	w.touch_bonds()
	for pair in [[20.0, "Ask to be friends"], [30.0, "Ask to be friends (65% chance)"], [40.0, "Ask to be friends (70% chance)"],
			[90.0, "Ask to be friends (95% chance)"], [100.0, "Ask to be friends (97% chance)"]]:
		_regard(w, orrin, pc, float(pair[0]))
		var row: Array = []
		for o in Requests.options(w, defs, pc, orrin):
			if String(o[0]) == "befriend":
				row = o
		if row.is_empty() or String(row[1]) != String(pair[1]):
			return "at regard %d the row should read %s: %s" % [int(pair[0]), pair[1], row]
		if float(pair[0]) >= 30.0 and Requests.befriend_chance(w, pc, orrin) != roundi(100.0 * Social.honour_chance(w, orrin.id, pc.id)):
			return "the chance shown is the one the ask rolls"
	return ""


# --- asked_to_teach -------------------------------------------------------------------------------

## Brackenford with nobody of it knowing medicine, and one of it hurt.
func _sick_brackenford(w: World) -> Array:
	var folk := _brackenford(w)
	for o in folk:
		o.skills.erase("medicine")
		o.learning.erase("medicine")
	var inj: String = defs.ids("injuries")[0]
	folk[-1].injuries.append({"id": inj, "since": w.time - Clock.HOUR, "treated": false})
	return folk


func a_village_with_sick_and_no_healer_needs_medicine() -> String:
	var t := _pair()
	var w: World = t[0]
	var folk := _brackenford(w)
	for o in folk:
		o.skills.erase("medicine")
		o.skills.erase("smithing")
	var needs := Fellowship.village_needs(w, defs, "brackenford")
	if needs.has("medicine"):
		return "nobody sick: medicine isn't needed yet: %s" % needs
	if String(needs.get("smithing", "")) != "none":
		return "no smith: smithing is needed: %s" % needs
	var w2: World = _pair()[0]
	_sick_brackenford(w2)
	var needs2 := Fellowship.village_needs(w2, defs, "brackenford")
	if String(needs2.get("medicine", "")) != "sick":
		return "someone hurt and no healer: medicine is needed: %s" % needs2
	var o = _brackenford(w2)[0]
	if Fellowship.need_mult(w2, defs, o, "medicine") != Fellowship.NEED_MULT or Fellowship.need_mult(w2, defs, o, "cooking") != 1.0:
		return "a needed skill counts NEED_MULT in what they want, others as before"
	var want := Fellowship.wanted(w2, defs, o)
	if want.is_empty() or String(want[1]) not in ["sick", "none"]:
		return "the first thing they'd ask for is what their village needs: %s" % [want]
	return ""


func need_steers_the_lesson_a_villager_is_given() -> String:
	var t := _pair()
	var w: World = t[0]
	var folk := _sick_brackenford(w)
	if folk.is_empty():
		return "Brackenford wants someone"
	var teacher = folk[0]
	var student = folk[1]
	teacher.skills["medicine"] = 3.0   # knows it, not yet a healer (Leanings.USEFUL)
	for sk in ["magic", "smithing", "oaksinging"]:
		teacher.skills.erase(sk)
	student.skills.erase("medicine")
	var what := Fellowship.lesson_for(w, defs, teacher, student, -1.0)
	if String(what.get("skill", "")) != "medicine":
		return "a village with sick and no healer: the lesson is medicine, taken up: %s" % what
	return ""


func villagers_ask_each_other_to_teach() -> String:
	var t := _pair()
	var w: World = t[0]
	var folk := _sick_brackenford(w)
	if folk.is_empty():
		return "Brackenford wants someone"
	# (the teacher a friend from another village: one of Brackenford knowing it would be its healer)
	var teacher = t[2]
	var student = folk[0]
	teacher.skills["medicine"] = 3.0
	if Social.bonds_between(w, student.id, teacher.id, "friend").is_empty():
		Social.form(w, "friend", student.id, teacher.id)
	_regard(w, student, teacher, 40.0)
	_regard(w, teacher, student, 60.0)
	var people := [student, teacher]
	var groups := Fellowship._groups(w, people)
	var asked: Array = []
	for i in 300:
		Fellowship._asked_lessons(w, defs, people, groups, {}, null, {})
		asked = _events(w, "asked_to_teach").filter(func(e): return int(e.who[0]) == student.id)
		if asked.any(func(e): return int(e.data.get("yes", 0)) == 1):
			break
	if asked.is_empty():
		return "in 300 days the student never asked"
	var yes: Array = asked.filter(func(e): return int(e.data.get("yes", 0)) == 1)
	if yes.is_empty():
		return "a teacher who thinks 60 of them should say yes sometimes"
	if int(yes[0].who[1]) != teacher.id or String(yes[0].data.get("skill", "")) != "medicine" or String(yes[0].data.get("why", "")) != "sick":
		return "the ask should be medicine, of the one who knows it, for the sick at home: %s" % [yes[0]]
	if float(student.learning.get("medicine", 0.0)) <= 0.0 and not student.skills.has("medicine"):
		return "a yes is the evening's lesson: hours toward medicine"
	if _events(w, "taught").filter(func(e): return int(e.who[0]) == teacher.id and int(e.who[1]) == student.id).is_empty():
		return "the lesson should be recorded as taught"
	return _problems(w)


## Orrin, a friend of the player beside them, Brackenford sick with no healer, the player a healer.
func _friend_asks() -> Array:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	_sick_brackenford(w)
	var orrin = _who(w, "Orrin")
	orrin.action = null
	orrin.ai.erase("commit")
	orrin.ai.erase("offered_at")
	pc.pos = orrin.pos + Vector2i(1, 0)
	pc.skills["medicine"] = 25.0
	pc.ai.erase("offer")
	_regard(w, orrin, pc, 40.0)
	if Social.bonds_between(w, pc.id, orrin.id, "friend").is_empty():
		Social.form(w, "friend", orrin.id, pc.id)
	return [w, pc, orrin]


func a_friend_asks_the_player_to_teach() -> String:
	var t := _friend_asks()
	var w: World = t[0]
	var pc = t[1]
	var orrin = t[2]
	var learn: Dictionary = {}
	for o in Offers.candidates(w, defs, orrin):
		if String(o.get("what", "")) == "learn":
			learn = o
	if learn.is_empty():
		return "a friend whose village is sick with no healer asks the player, a healer, to teach medicine: %s" % [Offers.candidates(w, defs, orrin)]
	if String(learn.skill) != "medicine" or String(learn.key) != "skill:medicine" or String(learn.why) != "sick":
		return "the ask: medicine, from scratch, for the sick: %s" % learn
	Offers.make(w, defs, orrin, learn)
	var words := Offers.words(w, defs, pc.ai.offer)
	if words != "Orrin asks you to teach them medicine: Brackenford has sick and no healer.":
		return "the card's words: %s" % words
	if Offers.key_of(pc.ai.offer) != "learn:medicine":
		return "its kind for the declines in a row: %s" % Offers.key_of(pc.ai.offer)
	# below the level to teach, nobody asks
	var t2 := _friend_asks()
	t2[1].skills["medicine"] = 5.0
	if Offers.candidates(t2[0], defs, t2[2]).any(func(o): return String(o.get("what", "")) == "learn"):
		return "the player must be able to teach it (level %d)" % 20
	return ""


func yes_starts_the_player_s_lesson() -> String:
	var t := _friend_asks()
	var w: World = t[0]
	var pc = t[1]
	var orrin = t[2]
	var learn: Dictionary = {}
	for o in Offers.candidates(w, defs, orrin):
		if String(o.get("what", "")) == "learn":
			learn = o
	if learn.is_empty():
		return "no ask"
	Offers.make(w, defs, orrin, learn)
	var why := Commands.apply(w, defs, {"type": "answer", "accept": true})
	if why != "":
		return why
	if pc.action == null or String(pc.action.type) != "tutor" or String(pc.action.get("key", "")) != "skill:medicine" or int(pc.action.student) != orrin.id:
		return "yes is the player's lesson in medicine: %s" % [pc.action]
	if orrin.action == null or String(orrin.action.type) != "chat" or int(orrin.action.with) != pc.id:
		return "the student stands with the player for it: %s" % [orrin.action]
	if _events(w, "offer_accepted").is_empty():
		return "accepted, on the record"
	# declined three times, it rests
	var t2 := _friend_asks()
	var w2: World = t2[0]
	for i in 3:
		var l2: Dictionary = {}
		for o in Offers.candidates(w2, defs, t2[2]):
			if String(o.get("what", "")) == "learn":
				l2 = o
		if l2.is_empty():
			return "the ask should stand until declined three times (%d)" % i
		Offers.make(w2, defs, t2[2], l2)
		Commands.apply(w2, defs, {"type": "answer", "accept": false})
		t2[2].ai.erase("offered_at")
		t2[1].ai.erase("offer_quiet")   # (1.0.1: an answered offer quiets the next for a while: Offers._quiet)
	if Offers.candidates(w2, defs, t2[2]).any(func(o): return String(o.get("what", "")) == "learn"):
		return "three noes in a row put the ask to rest"
	return ""


func no_ask_from_someone_not_a_friend() -> String:
	var t := _friend_asks()
	var w: World = t[0]
	var pc = t[1]
	var orrin = t[2]
	for b in Social.bonds_between(w, pc.id, orrin.id, "friend"):
		w.bonds.erase(b)
	w.touch_bonds()
	if Offers.candidates(w, defs, orrin).any(func(o): return String(o.get("what", "")) == "learn"):
		return "only friends ask the player to teach them"
	return ""
