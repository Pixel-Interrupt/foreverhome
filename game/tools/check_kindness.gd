extends SceneTree
## Favours and gifts (0.16, systems/kindness.gd). tests/test_kindness.py runs it.
##   godot --headless --path game --script res://tools/check_kindness.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Codec := preload("res://sim/save/codec.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Farming := preload("res://sim/systems/farming.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Work := preload("res://sim/systems/work.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clothes := preload("res://sim/systems/clothes.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["nothing_to_offer_someone_content", "water_for_the_thirsty", "food_when_going_short_counts_more",
			"the_same_favour_again_counts_little", "wood_for_someone_seeing_to_the_fire", "a_favour_needs_the_goods_and_to_be_near",
			"only_made_things_are_gifts", "a_gift_warms_by_its_worth_and_is_capped", "gifts_wear_thin_and_come_back",
			"kindness_survives_a_save", "materials_for_their_plan", "someone_with_food_feeds_the_weak",
			"a_friend_from_elsewhere_calls", "housemates_do_not_call",
			"what_a_maker_is_short_of", "a_hand_in_their_field", "your_own_field_is_your_own", "neighbours_warm_over_the_years",
			"regard_has_a_floor", "one_rumour_a_day", "a_village_with_plenty_feeds_one_going_short", "food_is_fetched_from_the_store_for_a_stranger",
			"fish_where_there_is_water", "one_cloak_at_a_time", "warmer_clothes_in_the_store_get_worn"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

## A world with the player beside Hale, both fed and watered, Hale with nothing in mind.
func _pair() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	var pc = w.pc_entity()
	var hale = null
	for id in w.entity_ids():
		if w.entities[id].name == "Hale":
			hale = w.entities[id]
	for e in [pc, hale]:
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
	hale.action = null
	hale.ai["goal"] = "idle"
	pc.pos = hale.pos + Vector2i(1, 0)
	return [w, pc, hale]


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _ids(list: Array) -> Array:
	return list.map(func(f): return f.id)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


# --- scenarios ------------------------------------------------------------------------

func nothing_to_offer_someone_content() -> String:
	var t := _pair()
	_give(t[0], t[1], "water", 4)
	var fs := Kindness.favours(t[0], defs, t[1], t[2])
	if not fs.is_empty():
		return "someone fed, watered and idle needs nothing, got %s" % [_ids(fs)]
	if _go(t[0], {"type": "favour", "of": t[2].id, "what": "water"}) == "":
		return "a favour nobody needs should be refused"
	return ""


func water_for_the_thirsty() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	hale.needs["water"] = 60.0
	_give(w, pc, "water", 6)
	if not "water" in _ids(Kindness.favours(w, defs, pc, hale)):
		return "water should be on offer to someone thirsty"
	var before := Social.opinion(w, hale.id, pc.id)
	var why := _go(w, {"type": "favour", "of": hale.id, "what": "water"})
	if why != "":
		return why
	if float(hale.needs["water"]) <= 60.0:
		return "they should have drunk it (water %s)" % hale.needs["water"]
	if Inventory.count(pc.inventory, "water") >= 6:
		return "the water should have left the pack"
	var gain := Social.opinion(w, hale.id, pc.id) - before
	if gain < Kindness.FAVOUR_ERRAND - 0.01:
		return "they should think more of you (%s)" % gain
	if w.events.filter(func(ev): return ev.kind == "favour").size() != 1:
		return "the favour should be recorded"
	return _problems(w)


func food_when_going_short_counts_more() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	hale.needs["food"] = 65.0  # peckish (hungry from 70 since 0.35)
	_give(w, pc, "berries", 30)
	var before := Social.opinion(w, hale.id, pc.id)
	if _go(w, {"type": "favour", "of": hale.id, "what": "food"}) != "":
		return "couldn't feed someone peckish"
	var mild := Social.opinion(w, hale.id, pc.id) - before
	var t2 := _pair()
	t2[2].needs["food"] = 30.0  # weak from hunger
	_give(t2[0], t2[1], "berries", 30)
	before = Social.opinion(t2[0], t2[2].id, t2[1].id)
	if _go(t2[0], {"type": "favour", "of": t2[2].id, "what": "food"}) != "":
		return "couldn't feed someone weak from hunger"
	var deep: float = Social.opinion(t2[0], t2[2].id, t2[1].id) - before
	if not (deep > mild and mild > 0.0):
		return "feeding the weak should count for more than the peckish: %s vs %s" % [deep, mild]
	if float(t2[2].needs["food"]) < 60.0:
		return "they should have eaten well (food %s)" % t2[2].needs["food"]
	return _problems(t2[0])


func the_same_favour_again_counts_little() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_give(w, pc, "water", 12)
	hale.needs["water"] = 60.0
	var o0 := Social.opinion(w, hale.id, pc.id)
	_go(w, {"type": "favour", "of": hale.id, "what": "water"})
	var first := Social.opinion(w, hale.id, pc.id) - o0
	hale.needs["water"] = 60.0
	w.time += Clock.HOUR
	o0 = Social.opinion(w, hale.id, pc.id)
	if _go(w, {"type": "favour", "of": hale.id, "what": "water"}) != "":
		return "a second favour should still be taken"
	var second := Social.opinion(w, hale.id, pc.id) - o0
	if second >= first * 0.5 or second <= 0.0:
		return "the same favour within half a day should count for little: %s then %s" % [first, second]
	hale.needs["water"] = 60.0
	w.time += Clock.DAY
	o0 = Social.opinion(w, hale.id, pc.id)
	_go(w, {"type": "favour", "of": hale.id, "what": "water"})
	var later := Social.opinion(w, hale.id, pc.id) - o0
	return "" if later >= first - 0.01 else "a day later it should count in full again: %s vs %s" % [later, first]


func wood_for_someone_seeing_to_the_fire() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_give(w, pc, "firewood", 3)
	if "fuel" in _ids(Kindness.favours(w, defs, pc, hale)):
		return "wood isn't wanted by someone idle"
	hale.ai["goal"] = "tend_fire"
	if not "fuel" in _ids(Kindness.favours(w, defs, pc, hale)):
		return "wood should be on offer to someone seeing to the fire"
	var had: int = Inventory.count(hale.inventory, "firewood")
	var before := Social.opinion(w, hale.id, pc.id)
	var why := _go(w, {"type": "favour", "of": hale.id, "what": "fuel"})
	if why != "":
		return why
	if Inventory.count(hale.inventory, "firewood") != had + Kindness.FUEL_QTY or Inventory.count(pc.inventory, "firewood") != 3 - Kindness.FUEL_QTY:
		return "the wood should have changed hands"
	if Social.opinion(w, hale.id, pc.id) <= before:
		return "they should think more of you"
	return _problems(w)


func a_favour_needs_the_goods_and_to_be_near() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	hale.needs["water"] = 50.0
	pc.inventory = []  # nothing to drink of any kind (the test world's ledger isn't checked here)
	var fs := Kindness.favours(w, defs, pc, hale).filter(func(f): return f.id == "water")
	if fs.is_empty() or fs[0].why == "":
		return "with no water carried the favour should say so"
	var w2 := _pair()
	w2[2].needs["water"] = 50.0
	_give(w2[0], w2[1], "water", 4)
	w2[1].pos = w2[2].pos + Vector2i(5, 0)
	return "" if _go(w2[0], {"type": "favour", "of": w2[2].id, "what": "water"}).contains("Go up to") else "a favour from across the yard should be refused"


func only_made_things_are_gifts() -> String:
	for item in ["berries", "firewood", "water", "roots", "stone"]:
		if defs.has("items", item) and Kindness.giftable(defs, item):
			return "%s was only gathered: not a gift" % item
	for item in ["dried_berries", "mushroom_stew"]:
		if defs.has("items", item) and Kindness.giftable(defs, item):
			return "%s is food: a favour, not a gift" % item
	for item in ["spear", "club", "reed_cape", "torch"]:
		if defs.has("items", item) and not Kindness.giftable(defs, item):
			return "%s is made: it should be a gift" % item
	var t := _pair()
	_give(t[0], t[1], "berries", 5)
	var why := _go(t[0], {"type": "gift", "of": t[2].id, "item": "berries"})
	return "" if why.contains("something made") else "berries as a gift should be refused, got '%s'" % why


func a_gift_warms_by_its_worth_and_is_capped() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_give(w, pc, "club", 1)
	_give(w, pc, "spear", 1)
	var club := Kindness.warmth_of(w, defs, pc, hale, "club")
	var spear := Kindness.warmth_of(w, defs, pc, hale, "spear")
	if not (club > 0.0 and spear >= club and spear <= Kindness.GIFT_MAX):
		return "warmth should follow worth, to a cap: club %s (worth %s), spear %s (worth %s)" % [club, Trade.base_worth(defs, "club"), spear, Trade.base_worth(defs, "spear")]
	var before := Social.opinion(w, hale.id, pc.id)
	var why := _go(w, {"type": "gift", "of": hale.id, "item": "spear"})
	if why != "":
		return why
	if absf(Social.opinion(w, hale.id, pc.id) - before - spear) > 0.01:
		return "the gift should do what it said: %s vs %s" % [Social.opinion(w, hale.id, pc.id) - before, spear]
	if Inventory.count(hale.inventory, "spear") < 1 or Inventory.count(pc.inventory, "spear") != 0:
		return "the spear should have changed hands"
	if w.events.filter(func(ev): return ev.kind == "gift").size() != 1:
		return "the gift should be recorded"
	return _problems(w)


func gifts_wear_thin_and_come_back() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_give(w, pc, "spear", 6)
	var gains := []
	for i in 5:
		var before := Social.opinion(w, hale.id, pc.id)
		if _go(w, {"type": "gift", "of": hale.id, "item": "spear"}) != "":
			return "gift %d was refused" % i
		gains.append(Social.opinion(w, hale.id, pc.id) - before)
	for i in range(1, gains.size()):
		if gains[i] >= gains[i - 1]:
			return "each gift should count for less: %s" % [gains]
	var total := 0.0
	for g in gains:
		total += g
	if total > Requests_FRIEND / 2.0 + 6.0:
		return "five spears shouldn't buy a friendship: %s in all" % total
	w.time += 3 * Kindness.GIFT_FADE_DAYS * Clock.DAY
	var later := Kindness.warmth_of(w, defs, pc, hale, "spear")
	return "" if later > gains[1] else "after a couple of months a gift should mean something again: %s vs %s" % [later, gains]

const Requests_FRIEND := 30.0


func kindness_survives_a_save() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_give(w, pc, "spear", 2)
	_give(w, pc, "water", 6)
	hale.needs["water"] = 60.0
	_go(w, {"type": "gift", "of": hale.id, "item": "spear"})
	_go(w, {"type": "favour", "of": hale.id, "what": "water"})
	var want := Kindness.warmth_of(w, defs, pc, hale, "spear")
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var hale2 = w2.entities[hale.id]
	if absf(Kindness.warmth_of(w2, defs, w2.pc_entity(), hale2, "spear") - want) > 0.001:
		return "the memory of a gift should survive a save"
	if not hale2.ai.get("favours", {}).has("%d:water" % pc.id):
		return "the memory of a favour should survive a save"
	return _problems(w2)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func materials_for_their_plan() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var orrin = _who(w, "Orrin")
	var area := Places.home_area(w, orrin)
	var site := Vector2i(-1, -1)
	for y in range(area.position.y, area.end.y - 2):
		for x in range(area.position.x, area.end.x - 2):
			if site.x < 0 and Building.placement_problem(w, defs, "drying_rack", Vector2i(x, y)) == "":
				site = Vector2i(x, y)
	if site.x < 0:
		return "no room for a plan at Brackenford"
	pc.pos = site + Vector2i(0, -1)
	if _go(w, {"type": "place_plan", "structure": "drying_rack", "x": site.x, "y": site.y}) != "":
		return "couldn't place the plan"
	var pl = w.plans[0]
	pc.pos = orrin.pos + Vector2i(1, 0)
	var mine := Kindness.favours(w, defs, pc, t[2]).filter(func(f): return String(f.id).begins_with("plan:"))
	if not mine.is_empty():
		return "a plan at Brackenford is nothing to Hale"
	var fs := Kindness.favours(w, defs, pc, orrin).filter(func(f): return String(f.id).begins_with("plan:"))
	if fs.is_empty() or fs[0].why == "":
		return "the plan should be listed, wanting what you don't carry"
	_give(w, pc, "poles", 3)
	var before := Social.opinion(w, orrin.id, pc.id)
	var why := _go(w, {"type": "favour", "of": orrin.id, "what": "plan:%d" % int(pl.id)})
	if why != "":
		return why
	if int(pl.delivered.get("poles", 0)) != 3 or Inventory.count(pc.inventory, "poles") != 0:
		return "the poles should be on the plan: %s" % [pl.delivered]
	if Social.opinion(w, orrin.id, pc.id) <= before:
		return "Orrin should think more of you"
	return _problems(w)


func someone_with_food_feeds_the_weak() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	pc.inventory = pc.inventory.filter(func(s): return float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	pc.needs["food"] = 30.0
	hale.inventory = []
	if not Kindness.to_help(w, defs, hale).is_empty():
		return "with nothing to spare there's nothing to give"
	Inventory.add(hale.inventory, "berries", 12)
	var h := Kindness.to_help(w, defs, hale)
	if int(h.get("target", -1)) != pc.id or String(h.get("what", "")) != "food":
		return "Hale, with berries, should think to feed a weak friend: %s" % [h]
	pc.pos = hale.pos + Vector2i(4, 0)
	w.time = (w.time / Clock.DAY) * Clock.DAY + 11 * Clock.HOUR
	hale.ai.erase("idle_until")
	hale.ai.erase("next_think")
	for i in 40:
		Sim.run(w, defs, 60)
		pc.needs["water"] = 100.0
		hale.needs["water"] = 100.0
		hale.needs["food"] = 100.0
		if not _events(w, "favour").is_empty():
			break
	var fav := _events(w, "favour")
	if fav.is_empty():
		return "Hale should have walked over and fed them (goal %s, food %s)" % [hale.ai.get("goal", ""), pc.needs["food"]]
	if int(fav[0].who[0]) == pc.id or int(fav[0].who[1]) != pc.id or float(pc.needs["food"]) <= 30.0:  # (whoever at the homestead got there first)
		return "the favour should be a neighbour's to the player, and eaten: %s, food %s" % [fav[0].who, pc.needs["food"]]
	var giver = w.entities[int(fav[0].who[0])]
	Inventory.add(giver.inventory, "berries", 12)
	if int(Kindness.to_help(w, defs, giver).get("target", -1)) == pc.id:
		return "once from the same person is enough for the day"
	return ""


func _befriend(w: World, a, b) -> void:
	if Social.bonds_between(w, a.id, b.id, "friend").is_empty():
		Social.form(w, "friend", a.id, b.id)
	w.opinions[Vector2i(a.id, b.id)] = 60.0
	w.opinions[Vector2i(b.id, a.id)] = 60.0


func a_friend_from_elsewhere_calls() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	pc.pos = w.map.spawn
	var store = Places.store(w, defs, orrin, Places.home_area(w, orrin))
	Inventory.add(store.storage, "dried_berries", 40)
	w.ledger_change("dried_berries", 40)
	w.time = (w.time / Clock.DAY) * Clock.DAY + 8 * Clock.HOUR
	orrin.ai["calling"] = {"from": w.time + Clock.HOUR, "until": w.time + 10 * Clock.HOUR, "met": false}
	var had: int = Inventory.count(pc.inventory, "dried_berries")
	var o0 := Social.opinion(w, orrin.id, pc.id)
	for i in 9 * 60:
		Sim.run(w, defs, 60)
		for e in [pc, orrin]:
			for n in defs.ids("needs"):
				e.needs[n] = 100.0
		if not _events(w, "visit").is_empty():
			break
	var v := _events(w, "visit")
	if v.is_empty():
		return "Orrin should have reached the homestead and called (at %s, tier %d, goal %s, pc at %s)" % [orrin.pos, orrin.tier, orrin.ai.get("goal", ""), pc.pos]
	if Inventory.count(pc.inventory, "dried_berries") != had + Kindness.PRESENT_QTY:
		return "he should have brought something from the store: %s" % [v[0].data]
	if Social.opinion(w, orrin.id, pc.id) <= o0 - 1.0 or not bool(orrin.ai.calling.met):
		return "the call should warm them"
	var p := _problems(w)
	if p != "":
		return p
	w.time = int(orrin.ai.calling.until)
	for i in 30 * 60:
		Sim.run(w, defs, 60)
		for e in [pc, orrin]:
			for n in defs.ids("needs"):
				e.needs[n] = 100.0
		if not orrin.ai.has("calling") and Places.home_area(w, orrin).has_point(orrin.pos):
			break
	if orrin.ai.has("calling"):
		return "the call should be over"
	if not Places.home_area(w, orrin).has_point(orrin.pos):
		return "Orrin should have gone home (at %s, tier %d, goal %s)" % [orrin.pos, orrin.tier, orrin.ai.get("goal", "")]
	return _problems(w)


func housemates_do_not_call() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	_befriend(w, pc, hale)
	if Places.home_id(w, hale) != Places.home_id(w, pc):
		return ""  # (Hale lives elsewhere in this data: nothing to hold)
	for i in 60:
		w.time += Clock.DAY
		hale.ai.erase("called_at")
		Kindness.day(w, defs)
		if hale.ai.has("calling"):
			return "someone you live with doesn't call on you"
	var orrin = _who(w, "Orrin")
	_befriend(w, pc, orrin)
	for i in 80:
		w.time += Clock.DAY
		orrin.ai.erase("called_at")
		Kindness.day(w, defs)
		if orrin.ai.has("calling"):
			return ""
	return "a friend from Brackenford should decide to call within eighty days"


func what_a_maker_is_short_of() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var pid := AI.clothing_process(defs, hale)
	if pid == "":
		return "no clothing process in the data"
	var d: Dictionary = defs.get_def("processes", pid)
	hale.inventory = []
	if not Kindness.favours(w, defs, pc, hale).filter(func(f): return String(f.id).begins_with("work:")).is_empty():
		return "someone idle is short of nothing"
	hale.ai["goal"] = "stock_clothes"
	var fs := Kindness.favours(w, defs, pc, hale).filter(func(f): return String(f.id).begins_with("work:"))
	if fs.is_empty():
		return "someone gathering for clothes should be short of something"
	var first: Dictionary = d.inputs[0]
	pc.inventory = pc.inventory.filter(func(st): return st.item != first.item)
	_give(w, pc, first.item, int(first.qty) + 2)
	var before := Social.opinion(w, hale.id, pc.id)
	var why := _go(w, {"type": "favour", "of": hale.id, "what": "work:" + pid})
	if why != "":
		return why
	if Inventory.count(hale.inventory, first.item) != int(first.qty) or Inventory.count(pc.inventory, first.item) != 2:
		return "just what they were short of should change hands: %d given" % Inventory.count(hale.inventory, first.item)
	return "" if Social.opinion(w, hale.id, pc.id) > before else "they should think more of you"


## A ripe field of barley at Brackenford, the player beside it: [world, pc, field, store].
func _their_ripe_field() -> Array:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var area := Places.area(w, "brackenford")
	var field = null
	for st in w.structures:
		if Farming.is_field(defs, st) and area.has_point(Vector2i(st.pos[0], st.pos[1])):
			field = st
			break
	if field == null:
		return []
	field["crop"] = {"id": "barley", "sown": w.time - 40 * Clock.DAY, "progress": 999.0, "tended": w.time, "neglect": 0, "failed": ""}
	pc.pos = Places.free_beside(w, Rect2i(field.pos[0], field.pos[1], 1, 1), pc.pos)
	return [w, pc, field, Places.store(w, defs, _who(w, "Orrin"), area)]


func a_hand_in_their_field() -> String:
	var t := _their_ripe_field()
	if t.is_empty():
		return "Brackenford has no field"
	var w: World = t[0]
	var pc = t[1]
	var store = t[3]
	var orrin = _who(w, "Orrin")
	var had_store: int = Inventory.count(store.storage, "barley")
	var had_pack: int = Inventory.count(pc.inventory, "barley")
	var before := Social.opinion(w, orrin.id, pc.id)
	var why := _go(w, {"type": "work", "process": "harvest", "repeat": false})
	if why != "":
		return "couldn't start the harvest: " + why
	for i in 8:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		if pc.action == null:
			break
	if Inventory.count(store.storage, "barley") <= had_store:
		return "the harvest should be in Brackenford's store (%d -> %d; pack %d -> %d)" % [had_store, Inventory.count(store.storage, "barley"), had_pack, Inventory.count(pc.inventory, "barley")]
	if Inventory.count(pc.inventory, "barley") != had_pack:
		return "none of their harvest should be in your pack"
	var gain := Social.opinion(w, orrin.id, pc.id) - before
	if gain < Kindness.HAND_HARVEST - 0.6:  # (less the day's drift, if the day turned)
		return "Orrin should think the better of you: %s" % gain
	if _events(w, "lent_a_hand").is_empty():
		return "the hand lent should be in the record"
	# A day's help is capped.
	for i in 6:
		Kindness.lent_a_hand(w, pc, "brackenford", true)
	if Social.opinion(w, orrin.id, pc.id) - before > Kindness.HAND_DAY_CAP + 0.01:
		return "a day's help should earn no more than the cap: %s" % (Social.opinion(w, orrin.id, pc.id) - before)
	return _problems(w)


func your_own_field_is_your_own() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var fake := {"pos": [pc.pos.x, pc.pos.y]}
	if Kindness.others_field(w, pc, fake) != "":
		return "a field at home is your own"
	var area := Places.area(w, "brackenford")
	fake = {"pos": [area.position.x + 2, area.position.y + 2]}
	if Kindness.others_field(w, pc, fake) != "brackenford":
		return "a field in Brackenford is theirs"
	var orrin = _who(w, "Orrin")
	return "" if Kindness.others_field(w, orrin, fake) == "" else "and Orrin's own"


func neighbours_warm_over_the_years() -> String:
	var t := _pair()
	var w: World = t[0]
	var people := Raids.members(w, "brackenford")
	if people.size() < 2:
		return "Brackenford needs two people"
	var sum0 := 0.0
	for a in people:
		for b in people:
			if a != b:
				sum0 += Social.opinion(w, a.id, b.id)
	for i in 200:
		Kindness.day_step(w, people)
	var sum1 := 0.0
	for a in people:
		for b in people:
			if a != b:
				sum1 += Social.opinion(w, a.id, b.id)
	if sum1 <= sum0 + 50.0:
		return "two hundred days of small kindnesses should show: %s -> %s" % [sum0, sum1]
	Kindness.day_step(w, [people[0]])  # one alone: nothing, and no error
	return ""


# --- 0.24: what the census asked for ---------------------------------------------------------

func regard_has_a_floor() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]       # a housemate
	var orrin = _who(w, "Orrin")   # a friend elsewhere
	var maud = _who(w, "Maud")     # nobody in particular
	_befriend(w, pc, orrin)
	w.opinions[Vector2i(orrin.id, pc.id)] = 50.0
	w.opinions[Vector2i(hale.id, pc.id)] = 40.0
	w.opinions[Vector2i(maud.id, pc.id)] = 40.0
	w.opinions[Vector2i(hale.id, orrin.id)] = -20.0
	for b in Social.bonds_between(w, pc.id, hale.id, "friend"):
		w.bonds.erase(b)
	for i in 300:
		Social.drift(w, defs)
	if Social.opinion(w, orrin.id, pc.id) != Social.FRIEND_FLOOR:
		return "a friend's regard should settle at %s, is %s" % [Social.FRIEND_FLOOR, Social.opinion(w, orrin.id, pc.id)]
	if Places.home_id(w, hale) == Places.home_id(w, pc) and Social.opinion(w, hale.id, pc.id) != Social.HOME_FLOOR:
		return "a housemate's should settle at %s, is %s" % [Social.HOME_FLOOR, Social.opinion(w, hale.id, pc.id)]
	if Social.opinion(w, maud.id, pc.id) != 0.0:
		return "someone with no tie forgets you: %s" % Social.opinion(w, maud.id, pc.id)
	if Social.opinion(w, hale.id, orrin.id) != 0.0:
		return "ill will fades to nothing"
	# Driven below the floor by something done, it stays where it was put.
	w.opinions[Vector2i(orrin.id, pc.id)] = 12.0
	for i in 30:
		Social.drift(w, defs)
	return "" if Social.opinion(w, orrin.id, pc.id) == 12.0 else "below the floor it neither fades nor mends: %s" % Social.opinion(w, orrin.id, pc.id)


func one_rumour_a_day() -> String:
	var t := _pair()
	var w: World = t[0]
	if not Social.rumour_free(w):
		return "a new world has heard nothing yet"
	Social.rumour_told(w)
	if Social.rumour_free(w):
		return "once told, no more today"
	w.time += Clock.DAY - 60
	if Social.rumour_free(w):
		return "not until a day has passed"
	w.time += 120
	if not Social.rumour_free(w):
		return "and then again"
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	Social.rumour_told(w)
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	return "" if Social.rumour_free(r.world) and not Social.rumour_free(r2.world) else "the day's word should survive a save"


func a_village_with_plenty_feeds_one_going_short() -> String:
	var t := _pair()
	var w: World = t[0]
	var rich = Raids.store_in(w, Places.area(w, "brackenford"))
	var poor = Raids.store_in(w, Places.area(w, "eastmere"))
	if rich == null or poor == null:
		return "both villages need a store"
	for ps in Places.stores(w, defs, Places.area(w, "eastmere")):   # 0.38: a village's food is all its stores'
		for st in ps.storage.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -Inventory.take(ps.storage, st.item, 9999).qty)
	Inventory.add(rich.storage, "dried_berries", 600)
	w.ledger_change("dried_berries", 600)
	var before: int = Inventory.count(rich.storage, "dried_berries")
	var east := Raids.members(w, "eastmere")
	var brack := Raids.members(w, "brackenford")
	var o := Social.opinion(w, east[0].id, brack[0].id)
	Kindness.alms(w, defs)
	var ev := _events(w, "alms")
	if ev.size() != 1 or String(ev[0].data.to) != "eastmere" or String(ev[0].data.from) != "brackenford":
		return "Brackenford should send Eastmere food: %s" % [ev]
	if AI.food_in(defs, poor.storage) <= 0.0:
		return "and it should be in Eastmere's store"
	var total_before := AI.food_in(defs, rich.storage) + AI.food_in(defs, poor.storage)
	if Inventory.count(rich.storage, "dried_berries") >= before:
		return "out of Brackenford's"
	if Social.opinion(w, east[0].id, brack[0].id) <= o:
		return "the fed should think the better of the givers"
	Kindness.alms(w, defs)
	if _events(w, "alms").size() != 1:
		return "not again within the rest (and they have some now)"
	# The player's own home neither gives nor is given to.
	var home_store = Raids.store_in(w, Places.area(w, "homestead"))
	for st in home_store.storage.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -Inventory.take(home_store.storage, st.item, 9999).qty)
	w.time += 10 * Clock.DAY
	Kindness.alms(w, defs)
	for e2 in _events(w, "alms"):
		if String(e2.data.to) == "homestead" or String(e2.data.from) == "homestead":
			return "the player's home is the player's to see to"
	return _problems(w)


func food_is_fetched_from_the_store_for_a_stranger() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var orrin = _who(w, "Orrin")
	var store = Places.store(w, defs, orrin, Places.home_area(w, orrin))
	for m in Raids.members(w, "brackenford"):
		m.tier = 1
		m.inventory = m.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
		for n in defs.ids("needs"):
			m.needs[n] = 100.0
	w.ledger = Invariants.count_items(w)
	# The player, weak with hunger and carrying nothing, a few tiles from Orrin, at Brackenford.
	pc.inventory = pc.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	w.ledger = Invariants.count_items(w)
	pc.pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos + Vector2i(4, 0))
	pc.needs["food"] = 30.0
	var h := Kindness.to_help(w, defs, orrin)
	if int(h.get("target", -1)) != pc.id or not bool(h.get("fetch", false)):
		return "Orrin, with a full store and empty hands, should think to fetch something: %s" % [h]
	w.time = (w.time / Clock.DAY) * Clock.DAY + 11 * Clock.HOUR
	for m in Raids.members(w, "brackenford"):
		m.action = null
		m.ai.erase("idle_until")
		m.ai.erase("next_think")
	for i in 90:
		Sim.run(w, defs, 60)
		pc.needs["water"] = 100.0
		pc.needs["food"] = minf(float(pc.needs["food"]), 30.0) if _events(w, "favour").is_empty() else float(pc.needs["food"])
		for m in Raids.members(w, "brackenford"):
			for n in defs.ids("needs"):
				m.needs[n] = 100.0
		if not _events(w, "favour").is_empty():
			break
	var fav := _events(w, "favour")
	if fav.is_empty():
		return "someone of Brackenford should have fetched food and brought it (Orrin: goal %s, at %s)" % [orrin.ai.get("goal", ""), orrin.pos]
	return "" if int(fav[0].who[1]) == pc.id and float(pc.needs["food"]) > 30.0 else "and the player should have eaten: %s" % pc.needs["food"]


func fish_where_there_is_water() -> String:
	var t := _pair()
	var w: World = t[0]
	var pc = t[1]
	var cal: Dictionary = defs.config.calendar
	w.time = (int(cal.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR  # summer
	var spot := Vector2i(-1, -1)
	for y in range(w.map.spawn.y - 40, w.map.spawn.y + 40):
		for x in range(w.map.spawn.x - 40, w.map.spawn.x + 40):
			var p := Vector2i(x, y)
			if spot.x < 0 and w.map.walkable(p) and w.structure_at(p) == null and w.map.has_tag(p + Vector2i(1, 0), "water"):
				spot = p
	if spot.x < 0:
		return "no water near the homestead"
	pc.pos = spot
	if Work.check(w, defs, pc, "catch_fish").why != "":
		return "fishing should be possible beside water in summer: %s" % Work.check(w, defs, pc, "catch_fish").why
	if _go(w, {"type": "work", "process": "catch_fish", "repeat": false}) != "":
		return "couldn't start fishing"
	for i in 3:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
	if Inventory.count(pc.inventory, "raw_fish") < 1:
		return "a round of fishing should land fish"
	w.time = (3 * int(cal.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR  # winter
	if Work.check(w, defs, pc, "catch_fish").why == "":
		return "no fishing in winter"
	return _problems(w)


# --- 0.28: clothes ---------------------------------------------------------------------------

func one_cloak_at_a_time() -> String:
	var t := _pair()
	var hale = t[2]
	hale.inventory = [{"item": "peasant_clothes", "qty": 1, "spoil": 0.0}]
	var base := Needs.carried_property(defs, hale, "insulation")
	hale.inventory.append({"item": "reed_cape", "qty": 1, "spoil": 0.0})
	var cape := Needs.carried_property(defs, hale, "insulation")
	hale.inventory.append({"item": "wool_cloak", "qty": 1, "spoil": 0.0})
	var one := Needs.carried_property(defs, hale, "insulation")
	hale.inventory.append({"item": "hide_cloak", "qty": 1, "spoil": 0.0})
	var two := Needs.carried_property(defs, hale, "insulation")
	if not (cape > base and one > cape and two == one):
		return "a cloak over clothes is warmer, a better cloak warmer still, a second cloak no warmer: %s %s %s %s" % [base, cape, one, two]
	var worn: Dictionary = Needs.worn(defs, hale)
	return "" if String(worn.get("body", "")) == "peasant_clothes" and String(worn.get("cloak", "")) in ["wool_cloak", "hide_cloak"] else "worn should be the clothes and the warmest cloak: %s" % [worn]


func warmer_clothes_in_the_store_get_worn() -> String:
	var t := _pair()
	var w: World = t[0]
	var hale = t[2]
	var store = Places.store(w, defs, hale, Places.home_area(w, hale))
	hale.inventory = [{"item": "peasant_clothes", "qty": 1, "spoil": 0.0}, {"item": "reed_cape", "qty": 1, "spoil": 0.0}]
	w.ledger = Invariants.count_items(w)
	if not Clothes.better_in(defs, hale, store).is_empty():
		for st in store.storage.duplicate():
			if "clothing" in defs.get_def("items", st.item).get("tags", []):
				w.ledger_change(st.item, -Inventory.take(store.storage, st.item, 99).qty)
	Inventory.add(store.storage, "wool_cloak", 1)
	w.ledger_change("wool_cloak", 1)
	var better := Clothes.better_in(defs, hale, store)
	if better.size() != 1 or String(better[0][0]) != "wool_cloak" or String(better[0][1]) != "reed_cape":
		return "the wool cloak should be better than the reed cape: %s" % [better]
	var before := Needs.carried_property(defs, hale, "insulation")
	if Clothes.dress(w, defs, hale, store) != ["wool_cloak"]:
		return "they should put it on"
	if Needs.carried_property(defs, hale, "insulation") <= before:
		return "and be warmer for it"
	if Inventory.count(store.storage, "reed_cape") != 1 or Inventory.count(hale.inventory, "reed_cape") != 0:
		return "the cape goes back in the store"
	if not Clothes.better_in(defs, hale, store).is_empty():
		return "and there's nothing more to change into"
	return _problems(w)
