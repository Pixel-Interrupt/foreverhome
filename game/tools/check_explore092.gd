extends SceneTree
## 0.92 (the designer): the exploring band, kit drawn for a trip, the potion belt. One scenario per point:
##  1. the belts are made and worn: hide 1, leather 2, the biggest worn; draughts on it first, then a
##     vial for one who knows poison; the belt and what is on it are kept back from putting away;
##  2. in a fight a draught from the belt is drunk and the round goes on; from the pack it is the round;
##  3. a vial on the belt is put on the blade as the fight begins (none without the belt);
##  4. a villager with a draught takes up a belt from the store;
##  5. a band draws kit from home by its kind (food for the days out, arms for a raid, a sling or bow
##     for a hunt (0.96; it was a snare), a light to explore), never stripping home; kept on them while out, gone after;
##  6. an exploring band in sight walks to a ruin and searches it;
##  7. away, it is settled by the numbers (a search each, the ruin worn down);
##  8. beyond a gate a land is scouted: back with word of it, marked scouted;
##  9. a curious head sends an exploring band on the day's roll;
## 10. a save mid-trip goes on exactly; 11. the playtest world (`--playtest <file>`) loads and has
## places to explore. tests/test_explore092.py runs it. PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Trip := preload("res://sim/systems/trip.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const ExploreTrip := preload("res://sim/systems/explore_trip.gd")
const Belt := preload("res://sim/systems/belt.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const EventText := preload("res://view/event_text.gd")

const DRAUGHT := "healing_draught"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--playtest" and i + 1 < args.size():
			playtest = args[i + 1]
			i += 2
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["the_belts_are_made_and_worn", "a_belt_draught_costs_no_round", "a_vial_on_the_belt_coats_the_blade",
			"a_villager_takes_up_a_belt", "a_band_draws_kit_by_its_kind", "the_player_is_offered_kit", "an_exploring_band_searches_a_ruin_in_sight",
			"away_it_is_settled_by_the_numbers", "beyond_a_gate_a_land_is_scouted", "a_curious_head_sends_an_exploring_band",
			"a_save_mid_trip_goes_on_exactly", "the_playtest_world_loads"]:
		if not only.is_empty() and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _keep_well(w: World, people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0
		e.hp = e.hp_max


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == kind:
			return w.events[i]
	return {}


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _person(w: World, name: String, place: String, traits: Array, regard := 60.0, skills := {}) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	return e


func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at) if e.id != w.pc else e.pos
		e.action = null


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(_json(w)), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


## A ruin set down on open ground `from` tiles round `at` (a 3 x 3 clear of everything), or {}.
func _ruin_near(w: World, at: Vector2i, from := 14) -> Dictionary:
	for r in range(from, from + 30):
		for dx in [r, -r, 0]:
			for dy in [0, r, -r]:
				var p := at + Vector2i(dx, dy)
				var ok := true
				for x in range(-1, 4):
					for y in range(-1, 4):
						var t := p + Vector2i(x, y)
						if not w.map.in_bounds(t) or not w.map.walkable(t) or w.structure_at(t) != null:
							ok = false
				if ok:
					return w.add_structure(defs, "ruin", p, 0.0)
	return {}


func _searches(w: World, ruin_id: int, since: int) -> int:
	var n := 0
	for i in range(since, w.events.size()):
		var ev: Dictionary = w.events[i]
		if String(ev.kind) == "searched_ruin" and int(ev.data.get("ruin", -2)) == ruin_id:
			n += 1
	return n


# --- 1. the belt ------------------------------------------------------------------------------

func the_belts_are_made_and_worn() -> String:
	if Belt.size_of(defs, "hide_belt") != 1 or Belt.size_of(defs, "leather_belt") != 2:
		return "hide belt %d, leather belt %d (want 1, 2)" % [Belt.size_of(defs, "hide_belt"), Belt.size_of(defs, "leather_belt")]
	for pid in ["sew_hide_belt", "sew_leather_belt"]:
		if not defs.has("processes", pid):
			return "no %s" % pid
	var w := _world()
	var e = _person(w, "Ivo", "homestead", ["steady"])
	_give(w, e.inventory, DRAUGHT, 3)
	_give(w, e.inventory, "poison", 2)
	if Belt.worn(defs, e) != "" or Belt.held_count(defs, e) != 0:
		return "no belt, nothing held"
	_give(w, e.inventory, "hide_belt", 1)
	_give(w, e.inventory, "leather_belt", 1)
	if Belt.worn(defs, e) != "leather_belt":
		return "the biggest belt is worn: %s" % Belt.worn(defs, e)
	var held: Array = Belt.held(defs, e)
	if held.size() != 1 or String(held[0][0]) != DRAUGHT or int(held[0][1]) != 2:
		return "a leather belt holds two draughts first: %s" % [held]
	e.ai["lore"] = ["poison"]
	Inventory.take(e.inventory, DRAUGHT, 2)
	w.ledger_change(DRAUGHT, -2)
	held = Belt.held(defs, e)
	if held.size() != 2 or String(held[0][0]) != DRAUGHT or String(held[1][0]) != "poison" or int(held[1][1]) != 1:
		return "one draught, then a vial for one who knows poison: %s" % [held]
	# put away: the belt and what's on it stay
	if Belt.keep_back(defs, e, "leather_belt", 1) != 0 or Belt.keep_back(defs, e, "hide_belt", 1) != 1:
		return "the worn belt stays, the spare goes"
	if Belt.keep_back(defs, e, DRAUGHT, 1) != 0 or Belt.keep_back(defs, e, "poison", 2) != 1:
		return "what's on the belt stays (draught %d, poison %d)" % [Belt.keep_back(defs, e, DRAUGHT, 1), Belt.keep_back(defs, e, "poison", 2)]
	if _go(w, {"type": "wear", "item": "hide_belt", "who": e.id}) != "" or Belt.worn(defs, e) != "hide_belt":
		return "a belt chosen is worn"
	return _problems(w)


# --- 2. drinking ------------------------------------------------------------------------------

func _attacked_by(w: World, who, since: int) -> bool:
	for i in range(since, w.events.size()):
		var ev: Dictionary = w.events[i]
		if String(ev.kind) == "attacked" and not ev.who.is_empty() and int(ev.who[0]) == who.id:
			return true
	return false


func a_belt_draught_costs_no_round() -> String:
	var w := Duel.world(defs, 31)
	w._defs = defs
	var pc = w.pc_entity()
	var spot := Duel.wild_tile(w, pc.pos, 14, 6)
	pc.pos = spot
	pc.action = null
	var v = Duel.person(w, defs, "Villager", spot + Vector2i(0, 3), ["spear"], "aggressive", "melee")
	for who in [pc, v]:
		who.hp_max = 6
		who.hp = 6
		for st in who.inventory.duplicate():
			if String(st.item) == DRAUGHT:
				who.inventory.erase(st)
				w.ledger_change(DRAUGHT, -int(st.qty))
		_give(w, who.inventory, DRAUGHT, 2)
		_give(w, who.inventory, "hide_belt", 1)
	pc.stance = {"intent": "aggressive", "method": "melee"}
	if Inventory.count(pc.inventory, "spear") == 0:
		_give(w, pc.inventory, "spear", 1)
	for who in [pc, v]:
		var wolf = Animals.spawn_at(w, defs, "wolf", who.pos + Vector2i(1, 0))
		wolf.hostile = true
		wolf.hp_max = 40
		wolf.hp = 40
		Combat.engage(w, defs, who, wolf)
	for who in [pc, v]:
		if who.combat.is_empty():
			return "%s's fight didn't start" % who.name
		who.hp = 2
		who.combat["next"] = 0
		var before := w.events.size()
		Combat.tick(w, defs, who)
		if Inventory.count(who.inventory, DRAUGHT) != 1 or int(who.hp) != 5:
			return "%s from the belt: %d draughts left, %d HP (want 1, 5)" % [who.name, Inventory.count(who.inventory, DRAUGHT), who.hp]
		if int(who.combat.get("belt", -1)) != 0:
			return "%s's belt (holds one) has %d left this fight" % [who.name, int(who.combat.get("belt", -1))]
		if not _attacked_by(w, who, before):
			return "%s drank from the belt and didn't fight that round" % who.name
		# the belt is empty this fight: the pack's draught is the round
		who.hp = 2
		who.combat["next"] = 0
		before = w.events.size()
		Combat.tick(w, defs, who)
		if Inventory.count(who.inventory, DRAUGHT) != 0:
			return "%s didn't drink the pack's draught" % who.name
		if _attacked_by(w, who, before):
			return "%s drank from the pack and still struck that round" % who.name
	return ""


func a_vial_on_the_belt_coats_the_blade() -> String:
	for with_belt in [true, false]:
		var w := Duel.world(defs, 33)
		w._defs = defs
		var pc = w.pc_entity()
		var spot := Duel.wild_tile(w, pc.pos, 14, 6)
		var v = Duel.person(w, defs, "Villager", spot, ["spear"], "aggressive", "melee")
		v.ai["lore"] = ["poison"]
		_give(w, v.inventory, "poison", 1)
		if with_belt:
			_give(w, v.inventory, "hide_belt", 1)
		var foe = Duel.person(w, defs, "Foe", spot + Vector2i(1, 0), ["club"], "aggressive", "melee")
		foe.hostile = true
		Combat.engage(w, defs, v, foe)
		v.combat["next"] = 0
		Combat.tick(w, defs, v)
		var coated: bool = v.ai.has("coated") or _last(w, "coated").size() > 0
		if with_belt and (not coated or Inventory.count(v.inventory, "poison") != 0):
			return "a vial on the belt goes on the blade at the fight's start (coated %s, vials %d)" % [coated, Inventory.count(v.inventory, "poison")]
		if not with_belt and coated:
			return "with no belt the vial stays in the pack"
	return ""


# --- 4. villagers ------------------------------------------------------------------------------

func a_villager_takes_up_a_belt() -> String:
	var w := _world()
	var e = _person(w, "Ula", "homestead", ["steady"])
	var store = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	_give(w, store.storage, "leather_belt", 1)
	if Belt.wants_one(w, defs, e):
		return "with nothing to put on it, no belt is wanted"
	_give(w, e.inventory, DRAUGHT, 1)
	if not Belt.wants_one(w, defs, e):
		return "a villager with a draught wants a belt"
	e.pos = Places.beside(w, defs, store, store_pos(store))
	Belt.take_from(w, defs, e, store)
	if Belt.worn(defs, e) != "leather_belt" or Inventory.count(store.storage, "leather_belt") != 0:
		return "the villager took up the store's belt (wears %s)" % Belt.worn(defs, e)
	if w.pc_entity() != null and Belt.wants_one(w, defs, w.pc_entity()):
		return "the player is never kitted by the rule"
	return _problems(w)


func store_pos(store) -> Vector2i:
	return Vector2i(int(store.pos[0]), int(store.pos[1]))


# --- 5. kit ------------------------------------------------------------------------------------

func a_band_draws_kit_by_its_kind() -> String:
	var w := _world()
	var area := Places.area(w, "homestead")
	var store = Places.stores(w, defs, area)[0]
	var a = _person(w, "Ada", "homestead", ["bold"], 60.0, {"melee": 4, "hunting": 4})
	var b = _person(w, "Bo", "homestead", ["bold"], 60.0, {"melee": 4, "hunting": 4})
	for e in [a, b]:
		for st in e.inventory.duplicate():
			e.inventory.erase(st)
			w.ledger_change(String(st.item), -int(st.qty))
		e.pos = Places.beside(w, defs, store, store_pos(store))
	_give(w, store.storage, "dried_meat", 80)
	_give(w, store.storage, "spear", 3)
	_give(w, store.storage, "snare", 2)
	_give(w, store.storage, "sling", 3)
	_give(w, store.storage, "torch", 4)   # (1.3, band_raze: each raider takes a torch too, so two are left for the explorer)
	var far := area.get_center() + Vector2i(150, 0)
	# a raid a long walk away: food and a weapon each
	var tr := {"k": "raid", "x": far.x, "y": far.y}
	TripKit.pack(w, defs, tr, [a, b])
	for e in [a, b]:
		var kit: Dictionary = TripKit.of(e)
		if int(kit.get("dried_meat", 0)) <= 0 or int(kit.get("spear", 0)) != 1:
			return "%s set out on a long raid with %s (want food and a spear)" % [e.name, kit]
		if Inventory.count(e.inventory, "spear") != 1:
			return "the spear is in %s's pack" % e.name
	# a hunt: a sling each (from the store: 0.96, hunting small game wants one in hand; no snare), no spear more
	for e in [a, b]:
		e.ai.erase("trip_kit")
	TripKit.pack(w, defs, {"k": "hunt", "x": area.get_center().x + 3, "y": area.get_center().y}, [a, b])
	for e in [a, b]:
		if int(TripKit.of(e).get("sling", 0)) != 1 or TripKit.of(e).has("snare") or TripKit.of(e).has("dried_meat"):
			return "%s's kit for a hunt nearby: %s (want a sling, no snare, no food)" % [e.name, TripKit.of(e)]
	# explore: a light
	var c = _person(w, "Cy", "homestead", ["curious"])
	c.pos = a.pos
	TripKit.pack(w, defs, {"k": "explore", "x": far.x, "y": far.y}, [c])
	if int(TripKit.of(c).get("torch", 0)) != 1:
		return "an explorer takes a light: %s" % [TripKit.of(c)]
	# home kept: with food for a few days a head, nobody takes any
	var w2 := _world()
	var store2 = Places.stores(w2, defs, Places.area(w2, "homestead"))[0]
	for s in Places.stores(w2, defs, Places.area(w2, "homestead")):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				s.storage.erase(st)
				w2.ledger_change(String(st.item), -int(st.qty))
	_give(w2, store2.storage, "dried_meat", 4)
	var d = _person(w2, "Di", "homestead", ["bold"])
	for st in d.inventory.duplicate():
		d.inventory.erase(st)
		w2.ledger_change(String(st.item), -int(st.qty))
	d.pos = Places.beside(w2, defs, store2, store_pos(store2))
	TripKit.pack(w2, defs, {"k": "raid", "x": far.x, "y": far.y}, [d])
	if TripKit.of(d).has("dried_meat"):
		return "a lean home keeps its food: %s" % [TripKit.of(d)]
	# through the trip: kit kept while out, gone after
	_ruin_near(w, area.get_center(), 14)
	if _go(w, {"type": "trip_set", "k": "explore", "to": _first_target(w, a), "who": a.id}) != "":
		return "an explore trip set: %s" % _go(w, {"type": "trip_set", "k": "explore", "to": _first_target(w, a), "who": a.id})
	if _go(w, {"type": "set_out", "who": a.id}) != "":
		return "set out: %s" % _go(w, {"type": "set_out", "who": a.id})
	var g = Trip.band_of(w, a)
	Trip.finish(w, defs, g, "called_off")
	if a.ai.has("trip_kit"):
		return "the kit's record goes with the trip"
	return _problems(w) + _problems(w2)


## 0.92.1 (the designer: "kit for the player is offered, never automatic"): the player's band sets
## out and they draw nothing; the Band sheet's offer is what the villagers' rule would draw (looking
## moves nothing), take_kit takes it once, home's caps hold, and away from home it can't be had.
func the_player_is_offered_kit() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var area := Places.area(w, "homestead")
	var store = Places.stores(w, defs, area)[0]
	for st in pc.inventory.duplicate():
		pc.inventory.erase(st)
		w.ledger_change(String(st.item), -int(st.qty))
	pc.pos = Places.beside(w, defs, store, store_pos(store))
	_give(w, store.storage, "dried_meat", 80)
	_give(w, store.storage, "torch", 2)
	_ruin_near(w, area.get_center(), 14)
	if _go(w, {"type": "trip_set", "k": "explore", "to": _first_target(w, pc)}) != "":
		return "an explore trip set: %s" % _go(w, {"type": "trip_set", "k": "explore", "to": _first_target(w, pc)})
	var g = Trip.band_of(w, pc)
	var far := area.get_center() + Vector2i(150, 0)
	Trip.state(g)["x"] = far.x   # (a long way: food for the days out)
	Trip.state(g)["y"] = far.y
	var meat0 := Inventory.count(store.storage, "dried_meat")
	var offer: Dictionary = TripKit.offer(w, defs, pc)
	if int(offer.get("dried_meat", 0)) <= 0 or int(offer.get("torch", 0)) != 1:
		return "the offer is food and a light for a long exploring trip: %s" % [offer]
	if Inventory.count(store.storage, "dried_meat") != meat0 or not pc.inventory.is_empty() or pc.ai.has("trip_kit"):
		return "looking at the offer moves nothing (store %d of %d, pack %s)" % [Inventory.count(store.storage, "dried_meat"), meat0, pc.inventory]
	# never automatic: a second world, the band set out without taking it
	var w2 := _world()
	var pc2 = w2.pc_entity()
	var area2 := Places.area(w2, "homestead")
	var store2 = Places.stores(w2, defs, area2)[0]
	for st in pc2.inventory.duplicate():
		pc2.inventory.erase(st)
		w2.ledger_change(String(st.item), -int(st.qty))
	pc2.pos = Places.beside(w2, defs, store2, store_pos(store2))
	_give(w2, store2.storage, "dried_meat", 80)
	_give(w2, store2.storage, "torch", 2)
	_ruin_near(w2, area2.get_center(), 14)
	_go(w2, {"type": "trip_set", "k": "explore", "to": _first_target(w2, pc2)})
	var g2 = Trip.band_of(w2, pc2)
	Trip.state(g2)["x"] = far.x
	Trip.state(g2)["y"] = far.y
	if _go(w2, {"type": "set_out"}) != "":
		return "set out alone: %s" % _go(w2, {"type": "set_out"})
	if pc2.ai.has("trip_kit") or Inventory.count(pc2.inventory, "dried_meat") > 0:
		return "the player is never kitted by setting out: %s" % [pc2.inventory]
	if TripKit.offer(w2, defs, pc2).is_empty() or TripKit.refusal(w2, defs, pc2) != "":
		return "out, still at home, the kit is offered yet (%s)" % TripKit.refusal(w2, defs, pc2)
	# taken: the offer, once
	var said := _go(w, {"type": "take_kit"})
	if said != "":
		return "take_kit: %s" % said
	if TripKit.of(pc) != offer:
		return "what was taken is what was offered: %s v %s" % [TripKit.of(pc), offer]
	if Inventory.count(pc.inventory, "dried_meat") != int(offer.dried_meat) or Inventory.count(store.storage, "dried_meat") != meat0 - int(offer.dried_meat):
		return "the food moved from the store to the pack"
	if _go(w, {"type": "take_kit"}) == "":
		return "the kit is taken once a trip"
	# the caps: a lean home keeps its food (a week a head for those staying)
	var w3 := _world()
	var pc3 = w3.pc_entity()
	var area3 := Places.area(w3, "homestead")
	for s3 in Places.stores(w3, defs, area3):
		for st in s3.storage.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				s3.storage.erase(st)
				w3.ledger_change(String(st.item), -int(st.qty))
	var store3 = Places.stores(w3, defs, area3)[0]
	_give(w3, store3.storage, "dried_meat", 4)
	pc3.pos = Places.beside(w3, defs, store3, store_pos(store3))
	_ruin_near(w3, area3.get_center(), 14)
	_go(w3, {"type": "trip_set", "k": "explore", "to": _first_target(w3, pc3)})
	var g3 = Trip.band_of(w3, pc3)
	Trip.state(g3)["x"] = far.x
	Trip.state(g3)["y"] = far.y
	var staying := 0
	for o in Places.members(w3, "homestead"):
		if o.id != pc3.id:
			staying += 1
	if staying > 0 and TripKit.offer(w3, defs, pc3).has("dried_meat"):
		return "a lean home keeps its food from the player too: %s" % [TripKit.offer(w3, defs, pc3)]
	# away from home: not offered
	pc3.pos = area3.get_center() + Vector2i(60, 0)
	if TripKit.refusal(w3, defs, pc3) != "Away from home." or _go(w3, {"type": "take_kit"}) == "":
		return "away from home there's no kit to take (%s)" % TripKit.refusal(w3, defs, pc3)
	Trip.finish(w, defs, g, "called_off")
	if pc.ai.has("trip_kit"):
		return "the kit's record goes with the trip"
	return _problems(w) + _problems(w2) + _problems(w3)


func _first_target(w: World, e) -> String:
	var ts: Array = Trip.targets(w, defs, e, "explore")
	return String(ts[0].to) if not ts.is_empty() else ""


# --- 6. in sight -------------------------------------------------------------------------------

func an_exploring_band_searches_a_ruin_in_sight() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var r := _ruin_near(w, pc.pos, 10)
	if r.is_empty():
		return "no room for a ruin"
	w.entities[w.homestead].ai["sites_heard"] = [int(r.id)]
	var ts: Array = Trip.targets(w, defs, pc, "explore")
	if ts.is_empty() or not ts.any(func(t): return String(t.to) == "ruin:%d" % int(r.id)):
		return "the ruin heard of is a place to explore: %s" % [ts]
	var helpers := []
	for n in ["Hob", "Iska"]:
		var e = _person(w, n, "homestead", ["curious", "bold"], 70.0, {"foraging": 4, "melee": 4})
		helpers.append(e)
	if _go(w, {"type": "trip_set", "k": "explore", "to": "ruin:%d" % int(r.id)}) != "":
		return "trip set: %s" % _go(w, {"type": "trip_set", "k": "explore", "to": "ruin:%d" % int(r.id)})
	_place_at(w, pc.pos, helpers)
	for e in helpers:
		_go(w, {"type": "ask_join", "of": e.id})
	if Trip.who_comes(w, defs, pc).size() != 2:
		return "the curious come: %d" % Trip.who_comes(w, defs, pc).size()
	var since := w.events.size()
	if _go(w, {"type": "set_out"}) != "":
		return "set out"
	var tr := Trip.state(Trip.band_of(w, pc))
	var to := Vector2i(int(tr.x), int(tr.y))
	var asked := false
	for i in 600 + (ExploreTrip.HOURS - 4) * 60:   # (1.2: a search of 8 hours, was 4)
		if not _last(w, "trip_over").is_empty():
			break
		if pc.action == null or pc.action.type != "walk":
			if Combat.dist(pc.pos, to) > 1:
				_go(w, {"type": "walk_to", "x": to.x, "y": to.y})
		Sim.run(w, defs, 60)
		_keep_well(w, [pc] + helpers)
		if String(pc.ai.get("petition", {}).get("kind", "")) == "trip_end":   # 1.2: done, the band asks what next: home together
			asked = true
			_go(w, {"type": "petition", "choice": "home"})
	var over := _last(w, "trip_over")
	if not asked and not over.is_empty():
		return "the player is asked before the band goes home (systems/trip_end.gd)"
	if over.is_empty():
		return "the exploring trip should end (stage %s)" % [Trip.state(Trip.band_of(w, pc)).get("stage", "?") if Trip.band_of(w, pc) != null else "-"]
	if String(over.data.get("outcome", "")) != "searched":
		return "it ends searched: %s" % [over.data]
	if _searches(w, int(r.id), since) <= 0 or int(r.get("searched", 0)) <= 0:
		return "the band searched the ruin"
	if EventText.line(over, w, defs).find("found") < 0:
		return "the words say what was found: %s" % EventText.line(over, w, defs)
	return _problems(w)


# --- 7. away -----------------------------------------------------------------------------------

func away_it_is_settled_by_the_numbers() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Tiers.update(w, defs)
	var folk: Array = Places.members(w, "brackenford")
	if folk.size() < 1:
		return "Brackenford should have people"
	var lead = folk[0]
	if lead.tier == 1:
		return "Brackenford should be out of the bubble"
	var r := _ruin_near(w, Places.area(w, "brackenford").get_center(), 20)
	if r.is_empty():
		return "no room for a ruin"
	var helpers := []
	for n in ["Nye", "Ossa"]:
		var e = _person(w, n, "brackenford", ["curious"], 0.0, {"melee": 4})
		Social.shift(w, e.id, lead.id, 60.0)
		helpers.append(e)
	var to := "ruin:%d" % int(r.id)
	if Trip.target_of(w, defs, lead, "explore", to).is_empty():
		return "a ruin near a village is a place its folk could explore"
	if _go(w, {"type": "trip_set", "k": "explore", "to": to, "who": lead.id}) != "":
		return "trip set: %s" % _go(w, {"type": "trip_set", "k": "explore", "to": to, "who": lead.id})
	if lead.tier == 3:
		lead.tier = 2
	for e in helpers:
		e.pos = lead.pos
		e.tier = 2
		Trip.add_member(w, defs, Trip.band_of(w, lead), e)
	var since := w.events.size()
	if _go(w, {"type": "set_out", "who": lead.id}) != "":
		return "set out: %s" % _go(w, {"type": "set_out", "who": lead.id})
	for i in 48:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc])
		if not _last(w, "trip_over").is_empty():
			break
	var over := _last(w, "trip_over")
	if over.is_empty() or String(over.data.get("outcome", "")) != "searched" or int(over.data.get("away", 0)) != 1:
		return "away, the search is settled by the numbers: %s" % [over]
	if _searches(w, int(r.id), since) != 3 or not Ruins.picked_over(defs, r):
		return "a search each, three of them: %d (searched %d)" % [_searches(w, int(r.id), since), int(r.get("searched", 0))]
	if Trip.targets(w, defs, lead, "explore").any(func(t): return String(t.to) == to):
		return "a picked-over ruin is nowhere to explore"
	return _problems(w)


# --- 8. beyond a gate --------------------------------------------------------------------------

func beyond_a_gate_a_land_is_scouted() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var fts: Array = Trip.targets(w, defs, pc, "explore").filter(func(t): return t.has("far"))
	if fts.is_empty():
		return "the lands beyond the gates are places to explore"
	var t: Dictionary = fts[0]
	var e = _person(w, "Hale", "homestead", ["curious"], 70.0, {"foraging": 3})
	if _go(w, {"type": "trip_set", "k": "explore", "to": String(t.to)}) != "":
		return "trip set"
	_place_at(w, pc.pos, [e])
	_go(w, {"type": "ask_join", "of": e.id})
	if _go(w, {"type": "set_out"}) != "":
		return "set out"
	var g = Trip.band_of(w, pc)
	Trip.arrive(w, defs, g, pc)
	if String(Trip.state(g).get("stage", "")) != "abroad" or not e.ai.has("abroad"):
		return "on through the gate: stage %s" % String(Trip.state(g).get("stage", ""))
	if EventText.line(_last(w, "caravan_abroad"), w, defs).find("explore") < 0:
		return "the words for it: %s" % EventText.line(_last(w, "caravan_abroad"), w, defs)
	w.time = int(Trip.state(g).back)
	Trip.hour(w, defs)
	var over := _last(w, "trip_over")
	if String(over.data.get("outcome", "")) != "explored_far":
		return "back from scouting: %s" % [over]
	var fp = Far.place_by_id(w, int(t.far))
	if fp == null or not fp.has("scouted"):
		return "the land is marked scouted"
	var back := _last(w, "caravan_back")
	if String(back.data.get("k", "")) != "explore" or e.ai.has("abroad") or e.pos == null:
		return "they come back through the gate: %s" % [back]
	if EventText.line(back, w, defs).find("village") < 0:
		return "they tell of the land: %s" % EventText.line(back, w, defs)
	# on the cylinder: the land's villages, and its key on the player's line
	w.atlas = {"maps": {"9,9": {"name": "Farmark", "villages": [{"people": 3}, {"people": 5}]}}}
	var fake := {"id": 99, "name": "Far", "people": 9, "map": "9,9"}
	var learned: Dictionary = ExploreTrip.scout(w, fake)
	if int(learned.villages) != 2 or int(learned.people) != 8 or String(learned.land) != "Farmark" or not ExploreTrip.scouted(w, "9,9"):
		return "scouting a land on the cylinder: %s" % [learned]
	return ""


# --- 9. villages send them ----------------------------------------------------------------------

func a_curious_head_sends_an_exploring_band() -> String:
	var w := _world()
	Tiers.update(w, defs)
	var head = Trouble.decider(w, defs, "brackenford")
	if head == null:
		return "Brackenford has a head"
	var r := _ruin_near(w, Places.area(w, "brackenford").get_center(), 20)
	if r.is_empty():
		return "no room for a ruin"
	head.ai["traits"] = ["curious", "bold"]
	var helper = _person(w, "Quill", "brackenford", ["curious"], 0.0)
	Social.shift(w, helper.id, head.id, 60.0)
	helper.pos = head.pos
	var today: int = w.time / Clock.DAY
	var day := -1
	for d in range(today + 1, today + 200):
		var t: int = d * Clock.DAY + ExploreTrip.NPC_HOUR * Clock.HOUR
		if Clock.season(t, defs.config.calendar) != "winter" and posmod(d * 7919 + int(head.id) * 104729, 1000) < ExploreTrip.NPC_CHANCE * 2:
			day = d
			break
	if day < 0:
		return "no day's roll in 200 days"
	# a day the roll misses sends nobody
	var miss := -1
	for d in range(today + 1, today + 200):
		if posmod(d * 7919 + int(head.id) * 104729, 1000) >= ExploreTrip.NPC_CHANCE * 3.5:
			miss = d
			break
	w.time = miss * Clock.DAY + ExploreTrip.NPC_HOUR * Clock.HOUR
	ExploreTrip.hour(w, defs)
	if Trip.band_of(w, head) != null:
		return "a day the roll misses sends nobody"
	w.time = day * Clock.DAY + ExploreTrip.NPC_HOUR * Clock.HOUR
	if head.tier == 3:
		Tiers.update(w, defs)
	ExploreTrip.hour(w, defs)
	var g = Trip.band_of(w, head)
	if g == null or String(Trip.state(g).get("k", "")) != "explore" or String(Trip.state(g).get("stage", "")) != "out":
		return "the curious head set out to explore (%s)" % [Trip.state(g) if g != null else "no band"]
	if not String(Trip.state(g).to).begins_with("ruin:"):
		return "a village's band goes to a ruin: %s" % String(Trip.state(g).to)
	for i in 30:
		Sim.run(w, defs, Clock.HOUR)
		if Trip.band_of(w, head) == null:
			break
	if Trip.band_of(w, head) != null:
		return "the village's exploring band comes to an end"
	if String(_last(w, "trip_over").data.get("outcome", "")) != "searched":
		return "it searched the ruin: %s" % [_last(w, "trip_over").data]
	var p := _problems(w)
	if p != "":
		return p
	# a timid, lazy head never does
	var w2 := _world()
	var h2 = Trouble.decider(w2, defs, "brackenford")
	_ruin_near(w2, Places.area(w2, "brackenford").get_center(), 20)
	h2.ai["traits"] = ["timid", "lazy"]
	for d in range(today + 1, today + 60):
		w2.time = d * Clock.DAY + ExploreTrip.NPC_HOUR * Clock.HOUR
		ExploreTrip.hour(w2, defs)
	if Trip.band_of(w2, h2) != null:
		return "a head with no curiosity sends nobody exploring"
	return ""


# --- 10. save -----------------------------------------------------------------------------------

func a_save_mid_trip_goes_on_exactly() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Tiers.update(w, defs)
	var lead = Places.members(w, "brackenford")[0]
	var r := _ruin_near(w, Places.area(w, "brackenford").get_center(), 20)
	if r.is_empty():
		return "no room for a ruin"
	var store = Places.fullest_store(w, defs, Places.area(w, "brackenford"))
	_give(w, store.storage, "dried_meat", 60)
	_give(w, store.storage, "torch", 1)
	if lead.tier == 3:
		lead.tier = 2
	lead.pos = Places.beside(w, defs, store, store_pos(store))
	if _go(w, {"type": "trip_set", "k": "explore", "to": "ruin:%d" % int(r.id), "who": lead.id}) != "" or _go(w, {"type": "set_out", "who": lead.id}) != "":
		return "set out"
	if TripKit.of(lead).is_empty():
		return "the leader drew kit from home"
	var wx := _reload(w)
	if wx == null:
		return "reload"
	if _json(wx) != _json(w):
		return "the world round-trips mid-trip"
	for i in 4:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(wx, defs, Clock.HOUR)
	if _json(wx) != _json(w):
		return "a reloaded trip goes on exactly"
	return _problems(w)


# --- 11. the playtest world --------------------------------------------------------------------

func the_playtest_world_loads() -> String:
	if playtest == "":
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read the world"
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return "not a world"
	var d := Codec.from_dict(parsed, defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var already := {}
	for p in Invariants.check(w, defs):
		already[String(p)] = true
	var pc = w.pc_entity()
	var n: int = Trip.targets(w, defs, pc, "explore").size()
	print("  (the playtest world: %d places to explore; belt worn: %s)" % [n, Belt.worn(defs, pc) if Belt.worn(defs, pc) != "" else "none"])
	Sim.run(w, defs, Clock.HOUR)
	var fresh := []
	for p in Invariants.check(w, defs):
		if not already.has(String(p)):
			fresh.append(p)
	return "" if fresh.is_empty() else "invariants: %s" % [fresh]
