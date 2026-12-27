extends SceneTree
## 1.2 bands (the designer's 1.1 playtest, 2026-12-25: "Bands are a bit of a pain at the moment, can't
## take much with us"; docs/ASKS.md travel_pack, band_provisions, band_disband_told):
##  - travel_pack: the sumpter pack (data/items/carts.json): twice a back's carry, x1.25 pace full, the
##    handcart counting instead when both are carried; made at crafting 4 from poles and hides; set
##    down for a fight and taken back as a handcart is; villagers take one each from home for a band;
##    a household that sends bands out keeps two made.
##  - band_provisions: every band sets out with a day's food and water each (a trip, a sally).
##  - band_disband_told: a band with the player in it waits for their word when its errand is done
##    (systems/trip_end.gd): home together, stay on, go on; asked in the night it waits for the
##    morning; unanswered it goes home; a band without the player ends as before, with a history line;
##    bands stay out longer; a save mid-wait goes on the same.
## tests/test_bands120.py runs it.
##   godot --headless --path game --script res://tools/check_bands120.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Trip := preload("res://sim/systems/trip.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const TripEnd := preload("res://sim/systems/trip_end.gd")
const ExploreTrip := preload("res://sim/systems/explore_trip.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Movement := preload("res://sim/systems/movement.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs

const SCENARIOS := [
	"a_sumpter_pack_carries_twice_and_slows_a_little", "the_player_makes_a_sumpter_pack",
	"a_sumpter_pack_is_set_down_for_a_fight_and_taken_back", "villagers_take_sumpter_packs_for_a_band",
	"a_household_that_sends_bands_out_makes_packs",
	"every_band_sets_out_with_a_days_food_and_water", "a_sally_sets_out_with_a_days_food_and_water",
	"the_players_band_waits_for_their_word", "home_together_ends_it_as_before", "stay_on_and_go_on",
	"asked_in_the_night_it_waits_for_the_morning", "unanswered_the_band_goes_home",
	"a_band_without_the_player_ends_with_a_history_line", "bands_stay_out_longer",
	"a_band_waiting_goes_on_the_same_after_a_reload", "the_words_for_it",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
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


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take_all(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


## Everything in `stacks` gone, through the ledger (or only what `keep` says no to).
func _empty(w: World, stacks: Array, drop := Callable()) -> void:
	for st in stacks.duplicate():
		if drop.is_valid() and not drop.call(st):
			continue
		var n := Inventory.count(stacks, String(st.item))
		if n > 0:
			Inventory.take(stacks, String(st.item), n)
			w.ledger_change(String(st.item), -n)


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		if String(w.events[i].kind) == kind:
			out.append(w.events[i])
	return out


func _person(w: World, name: String, place: String, skills := {}):
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = ["bold", "curious"]
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	Social.shift(w, e.id, w.pc, 60.0 - Social.opinion(w, e.id, w.pc))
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
		if e.id != w.pc:
			e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.action = null


func _home_store(w: World):
	return Places.stores(w, defs, Places.area(w, "homestead"))[0]


func _food_of(stacks: Array) -> float:
	var n := 0.0
	for st in stacks:
		n += float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
	return n


func _water_of(stacks: Array) -> float:
	var n := 0.0
	for st in stacks:
		var p: Dictionary = defs.get_def("items", String(st.item)).get("properties", {})
		if float(p.get("nutrition", 0.0)) <= 0.0:
			n += float(p.get("hydration", 0.0)) * int(st.qty)
	return n


## The player's band set out on a hunt with two housemates, stocked at home: [world, band, [the two]].
func _players_hunt(w: World) -> Array:
	var pc := w.pc_entity()
	var two := []
	for n in ["Hob", "Iska"]:
		var e = _person(w, n, "homestead", {"hunting": 6, "ranged": 3})
		_give(w, e.inventory, "sling", 1)
		two.append(e)
	_give(w, _home_store(w).storage, "dried_berries", 300)
	_give(w, _home_store(w).storage, "water", 60)
	if _go(w, {"type": "trip_set", "k": "hunt", "to": "woods"}) != "":
		return [w, null, two]
	_place_at(w, pc.pos, two)
	for e in two:
		_go(w, {"type": "ask_join", "of": e.id})
	_place_at(w, pc.pos, two)
	if _go(w, {"type": "set_out"}) != "":
		return [w, null, two]
	return [w, Trip.band_of(w, pc), two]


## The band's errand done now: at the ground longer than its stay, then the minute's check.
func _done_now(w: World, g) -> void:
	var tr: Dictionary = Trip.state(g)
	tr["stage"] = "there"
	tr["at"] = w.time - (Trip.stay_hours(String(tr.k)) + 1) * Clock.HOUR
	Sally.check(w, defs, w.pc_entity())


# --- travel_pack ------------------------------------------------------------------------------

## Twice a back's carry; full, x1.25 pace (the handcart x2 at its own four times); with both carried the
## handcart counts (one carrier, the best).
func a_sumpter_pack_carries_twice_and_slows_a_little() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_empty(w, pc.inventory)
	var back: float = Inventory.carry_limit(defs, pc)
	_give(w, pc.inventory, "sumpter_pack", 1)
	var limit: float = Inventory.carry_limit(defs, pc)
	print("   back %.1f kg, with a sumpter pack %.1f kg" % [back, limit])
	if absf(limit - 2.0 * back) > 0.01:
		return "a sumpter pack carries twice a back: %.1f against %.1f" % [limit, back]
	if absf(Inventory.pace_mult(defs, pc) - 1.0) > 0.001:
		return "an empty pack is full pace: x%.3f" % Inventory.pace_mult(defs, pc)
	while Inventory.room_for(defs, pc, "stone") > 0:
		_give(w, pc.inventory, "stone", 1)
	var full: float = Inventory.pace_mult(defs, pc)
	print("   full pack: x%.3f pace (load %.2f)" % [full, Inventory.cart_load(defs, pc)])
	if full > 1.25 + 0.001 or full < 1.2:
		return "a full sumpter pack slows to about x1.25: x%.3f" % full
	_give(w, pc.inventory, "handcart", 1)
	if Inventory.carrier(defs, pc.inventory) != "handcart" or absf(Inventory.carry_limit(defs, pc) - 4.0 * back) > 0.01:
		return "with a handcart too, the handcart counts: %s, %.1f kg" % [Inventory.carrier(defs, pc.inventory), Inventory.carry_limit(defs, pc)]
	while Inventory.room_for(defs, pc, "stone") > 0:
		_give(w, pc.inventory, "stone", 1)
	if Inventory.pace_mult(defs, pc) < 1.95 or Inventory.pace_mult(defs, pc) > 2.0:
		return "a full handcart is half pace, pack or no: x%.3f" % Inventory.pace_mult(defs, pc)
	if Carts.item(defs) != "handcart":
		return "the household's cart is still the handcart: %s" % Carts.item(defs)
	return _problems(w)


## Crafting 4, three poles and two hides: the player makes one (Craft), as anyone can; below 4, why not.
func the_player_makes_a_sumpter_pack() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := "make_sumpter_pack"
	var hc: int = int(defs.get_def("processes", "make_handcart").requires.skill_level)
	var need: int = int(defs.get_def("processes", pid).requires.skill_level)
	if need >= hc:
		return "the pack wants less crafting than the handcart: %d against %d" % [need, hc]
	_empty(w, pc.inventory)
	_give(w, pc.inventory, "poles", 3)
	_give(w, pc.inventory, "hide", 2)
	pc.skills["crafting"] = 2.0
	var why: String = Work.check(w, defs, pc, pid).why
	if not why.contains("crafting 4"):
		return "at crafting 2, the pack is refused for want of crafting 4: '%s'" % why
	pc.skills["crafting"] = 4.0
	why = Work.check(w, defs, pc, pid).why
	if why != "":
		return "at crafting 4 with three poles and two hides, it can be made: '%s'" % why
	Work._complete(w, defs, pc, pid, null)
	if Inventory.count(pc.inventory, "sumpter_pack") != 1 or Inventory.count(pc.inventory, "hide") != 0:
		return "made: a pack in the pack, the hides used: %s" % [pc.inventory]
	if _go(w, {"type": "drop", "item": "sumpter_pack", "qty": 1}) != "" or Inventory.count(pc.inventory, "sumpter_pack") != 0:
		return "the player can drop it"
	return _problems(w)


## Into a fight with a loaded pack: the pack set down on a pile with what is too heavy without it; the
## villager takes it back when calm; the player takes theirs back beside it (Carts, as the handcart).
func a_sumpter_pack_is_set_down_for_a_fight_and_taken_back() -> String:
	var w := _world()
	var v = _person(w, "Rook", "homestead")
	_place_at(w, w.pc_entity().pos + Vector2i(6, 0), [v])
	_empty(w, v.inventory)
	_give(w, v.inventory, "sumpter_pack", 1)
	_give(w, v.inventory, "stone", 12)
	var n: int = Carts.drop_for_fight(w, defs, v)
	var ev: Array = _events(w, "dropped_for_fight")
	if n <= 0 or Inventory.count(v.inventory, "sumpter_pack") != 0 or ev.is_empty():
		return "the pack goes down for a fight: %d, %s" % [n, v.inventory]
	if Inventory.weight(defs, v.inventory) > Inventory.carry_limit(defs, v) + 0.001:
		return "what is left is within a back's carry: %.1f > %.1f" % [Inventory.weight(defs, v.inventory), Inventory.carry_limit(defs, v)]
	var said := EventText.told(ev[-1], w, defs)
	print("   %s" % said)
	if not said.contains("sumpter pack"):
		return "the words name the sumpter pack: %s" % said
	Carts.pick_up_now(w, defs, v)
	if Inventory.count(v.inventory, "sumpter_pack") != 1 or Inventory.count(v.inventory, "stone") != 12:
		return "taken back up after: %s" % [v.inventory]
	var pc := w.pc_entity()
	_empty(w, pc.inventory)
	_give(w, pc.inventory, "sumpter_pack", 1)
	_give(w, pc.inventory, "stone", 12)
	Carts.drop_for_fight(w, defs, pc)
	if Inventory.count(pc.inventory, "sumpter_pack") != 0:
		return "the player's pack goes down too"
	Carts.player_minute(w, defs)
	var back: Array = _events(w, "took_back")
	if Inventory.count(pc.inventory, "sumpter_pack") != 1 or back.is_empty():
		return "the player, beside it and calm, takes it back: %s" % [pc.inventory]
	print("   %s" % EventText.told(back[-1], w, defs))
	return _problems(w)


## Two packs in home's stores and a band of three villagers setting out: each without a carrier takes
## one (no more than one each, never more than there are), and with it carries more.
func villagers_take_sumpter_packs_for_a_band() -> String:
	var w := _world()
	var folk := []
	for n in ["Ash", "Bryn", "Cole"]:
		folk.append(_person(w, n, "homestead", {"foraging": 5}))
	var at: Vector2i = Places.area(w, "homestead").get_center()
	_place_at(w, at, folk)
	var store = _home_store(w)
	_give(w, store.storage, "sumpter_pack", 2)
	_give(w, store.storage, "dried_berries", 400)
	_give(w, store.storage, "water", 60)
	var lead = folk[0]
	if Trip.set_trip(w, defs, lead, "forage", "woods") != "":
		return "(a foraging trip can't be set: %s)" % Trip.set_refusal(w, defs, lead, "forage", "woods")
	var g = Trip.band_of(w, lead)
	for e in folk.slice(1):
		Trip.add_member(w, defs, g, e)
	var why: String = Trip.set_out(w, defs, lead)
	if why != "":
		return "the band sets out: %s" % why
	var with_pack := folk.filter(func(e): return Inventory.count(e.inventory, "sumpter_pack") == 1)
	print("   %d of %d took a pack; packs left at home %d; limits %s" % [with_pack.size(), folk.size(), Places.count_at(w, defs, Places.area(w, "homestead"), "sumpter_pack"),
			folk.map(func(e): return snappedf(Inventory.carry_limit(defs, e), 0.1))])
	if with_pack.size() != 2 or folk.any(func(e): return Inventory.count(e.inventory, "sumpter_pack") > 1):
		return "two packs, two of the band each take one: %d" % with_pack.size()
	if Places.count_at(w, defs, Places.area(w, "homestead"), "sumpter_pack") != 0:
		return "the packs left the store"
	for e in with_pack:
		if int(TripKit.of(e).get("sumpter_pack", 0)) != 1:
			return "%s's pack is kit for the trip: %s" % [e.name, TripKit.of(e)]
		if absf(Inventory.carry_limit(defs, e) - 2.0 * Carts.back(defs, e)) > 0.01:
			return "%s carries twice a back with it" % e.name
	if int(Trip.state(g).get("x", -1)) < 0:
		return "(no ground)"
	Trip.finish(w, defs, g, "hunted", {"got": {}})
	if Trip.band_of(w, lead) != null:
		return "a band without the player ends as before"
	# home again away from the player: the packs go back on the shelf (TripKit.put_back_away, the hourly
	# tier's own path: Tiers._deposit leaves carry_mult items to Carts.hour, which knows only the handcart)
	for e in with_pack:
		Tiers.step_do(w, defs, e, {"name": "idle"})
	var back := Places.count_at(w, defs, Places.area(w, "homestead"), "sumpter_pack")
	if back != 2 or with_pack.any(func(e): return Inventory.count(e.inventory, "sumpter_pack") > 0):
		return "after the trip, away, the packs go back on the shelf: %d at home" % back
	return _problems(w)


## A household that sent a band out lately keeps two packs made (crafting 4, the poles and hides at
## home); one that never did keeps none (HomeCrafts' kept_after_trips).
func a_household_that_sends_bands_out_makes_packs() -> String:
	var w := _world()
	var maker = _person(w, "Dun", "homestead", {"crafting": 6})
	var area: Rect2i = Places.area(w, "homestead")
	var store = _home_store(w)
	for st in Places.stores(w, defs, area):
		_take_all(w, st.storage, "sumpter_pack")
	_give(w, store.storage, "poles", 10)
	_give(w, store.storage, "hide", 6)
	var people: Array = Places.members(w, "homestead")
	var stock: Array = Places.stock(w, defs, area)
	var hc0: Dictionary = HomeCrafts.want(w, defs, area, people, stock)
	if String(hc0.get("pid", "")) == "make_sumpter_pack":
		return "a household that sends no bands makes no packs: %s" % [hc0]
	TripKit._mark(w, "homestead")
	var made := false
	var tries := 0
	while tries < 6:
		var hc: Dictionary = HomeCrafts.want(w, defs, area, people, Places.stock(w, defs, area))
		if hc.is_empty():
			break
		print("   want: %s" % [hc])
		if String(hc.pid) == "make_sumpter_pack":
			made = true
			break
		# (another home craft first, by id: done, so the next is asked)
		Work._complete(w, defs, maker, String(hc.pid), null)
		tries += 1
	if not made:
		return "after a band went out, the household wants a pack made"
	if int(HomeCrafts.want(w, defs, area, people, Places.stock(w, defs, area)).get("keep", 0)) != 2:
		return "it keeps two"
	w.time += 31 * Clock.DAY
	if TripKit.sent_lately(w, "homestead", 30):
		return "a month on with no band out, it no longer keeps them"
	return _problems(w)


# --- band_provisions --------------------------------------------------------------------------

## A short trip (a patrol round home, hours, not a day) still sets out with a day's food and a day's water
## each, from home's stores.
func every_band_sets_out_with_a_days_food_and_water() -> String:
	var w := _world()
	var folk := []
	for n in ["Dag", "Eda"]:
		var e = _person(w, n, "homestead", {"melee": 4})
		_empty(w, e.inventory, func(st): return _food_of([st]) > 0.0 or _water_of([st]) > 0.0)
		folk.append(e)
	var at: Vector2i = Places.area(w, "homestead").get_center()
	_place_at(w, at, folk)
	_give(w, _home_store(w).storage, "dried_berries", 400)
	_give(w, _home_store(w).storage, "water", 60)
	var lead = folk[0]
	if Trip.set_trip(w, defs, lead, "patrol", "home") != "":
		return "(a patrol round home can't be set: %s)" % Trip.set_refusal(w, defs, lead, "patrol", "home")
	Trip.add_member(w, defs, Trip.band_of(w, lead), folk[1])
	var tr: Dictionary = Trip.state(Trip.band_of(w, lead))
	var hours: float = TripKit.hours_out(w, defs, lead, "patrol", Vector2i(int(tr.x), int(tr.y)), false)
	if Trip.set_out(w, defs, lead) != "":
		return "the patrol sets out"
	var day: float = Raids.per_day_food(defs)
	var drink: float = TripKit.per_day_water(defs)
	for e in folk:
		print("   %s: food %.0f (a day %.0f), water %.0f (a day %.0f), for %.1f hours out" % [e.name, _food_of(e.inventory), day, _water_of(e.inventory), drink, hours])
		if _food_of(e.inventory) < day - 0.001:
			return "%s sets out with a day's food: %.1f of %.1f" % [e.name, _food_of(e.inventory), day]
		if _water_of(e.inventory) < drink - 0.001:
			return "%s sets out with a day's water: %.1f of %.1f" % [e.name, _water_of(e.inventory), drink]
	return _problems(w)


## Out to a fight near home (a sally): the same day's food and water each; never the player's (theirs).
func a_sally_sets_out_with_a_days_food_and_water() -> String:
	var w := _world()
	var folk := []
	for n in ["Fen", "Gil"]:
		var e = _person(w, n, "homestead", {"melee": 4})
		_empty(w, e.inventory, func(st): return _food_of([st]) > 0.0 or _water_of([st]) > 0.0)
		folk.append(e)
	var at: Vector2i = Places.area(w, "homestead").get_center()
	_place_at(w, at, folk)
	_give(w, _home_store(w).storage, "dried_berries", 400)
	_give(w, _home_store(w).storage, "water", 60)
	var pc := w.pc_entity()
	var pc_food := _food_of(pc.inventory)
	var why: String = Sally.start(w, defs, folk[0], {"k": "band", "x": at.x + 20, "y": at.y, "p": "homestead", "on": -1}, [folk[1]])
	if why != "":
		return "the sally goes out: %s" % why
	for e in folk:
		if _food_of(e.inventory) < Raids.per_day_food(defs) - 0.001 or _water_of(e.inventory) < TripKit.per_day_water(defs) - 0.001:
			return "%s goes out with a day's food and water: %.0f, %.0f" % [e.name, _food_of(e.inventory), _water_of(e.inventory)]
	if _food_of(pc.inventory) != pc_food:
		return "the player's pack is theirs to fill"
	Sally.end(w, defs, folk[0], "recalled")
	return _problems(w)


# --- band_disband_told ------------------------------------------------------------------------

## The player's hunt is done: the band waits where it is, and the player is asked (a petition from one
## of the band) with Home together, Stay on, and Go on.
func the_players_band_waits_for_their_word() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var ev0 := w.events.size()
	_done_now(w, g)
	if not g.alive or Trip.band_of(w, w.pc_entity()) != g or not _events(w, "trip_over", ev0).is_empty():
		return "the band waits, it doesn't end"
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != TripEnd.KIND:
		return "the player is asked: %s" % [p]
	var opts: Array = Petitions.options(w, defs, p)
	print("   %s" % Petitions.words(w, defs, p))
	for o in opts:
		print("     %s: %s%s" % [o.label, o.sub, "" if o.can else " (not now)"])
	var ids := opts.map(func(o): return String(o.id))
	if ids != ["home", "stay", "on"]:
		return "the answers: %s" % [ids]
	for i in 90:   # an hour and a half on, still waiting
		Sim.run(w, defs, 60)
		_keep_well([w.pc_entity()] + r[2])
	if not g.alive or not Trip.state(g).has(TripEnd.KEY) or not _events(w, "trip_over", ev0).is_empty():
		return "still waiting an hour and a half later"
	return _problems(w)


## Home together: the trip ends as it would have, with what it got.
func home_together_ends_it_as_before() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var ev0 := w.events.size()
	_done_now(w, g)
	var why := _go(w, {"type": "petition", "choice": "home"})
	if why != "":
		return "answering: %s" % why
	var over: Array = _events(w, "trip_over", ev0)
	if over.is_empty() or String(over[-1].data.get("outcome", "")) != "hunted" or g.alive:
		return "it ends hunted: %s" % [over]
	for e in r[2]:
		if e.ai.has("follow"):
			return "%s heads home" % e.name
	return _problems(w)


## Stay on: another stay at the ground, a day more out. Done again, Go on: to other ground, out again.
func stay_on_and_go_on() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var tr: Dictionary = Trip.state(g)
	_done_now(w, g)
	if _go(w, {"type": "petition", "choice": "stay"}) != "":
		return "staying on"
	if not g.alive or tr.has(TripEnd.KEY) or int(tr.get("ext", 0)) != 1 or int(tr.at) != w.time or String(tr.stage) != "there":
		return "stayed on: a fresh stay, a day more: %s" % [tr]
	if Trip.most_days(tr) != Trip.MOST_DAYS + 1:
		return "a day more out: %d" % Trip.most_days(tr)
	var was := Vector2i(int(tr.x), int(tr.y))
	_done_now(w, g)
	var p: Dictionary = Petitions.pending(w)
	var on: Dictionary = {}
	for o in Petitions.options(w, defs, p):
		if String(o.id) == "on":
			on = o
	print("   %s" % [on])
	if on.is_empty() or not bool(on.can):
		return "(no other ground to go on to from %s: %s)" % [was, on]
	if _go(w, {"type": "petition", "choice": "on"}) != "":
		return "going on"
	var now := Vector2i(int(tr.x), int(tr.y))
	print("   on from %s to %s (%s)" % [was, now, tr.nm])
	if String(tr.stage) != "out" or tr.has("at") or maxi(absi(now.x - was.x), absi(now.y - was.y)) < TripEnd.ON_NEAR or int(tr.ext) != 2:
		return "gone on: out again to other ground: %s" % [tr]
	if _events(w, "trip_on").size() != 2:
		return "each is in the log"
	return _problems(w)


## The player asleep at the ground as the stay runs out (the designer's night with Ghrask): no word, no
## end; the band is there in the morning and the question waits.
func asked_in_the_night_it_waits_for_the_morning() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var pc := w.pc_entity()
	var tr: Dictionary = Trip.state(g)
	tr["stage"] = "there"
	tr["at"] = w.time - (Trip.stay_hours("hunt") - 1) * Clock.HOUR
	for e in [pc] + r[2]:
		for id in defs.ids("needs"):
			e.needs[id] = 30.0 if id == "rest" else 100.0
	var ev0 := w.events.size()
	var why := _go(w, {"type": "sleep"})
	if why != "":
		return "the player sleeps: %s" % why
	var slept: Array = _events(w, "woke", ev0)
	print("   slept to %02d:%02d; petition %s; trip_over %d" % [Clock.hour(w.time), Clock.minute(w.time), Petitions.pending(w).get("kind", "-"), _events(w, "trip_over", ev0).size()])
	if not _events(w, "trip_over", ev0).is_empty() or not g.alive:
		return "the band never ends while the player sleeps"
	if String(Petitions.pending(w).get("kind", "")) != TripEnd.KIND:
		return "the question waits for the morning: %s" % [Petitions.pending(w)]
	for e in r[2]:
		if not e.alive or int(e.ai.get("follow", {}).get("l", -1)) != pc.id:
			return "%s is still with the band" % e.name
	return _problems(w)


## Left unanswered, the question lapses: home together.
func unanswered_the_band_goes_home() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var ev0 := w.events.size()
	_done_now(w, g)
	var p: Dictionary = Petitions.pending(w)
	w.time = int(p.until) + 1
	Petitions.hour(w, defs)
	var over: Array = _events(w, "trip_over", ev0)
	if over.is_empty() or g.alive or _events(w, "petition_lapsed", ev0).is_empty():
		return "unanswered, the band goes home: %s" % [over]
	return _problems(w)


## A band without the player ends when its errand is done, as before, and its end is in the history of
## its village.
func a_band_without_the_player_ends_with_a_history_line() -> String:
	var w := _world()
	var folk := []
	for n in ["Hal", "Ivo"]:
		folk.append(_person(w, n, "homestead", {"foraging": 5}))
	_place_at(w, Places.area(w, "homestead").get_center(), folk)
	if Trip.set_trip(w, defs, folk[0], "forage", "woods") != "":
		return "(no foraging trip)"
	var g = Trip.band_of(w, folk[0])
	Trip.add_member(w, defs, g, folk[1])
	if Trip.set_out(w, defs, folk[0]) != "":
		return "the band sets out"
	var hist0 := w.homestead_history.size()
	Trip.finish(w, defs, g, "hunted", {"got": {"berries": 12}})
	if g.alive or not Petitions.pending(w).is_empty():
		return "a band without the player ends at once, nobody asked"
	var kept := false
	for i in range(hist0, w.homestead_history.size()):
		if String(w.homestead_history[i].kind) == "trip_over":
			kept = true
			print("   history: %s" % EventText.told(w.homestead_history[i], w, defs))
	if not kept:
		return "its end is a line in the village's history"
	return _problems(w)


## Longer out: a gathering stay of 8 hours (was 4), a ruin searched 8, 6 days out at most (was 4), a band
## gathered 5 days before it breaks up (was 3); the kit packs for them.
func bands_stay_out_longer() -> String:
	if Trip.HUNT_HOURS != 8 or ExploreTrip.HOURS != 8 or Trip.MOST_DAYS != 6 or Trip.SET_DAYS != 5:
		return "the lengths: hunt %d, ruin %d, days %d, set %d" % [Trip.HUNT_HOURS, ExploreTrip.HOURS, Trip.MOST_DAYS, Trip.SET_DAYS]
	if TripKit.MOST_DAYS != float(Trip.MOST_DAYS) or float(TripKit.STAY_HOURS.hunt) != float(Trip.HUNT_HOURS) or float(TripKit.STAY_HOURS.explore) != float(ExploreTrip.HOURS):
		return "the kit packs for the same lengths"
	# the days out run past while the player is with them: asked too (Keep on), not ended
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	var tr: Dictionary = Trip.state(g)
	tr["out"] = w.time - (Trip.MOST_DAYS * Clock.DAY + Clock.HOUR)
	Sally.check(w, defs, w.pc_entity())
	if not g.alive or String(tr.get(TripEnd.KEY, {}).get("o", "")) != "long":
		return "out too long with the player: asked, not ended: %s" % [tr]
	var stay: Dictionary = Petitions.options(w, defs, Petitions.pending(w))[1]
	if String(stay.label) != "Keep on" or not bool(stay.can):
		return "Keep on is offered: %s" % [stay]
	return _problems(w)


## Saved while waiting and loaded: the question and the band as they were, and answering goes on the same.
func a_band_waiting_goes_on_the_same_after_a_reload() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	_done_now(w, g)
	var back = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = back.world
	if w2 == null:
		return "(reload: %s)" % [back.error]
	w2._defs = defs
	w2.checks = true
	var p2: Dictionary = Petitions.pending(w2)
	var g2 = w2.entities.get(int(g.id))
	if String(p2.get("kind", "")) != TripEnd.KIND or g2 == null or not Trip.state(g2).has(TripEnd.KEY):
		return "reloaded, the band still waits and the question with it"
	if Petitions.words(w2, defs, p2) != Petitions.words(w, defs, Petitions.pending(w)):
		return "the same question"
	_go(w, {"type": "petition", "choice": "home"})
	Commands.apply(w2, defs, {"type": "petition", "choice": "home"})
	var a: Array = _events(w, "trip_over")
	var b: Array = _events(w2, "trip_over")
	if a.is_empty() or b.is_empty() or str(a[-1].data) != str(b[-1].data):
		return "answered the same: %s / %s" % [a, b]
	return _problems(w2)


## The player's words: the item, the craft, the pace line, the petition and its log lines, plain and
## free of numbers in brackets (docs/WRITING.md).
func the_words_for_it() -> String:
	var w := _world()
	var r := _players_hunt(w)
	var g = r[1]
	if g == null:
		return "(the hunt didn't set out)"
	_done_now(w, g)
	var lines := [String(defs.get_def("items", "sumpter_pack").notes), String(defs.get_def("processes", "make_sumpter_pack").notes),
			Petitions.words(w, defs, Petitions.pending(w)), Petitions.lapse_words(Petitions.pending(w))]
	for o in Petitions.options(w, defs, Petitions.pending(w)):
		lines.append("%s: %s" % [o.label, o.sub])
	for ev in _events(w, "petitioned"):
		lines.append(EventText.told(ev, w, defs))
	_go(w, {"type": "petition", "choice": "stay"})
	for ev in _events(w, "trip_on"):
		lines.append(EventText.told(ev, w, defs))
	for l in lines:
		print("   %s" % l)
		if l.contains("(") or l.contains("_") or l.contains("1.2"):
			return "plain words: %s" % l
	return ""
