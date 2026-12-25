extends SceneTree
## 0.50 firewood: a pack silted with what the land gave never again stops a household feeding
## its fire. Seed 5, played live with an idle player: with nothing pressing at the end of
## summer, Hale and Tamsin practised animal handling by cutting hay (a life aim, a leaning)
## with no herd to feed. Nothing put hay away (only food, fuel, materials, herbs and remedies
## were), so their packs filled, and from then on every take from the store and every round
## of firewood was refused for want of room: they stood by a cold hearth or fed it a log at a
## time as they drank their water down, and Tamsin froze beside a store with 16 firewood in
## it. tests/test_fuel050.py runs it.
##   godot --headless --path game --script res://tools/check_fuel050.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Skip := preload("res://sim/systems/skip.gd")

const HAY := "hay"

var defs: Defs
const DEFAULT := [
	"a_pack_full_of_hay_makes_room_for_the_fire", "a_full_pack_still_stocks_the_woodpile",
	"an_aim_brings_its_hay_home", "the_hourly_tier_puts_a_laden_pack_away",
	"what_is_gathered_is_the_households", "wood_in_another_store_feeds_the_fire",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var names: Array = DEFAULT.duplicate()
	if only.size() > 0 and only[0] == "--only":
		names = only.slice(1)
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(seed := 7) -> World:
	var w := World.new()
	w.found(defs, seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## `index` 0 spring .. 3 winter, `day_in` days into it, at 08:00.
func _season(w: World, index: int, day_in := 4) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + 8 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _count_home(w: World, item: String) -> int:
	return Inventory.count(Places.stock(w, defs, _home(w)), item)


## Their pack as the census found it: the clothes on their back and hay to the carry limit
## (nothing else to put away: no food, no fuel, no water to drink down).
func _silt(w: World, e) -> void:
	for st in e.inventory.duplicate():
		var d: Dictionary = defs.get_def("items", st.item)
		if d.has("slot"):
			continue
		var got := Inventory.take(e.inventory, String(st.item), int(st.qty))
		w.ledger_change(String(st.item), -int(got.qty))
	var n := Inventory.room_for(defs, e, HAY)
	Inventory.add(e.inventory, HAY, n)
	w.ledger_change(HAY, n)


func _set_firewood(w: World, n: int) -> void:
	var store = Places.store(w, defs, _who(w, "Hale"), _home(w))
	for s in Places.stores(w, defs, _home(w)):
		var had := Inventory.count(s.storage, "firewood")
		if had > 0:
			Inventory.take(s.storage, "firewood", had)
			w.ledger_change("firewood", -had)
	Inventory.add(store.storage, "firewood", n)
	w.ledger_change("firewood", n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


# --- the scenarios ---------------------------------------------------------------------------

## The census's homestead at the turn of autumn: the hearth out, wood in the store, both
## housemates' packs full of hay. They make room and feed it.
func a_pack_full_of_hay_makes_room_for_the_fire() -> String:
	var w := _world()
	_season(w, 2)
	_set_firewood(w, 30)
	var fire = AI._home_fire(w, defs, _home(w))
	if fire == null:
		return "the homestead has a hearth in use"
	fire["fuel"] = 0.0
	w.index_structures(defs)
	for n in ["Hale", "Tamsin"]:
		_silt(w, _who(w, n))
	var cold_hours := 0
	for h in 24:
		Sim.run(w, defs, Clock.HOUR)
		if h >= 2 and not Fire.lit(fire):
			cold_hours += 1
	var hay_left := 0
	for n in ["Hale", "Tamsin"]:
		hay_left += Inventory.count(_who(w, n).inventory, HAY)
	if cold_hours > 2:
		return "the hearth stood cold %d of 22 hours with 30 firewood in the store (hay still carried: %d)" % [cold_hours, hay_left]
	if _count_home(w, HAY) <= 0:
		return "the hay went into a store at home"
	return _problems(w)


## The woodpile: autumn, wood wanted for the winter, the fire lit, and a pack full of hay. A
## round of firewood can't be carried: the hay goes home first, then the wood is cut.
func a_full_pack_still_stocks_the_woodpile() -> String:
	var w := _world()
	_season(w, 2)
	_set_firewood(w, 4)
	var hale = _who(w, "Hale")
	_silt(w, hale)
	AI._stock_firewood(w, defs, hale)
	var had := Inventory.count(hale.inventory, HAY)
	var heading_home := false
	if hale.action != null and String(hale.action.type) == "walk" and not hale.action.get("path", []).is_empty():
		var p: Array = hale.action.path[-1]
		for s in Places.stores(w, defs, _home(w)):
			heading_home = heading_home or Fire.touches(defs, s, Vector2i(int(p[0]), int(p[1])))
	if not heading_home and had >= 1 and _count_home(w, HAY) == 0:
		return "a pack too full for a round of wood takes its hay home first (action %s)" % [hale.action]
	# and a day of it: the household's woodpile grows
	var start := _count_home(w, "firewood")
	for n in ["Tamsin"]:
		_silt(w, _who(w, n))
	var most := start
	var seen: int = w.events.size()
	var purged0: int = w.events_purged
	for h in 36:
		Sim.run(w, defs, Clock.HOUR)
		most = maxi(most, _count_home(w, "firewood"))
	# 0.50.3: wood cut counts as well as the store growing: which housemate stocks the pile and
	# which feeds the hearth from the armful is the day's own (it turned on the draws, once the
	# animals moved a step at a time); the fault was that no round could be cut at all.
	var cut := 0
	for i in range(maxi(0, seen - (w.events_purged - purged0)), w.events.size()):
		var ev: Dictionary = w.events[i]
		if ev.kind == "made" and String(ev.data.get("process", "")) == "chop_firewood":
			cut += 1
	if most <= start and cut == 0:
		return "a day and a half of autumn with %d firewood put by and packs of hay: none was cut (stock %d)" % [start, _count_home(w, "firewood")]
	return _problems(w)


## A life's aim practised by gathering (0.37's pursue_aim): an armful of what it gives goes
## home like an armful of firewood, before the pack is full.
func an_aim_brings_its_hay_home() -> String:
	var w := _world()
	_season(w, 1)
	var hale = _who(w, "Hale")
	var store = Places.store(w, defs, hale, _home(w))
	hale.pos = AI._beside(w, defs, store, hale.pos)
	hale.action = null
	_silt(w, hale)
	var n := Inventory.count(hale.inventory, HAY)
	Inventory.take(hale.inventory, HAY, n / 5)   # a little under full: laden, not yet stuck
	w.ledger_change(HAY, -(n / 5))
	var before := Inventory.count(hale.inventory, HAY)
	AI._gather_by(w, defs, hale, "cut_hay")
	if Inventory.count(hale.inventory, HAY) >= before:
		return "beside the store with %d hay, the aim's armful is put away (still carried: %d, action %s)" % [before, Inventory.count(hale.inventory, HAY), hale.action]
	return _problems(w)


## The hourly tier (Tiers._deposit, after an hour's work and for put_away): a laden pack's
## gathered goods go into the store, as in the bubble.
func the_hourly_tier_puts_a_laden_pack_away() -> String:
	var w := _world()
	_season(w, 1)
	var hale = _who(w, "Hale")
	_silt(w, hale)
	var before := Inventory.count(hale.inventory, HAY)
	Tiers._deposit(w, defs, hale, _home(w))
	if Inventory.count(hale.inventory, HAY) >= before:
		return "away from the player, a pack full of hay is put away at home (carried %d)" % Inventory.count(hale.inventory, HAY)
	if _count_home(w, HAY) <= 0:
		return "the hay is in a store at home"
	return _problems(w)


## The rule is the data's, not hay's: every gathering's yield is the household's in a laden
## pack (but a drink, carried to drink), and the kit people carry is not.
func what_is_gathered_is_the_households() -> String:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "gather":
			continue
		for o in d.get("outputs", []):
			var drink: bool = float(defs.get_def("items", String(o.item)).get("properties", {}).get("hydration", 0.0)) > 0.0
			if AI.gathered(defs, String(o.item)) == drink:
				return "%s's %s %s" % [pid, o.item, "is carried to drink, not put away" if drink else "counts as gathered"]
	for kit in ["club", "sling", "peasant_clothes", "wool_cloak", "shield", "handcart", "coin"]:
		if defs.has("items", kit) and AI.gathered(defs, kit):
			return "%s is kit, not a gathering's yield" % kit
	var w := _world()
	var hale = _who(w, "Hale")
	_silt(w, hale)
	var put := {}
	for st in AI._to_put_away(w, defs, hale):
		put[String(st[0])] = true
	if not put.has(HAY):
		return "a laden pack's hay is to be put away: %s" % [put.keys()]
	for st in hale.inventory:
		if defs.get_def("items", st.item).has("slot") and put.has(String(st.item)):
			return "the clothes on their back stay on: %s" % st.item
	return ""


## Wood put by in a second hut's store (the woodpile need not be by your bed): the bubble at
## night (no going out for wood after dark in wolf season), the hourly tier and the day step
## all feed the hearth from it. (From the bed's store only, the hearth stood cold beside it at
## night, and away from the player and in a skip the household cut fresh wood instead.)
func wood_in_another_store_feeds_the_fire() -> String:
	var w := _world()
	_season(w, 2)
	w.time += 14 * Clock.HOUR   # 22:00, wolves about
	var home := _home(w)
	var hale = _who(w, "Hale")
	var at := Priorities.site_for(w, defs, home, "hut")
	if at.x < 0:
		return "room for a second hut"
	var shed = w.add_structure(defs, "hut", at)
	w.index_structures(defs)
	if Places.store(w, defs, hale, home) == shed:
		return "the second hut's store is not the one by Hale's bed"
	_set_firewood(w, 0)
	Inventory.add(shed.storage, "firewood", 30)
	w.ledger_change("firewood", 30)
	var fire = AI._home_fire(w, defs, home)
	fire["fuel"] = 0.0
	w.index_structures(defs)
	if not AI.woods_unsafe(w, defs):
		return "an autumn night is unsafe in the woods (the test wants it)"
	hale.pos = AI._beside(w, defs, shed, hale.pos)
	hale.action = null
	AI._tend_fire(w, defs, hale)
	if AI._fuel_count(defs, hale.inventory) <= 0 and float(fire.fuel) <= 0.0:   # (0.85: the new hut may stand beside the hearth: fed straight from its woodpile)
		return "at night, beside the second hut's 30 firewood, Hale takes some for the cold hearth (action %s)" % [hale.action]
	# the hourly tier
	var w2 := _world()
	_season(w2, 2)
	var shed2 = w2.add_structure(defs, "hut", Priorities.site_for(w2, defs, _home(w2), "hut"))
	w2.index_structures(defs)
	_set_firewood(w2, 0)
	Inventory.add(shed2.storage, "firewood", 30)
	w2.ledger_change("firewood", 30)
	var fire2 = AI._home_fire(w2, defs, _home(w2))
	fire2["fuel"] = 0.0
	w2.index_structures(defs)
	Tiers._tend_fire(w2, defs, _who(w2, "Hale"), _home(w2))
	if Inventory.count(shed2.storage, "firewood") >= 30:
		return "away from the player, the hearth is fed from the second hut's wood (fire %.1f h)" % Fire.hours_left(defs, fire2)
	# the day step
	var w3 := _world()
	_season(w3, 2)
	var shed3 = w3.add_structure(defs, "hut", Priorities.site_for(w3, defs, _home(w3), "hut"))
	w3.index_structures(defs)
	_set_firewood(w3, 0)
	Inventory.add(shed3.storage, "firewood", 30)
	w3.ledger_change("firewood", 30)
	var fire3 = AI._home_fire(w3, defs, _home(w3))
	fire3["fuel"] = 0.0
	w3.index_structures(defs)
	Skip.begin(w3, defs)
	Skip.run(w3, defs, 1)
	if Inventory.count(shed3.storage, "firewood") >= 30:
		return "a skipped day feeds the hearth from the second hut's wood (it has %d, the hearth %.1f h)" % [Inventory.count(shed3.storage, "firewood"), Fire.hours_left(defs, fire3)]
	return _problems(w) + _problems(w2) + _problems(w3)
