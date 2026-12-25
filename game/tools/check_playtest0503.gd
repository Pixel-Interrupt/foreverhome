extends SceneTree
## 0.50.3: the player's playtest notes on 0.50.2, the simulation half. tests/test_playtest0503.py
## runs it.
##  1. Burying a dead animal: Do and the animal's sheet, a quarter of an hour, then it's gone.
##  2. Eat takes what's nearest to spoiling, pack and store together; the AI's paths agree.
##  3. Kept animals are bartered for on the trade sheet, at their worth to the seller.
##  4. Coin is worth more; gear (spears) is worth less to a household that has plenty.
##  5. Work slows as rest falls, continuously, in every tier.
##  6. Raw meat can be cooked at a fire.
##  7. Villagers keep their standing torches fuelled, below the hearth, in every tier.
##  8. Animals led from one pen to another stay there.
##   godot --headless --path game --script res://tools/check_playtest0503.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Building := preload("res://sim/systems/building.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Work := preload("res://sim/systems/work.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Comfort := preload("res://sim/systems/comfort.gd")

## A free 3 x 3 of grass south-east of the homestead's hut, inside its area (check_livestock's).
const PEN_AT := Vector2i(52, 133)

var defs: Defs
const DEFAULT := [
	"bury_a_dead_animal", "burying_is_offered_only_beside_the_dead", "a_repeated_burial_ends_quietly",
	"eat_the_nearly_rotten_berries_in_the_pack_first", "eat_the_nearly_rotten_food_in_the_store_first",
	"never_stew_for_thirst_nor_milk_for_hunger", "the_ai_goes_to_the_store_for_what_spoils_first",
	"the_hourly_tier_takes_what_spoils_first", "the_day_step_eats_the_stack_nearest_to_spoiling",
	"the_day_step_drinks_the_milk",
	"a_goat_bought_with_roots_in_spring", "the_village_keeps_its_last_and_its_young", "selling_your_own_animal",
	"an_animal_is_worth_its_products_to_the_seller",
	"coin_is_worth_having", "a_household_with_plenty_of_spears_values_one_less",
	"work_pace_falls_with_rest", "tired_work_is_slower_in_every_tier",
	"cook_raw_meat_at_a_fire",
	"villagers_refuel_a_standing_torch", "torches_wait_while_the_woodpile_is_short",
	"the_hourly_tier_and_the_day_step_refuel_torches",
	"lead_a_hen_to_another_pen_and_it_stays", "lead_all_the_hens_at_once", "a_lead_ends_when_the_leader_is_too_far",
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

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## `index` 0 spring .. 3 winter, `day_in` days into it, at `hour`.
func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _give(w: World, stacks: Array, item: String, qty: int, spoil := 0.0) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)
	if spoil > 0.0:
		for st in stacks:
			if st.item == item:
				st["spoil"] = spoil


## Empties `stacks` of everything with `prop` (through the ledger).
func _clear(w: World, stacks: Array, prop := "") -> void:
	for st in stacks.duplicate():
		if prop == "" or float(defs.get_def("items", st.item).get("properties", {}).get(prop, 0.0)) > 0.0:
			w.ledger_change(st.item, -Inventory.take(stacks, st.item, 9999).qty)


func _fresh(item: String) -> float:
	return float(defs.get_def("items", item).spoilage.fresh_for_hours)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time on, keeping the player fed, watered and rested (so nothing ends the world).
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, s)
		seconds -= s


## Wren standing beside the homestead's hut store, nothing in hand.
func _at_home_store(w: World):
	var pc := w.pc_entity()
	var area := Places.area(w, "homestead")
	var st = Places.store(w, defs, pc, area)
	pc.pos = Places.beside(w, defs, st, area.get_center())
	pc.action = null
	return st


# --- 1. burying ------------------------------------------------------------------------------

func bury_a_dead_animal() -> String:
	var w := _world()
	_season(w, 1)
	var pc := w.pc_entity()
	var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	var deer := Animals.spawn_at(w, defs, "deer", spot)
	deer.alive = false
	deer.died = w.time
	deer.cause = "wounds"
	var opts := Work.options(w, defs, pc).filter(func(o): return o[0] == "bury_carcass")
	if opts.size() != 1 or String(opts[0][1]) != "":
		return "Do should offer Bury beside the carcass: %s" % [opts]
	var err := _go(w, {"type": "work", "process": "bury_carcass", "repeat": false, "target": deer.id})
	if err != "":
		return "bury: %s" % err
	var took := 0
	while w.entities.has(deer.id) and took < 40:
		_run(w, Clock.MINUTE)
		took += 1
	if w.entities.has(deer.id):
		return "the carcass should be gone after about 15 minutes"
	if took < 13 or took > 25:
		return "burying should take about a quarter of an hour: %d minutes" % took
	if w.events.filter(func(ev): return ev.kind == "buried_animal").size() != 1:
		return "an event says it was buried"
	if pc.action != null:
		return "the work should end"
	return _problems(w)


## 0.54.2 (playtest: "the carcass is buried. stopped - nothing beside Yara to bury"): burying on
## repeat buries every carcass beside you, then ends; running out of the dead isn't a stop.
func a_repeated_burial_ends_quietly() -> String:
	var w := _world()
	_season(w, 1)
	var pc := w.pc_entity()
	var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	var ids := []
	for i in 2:
		var r := Animals.spawn_at(w, defs, "rabbit", spot)
		r.alive = false
		r.died = w.time
		r.cause = "wounds"
		ids.append(r.id)
	var err := _go(w, {"type": "work", "process": "bury_carcass", "repeat": true})
	if err != "":
		return "bury: %s" % err
	for i in 60:
		_run(w, Clock.MINUTE)
		if pc.action == null:
			break
	for id in ids:
		if w.entities.has(id):
			return "both rabbits should be buried, one after the other"
	if pc.action != null:
		return "the burying should have ended: %s" % [pc.action]
	if not w.events.filter(func(ev): return ev.kind == "work_stopped").is_empty():
		return "running out of the dead isn't a stop: %s" % [w.events.filter(func(ev): return ev.kind == "work_stopped")]
	return ""


func burying_is_offered_only_beside_the_dead() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if Work.options(w, defs, pc).any(func(o): return o[0] == "bury_carcass"):
		return "nothing dead here: no Bury row"
	if Work.check(w, defs, pc, "bury_carcass").why == "":
		return "and the command refuses"
	var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	var goat := Livestock.keep(w, defs, "goat", "homestead", spot)
	if Work.options(w, defs, pc).any(func(o): return o[0] == "bury_carcass"):
		return "a living goat is not buried"
	goat.alive = false
	goat.died = w.time
	goat.cause = "hunger"
	if not Work.options(w, defs, pc).any(func(o): return o[0] == "bury_carcass"):
		return "a starved goat of yours can be buried"
	return ""


# --- 2. eating ---------------------------------------------------------------------------------

## The player's case: berries about to turn in the pack, dried berries in the hut store beside him.
## The 0.43 rule put the store first outright, so the dried berries went and the berries rotted.
func eat_the_nearly_rotten_berries_in_the_pack_first() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _at_home_store(w)
	_clear(w, pc.inventory, "nutrition")
	_clear(w, st.storage, "nutrition")
	_give(w, pc.inventory, "berries", 6, _fresh("berries") - 3.0)
	_give(w, st.storage, "dried_berries", 20)
	pc.needs["food"] = 80.0
	if _go(w, {"type": "satisfy", "need": "food"}) != "":
		return "eat"
	if Inventory.count(pc.inventory, "berries") != 0:
		return "the berries about to turn should be eaten first: %d left" % Inventory.count(pc.inventory, "berries")
	if Inventory.count(st.storage, "dried_berries") != 20 - maxi(0, int(ceil((100.0 - 80.0 - 6 * 1.5) / 1.5 - 0.5))) and Inventory.count(st.storage, "dried_berries") > 20:
		return "dried berries only after"
	return _problems(w)


func eat_the_nearly_rotten_food_in_the_store_first() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _at_home_store(w)
	_clear(w, pc.inventory, "nutrition")
	_clear(w, st.storage, "nutrition")
	_give(w, pc.inventory, "dried_meat", 5)
	_give(w, st.storage, "raw_fish", 3, _fresh("raw_fish") - 2.0)
	pc.needs["food"] = 80.0
	_go(w, {"type": "satisfy", "need": "food"})
	if Inventory.count(st.storage, "raw_fish") != 0:
		return "the fish about to turn in the store should go first: %d left" % Inventory.count(st.storage, "raw_fish")
	if Inventory.count(pc.inventory, "dried_meat") < 4:
		return "the dried meat keeps: %d left" % Inventory.count(pc.inventory, "dried_meat")
	return _problems(w)


func never_stew_for_thirst_nor_milk_for_hunger() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _at_home_store(w)
	_clear(w, pc.inventory)
	_clear(w, st.storage, "nutrition")
	_clear(w, st.storage, "hydration")
	_give(w, pc.inventory, "mushroom_stew", 2, _fresh("mushroom_stew") - 1.0)   # nearly gone, and mostly food
	_give(w, st.storage, "water", 4)
	pc.needs["water"] = 50.0
	pc.needs["food"] = 100.0
	_go(w, {"type": "satisfy", "need": "water"})
	if Inventory.count(pc.inventory, "mushroom_stew") != 2:
		return "thirsty, the water is drunk, not the stew (however near it is to turning)"
	_give(w, pc.inventory, "milk", 3, _fresh("milk") - 1.0)
	_give(w, pc.inventory, "roots", 4)
	pc.needs["food"] = 60.0
	_go(w, {"type": "satisfy", "need": "food"})
	if Inventory.count(pc.inventory, "milk") != 3:
		return "hungry with food at hand, the milk is not eaten"
	return _problems(w)


func the_ai_goes_to_the_store_for_what_spoils_first() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var area := Places.area(w, "homestead")
	var st = Places.store(w, defs, hale, area)
	for s in Places.stores(w, defs, area):
		_clear(w, s.storage, "nutrition")
	_clear(w, hale.inventory, "nutrition")
	_give(w, hale.inventory, "dried_berries", 10)
	# 0.57: raw meat isn't eaten (it is cooked or dried first: `must_cook`); raw fish is eaten as
	# it is, and spoils as fast, so it is the stack about to turn here.
	_give(w, st.storage, "raw_fish", 4, _fresh("raw_fish") - 3.0)
	hale.pos = area.get_center()
	if not w.map.walkable(hale.pos):
		hale.pos = Places.free_beside(w, Rect2i(hale.pos, Vector2i.ONE), hale.pos)
	hale.action = null
	hale.needs["food"] = 80.0   # (the four fish fill him: what keeps is left)
	for i in 30:
		if Inventory.count(st.storage, "raw_fish") < 4:
			break
		AI._satisfy(w, defs, hale, "food")
		if hale.action != null and String(hale.action.type) == "walk":
			Sim.run(w, defs, Clock.MINUTE)
	if Inventory.count(st.storage, "raw_fish") >= 4 and Inventory.count(hale.inventory, "raw_fish") == 0:
		return "Hale at home goes to the store for the fish about to turn, not his dried berries"
	if Inventory.count(hale.inventory, "dried_berries") != 10:
		return "his dried berries keep: %d" % Inventory.count(hale.inventory, "dried_berries")
	return _problems(w)


func the_hourly_tier_takes_what_spoils_first() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	for s in Places.stores(w, defs, area):
		_clear(w, s.storage, "nutrition")
	_clear(w, orrin.inventory, "nutrition")
	var ss: Array = Places.stores(w, defs, area)
	_give(w, ss[-1].storage, "raw_fish", 3, _fresh("raw_fish") - 2.0)
	_give(w, orrin.inventory, "dried_meat", 5)
	orrin.needs["food"] = 85.0   # (the three fish fill him)
	Tiers._satisfy(w, defs, orrin, "food", area)
	if Inventory.count(ss[-1].storage, "raw_fish") + Inventory.count(orrin.inventory, "raw_fish") >= 3:
		return "Orrin away eats the fish about to turn in the store, not his dried meat"
	if Inventory.count(orrin.inventory, "dried_meat") != 5:
		return "the dried meat keeps"
	return ""


func the_day_step_eats_the_stack_nearest_to_spoiling() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var ss: Array = Places.stores(w, defs, area)
	for s in ss:
		_clear(w, s.storage, "nutrition")
	_clear(w, orrin.inventory, "nutrition")
	_give(w, orrin.inventory, "berries", 10, 2.0)   # fresh-ish in the pack
	_give(w, ss[-1].storage, "roots", 10, _fresh("roots") - 5.0)   # roots keep longer by kind, but these are nearly gone
	_give(w, ss[0].storage, "dried_berries", 40)
	orrin.needs["food"] = 50.0
	Chronicle._eat(w, defs, orrin, "food", Chronicle._larders(w, defs, area), Chronicle._food_order(defs))
	if Inventory.count(ss[-1].storage, "roots") > 0:
		return "the roots about to turn go first (they were last: pack, then stores, each by the kind's keeping): %d left" % Inventory.count(ss[-1].storage, "roots")
	if Inventory.count(ss[0].storage, "dried_berries") != 40:
		return "what keeps is left while there's something nearer to turning: %d dried berries" % Inventory.count(ss[0].storage, "dried_berries")
	return ""


func the_day_step_drinks_the_milk() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var ss: Array = Places.stores(w, defs, area)
	for s in ss:
		_clear(w, s.storage, "nutrition")
		_clear(w, s.storage, "hydration")
	_clear(w, orrin.inventory)
	_give(w, ss[0].storage, "milk", 4)
	_give(w, ss[0].storage, "roots", 20)
	_give(w, ss[0].storage, "water", 5)
	orrin.needs["food"] = 50.0
	orrin.needs["water"] = 50.0
	var larders := Chronicle._larders(w, defs, area)
	Chronicle._drink(w, defs, orrin, "water", larders)
	if Inventory.count(ss[0].storage, "milk") != 0 or Inventory.count(ss[0].storage, "water") != 5:
		return "milk (it turns) is drunk before the stream; stored water is left: milk %d water %d" % [Inventory.count(ss[0].storage, "milk"), Inventory.count(ss[0].storage, "water")]
	_give(w, ss[0].storage, "milk", 4)
	Chronicle._eat(w, defs, orrin, "food", larders, Chronicle._food_order(defs))
	if Inventory.count(ss[0].storage, "milk") != 4:
		return "for hunger, roots, not milk"
	return ""


# --- 3. animals by barter ----------------------------------------------------------------------

## Orrin beside his store, Wren beside him, at noon on a spring day of year 1.
func _at_orrin(w: World) -> Array:
	var orrin = _who(w, "Orrin")
	var wren := w.pc_entity()
	var home := Places.home_area(w, orrin)
	orrin.pos = Places.beside(w, defs, Places.store(w, defs, orrin, home), home.get_center())
	orrin.action = null
	wren.pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos)
	wren.action = null
	return [orrin, wren]


func a_goat_bought_with_roots_in_spring() -> String:
	var w := _world()
	_season(w, 0, 3, 12)
	var both := _at_orrin(w)
	_third_goat(w)
	var orrin = both[0]
	var wren = both[1]
	_clear(w, wren.inventory)
	var line: Array = Trade.on_offer(w, defs, orrin).filter(func(l): return l.item == "animal:goat")
	if line.size() != 1 or int(line[0].qty) < 1:
		return "Orrin's goats are on his side of the table: %s" % [Trade.on_offer(w, defs, orrin)]
	var worth := Trade.value(w, defs, orrin, "animal:goat")
	# 0.71 (systems/pricing.gd): roots past what a household of two could eat before they rot are
	# worth next to nothing to him, so the spring's goods go as a basket: the roots that are worth
	# something to him, and firewood for the rest (the least he takes, found by asking)
	var Pricing = load("res://sim/systems/pricing.gd")
	var units: Array = Pricing.lot(w, defs, orrin, "roots", 80, true, []).units
	var n := 0
	while n < units.size() and float(units[n]) > 2.0 * float(defs.config.trade.rot_floor) * float(units[0]):
		n += 1
	var fw := 0
	for f in range(0, 201):
		if Trade.appraise(w, defs, wren, orrin, {"roots": n, "firewood": f} if f > 0 else {"roots": n}, {"animal:goat": 1}).ok:
			fw = f
			break
	if n < 5 or fw > 120 or not Trade.appraise(w, defs, wren, orrin, {"roots": n, "firewood": maxi(fw, 1)}, {"animal:goat": 1}).ok:
		return "a goat worth %.0f to Orrin should be had for %d roots and some firewood: %d" % [worth, n, fw]
	_give(w, wren.inventory, "roots", n)
	_give(w, wren.inventory, "firewood", maxi(fw, 1))
	var goats_before := Livestock.owned(w, "homestead").filter(func(a): return a.animal == "goat").size()
	if _go(w, {"type": "trade", "of": orrin.id, "give": {"roots": n, "firewood": maxi(fw, 1)}, "take": {"animal:goat": 1}}) != "":
		return "the trade is made"
	if w.events[-1].kind != "reply" or String(w.events[-1].data.kind) != "agreed":
		return "Orrin takes %d roots and %d firewood for a goat worth %.0f to him: %s" % [n, fw, worth, w.events[-1]]
	if Livestock.owned(w, "homestead").filter(func(a): return a.animal == "goat").size() != goats_before + 1:
		return "the goat is the homestead's"
	if Inventory.count(wren.inventory, "roots") != 0:
		return "the roots went to Orrin"
	# Too little is refused, and he says roughly what more he'd want.
	var w2 := _world()
	_season(w2, 0, 3, 12)
	var b2 := _at_orrin(w2)
	_third_goat(w2)
	_clear(w2, b2[1].inventory)
	_give(w2, b2[1].inventory, "roots", 3)
	_go(w2, {"type": "trade", "of": b2[0].id, "give": {"roots": 3}, "take": {"animal:goat": 1}})
	if w2.events[-1].kind != "reply" or String(w2.events[-1].data.kind) != "declined" or not String(w2.events[-1].data.text).contains("more"):
		return "three roots for a goat is refused, with what more he'd want: %s" % [w2.events[-1]]
	return _problems(w)


func the_village_keeps_its_last_and_its_young() -> String:
	var w := _world()
	_season(w, 0, 3, 12)
	var both := _at_orrin(w)
	_third_goat(w)
	var orrin = both[0]
	var goats: Array = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")
	if goats.size() < 2:
		return "Brackenford keeps goats: %d" % goats.size()
	var on := Trade.count_on_offer(w, defs, orrin, "animal:goat")
	if on != goats.size() - Livestock.MIN_KEPT:
		return "all but the last are on offer: %d of %d" % [on, goats.size()]
	goats[0].ai["grown_at"] = w.time + Clock.DAY * 10   # a kid
	if Trade.count_on_offer(w, defs, orrin, "animal:goat") != on - 1:
		return "a kid isn't sold"
	return ""


func selling_your_own_animal() -> String:
	var w := _world()
	_season(w, 0, 3, 12)
	var both := _at_orrin(w)
	var orrin = both[0]
	var wren = both[1]
	var hen := Livestock.keep(w, defs, "hen", "homestead", Places.free_beside(w, Rect2i(wren.pos, Vector2i.ONE), wren.pos))
	if Trade.count_to_give(w, defs, wren, "animal:hen") != 1:
		return "Wren's hen, in sight, is hers to put on the table"
	var worth := Trade.value(w, defs, orrin, "animal:hen")
	var coin := int(floor(worth / Trade.value(w, defs, orrin, "coin")))
	if coin < 1:
		return "a hen is worth a coin or more to Orrin: %.1f" % worth
	_go(w, {"type": "trade", "of": orrin.id, "give": {"animal:hen": 1}, "take": {"coin": coin}})
	if w.events[-1].kind != "reply" or String(w.events[-1].data.kind) != "agreed":
		return "Orrin buys the hen for %d coin: %s" % [coin, w.events[-1]]
	if Livestock.place_of(w, hen) != "brackenford":
		return "the hen is Brackenford's now"
	return _problems(w)


func an_animal_is_worth_its_products_to_the_seller() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var base := Trade.base_worth(defs, "animal:goat")
	var milk := Trade.base_worth(defs, "milk") * 2.0 * float(defs.config.trade.animal_days)
	if base < milk or base > milk + 40.0:
		return "a goat's plentiful worth is its milk for %d days and its carcass: %.1f against %.1f" % [int(defs.config.trade.animal_days), base, milk]
	# Hungrier, scarcer: milk is worth more to them, and so is the goat.
	var area := Places.area(w, "brackenford")
	var full := Trade.value(w, defs, orrin, "animal:goat")
	for s in Places.stores(w, defs, area):
		_clear(w, s.storage, "nutrition")
	orrin.needs["food"] = 30.0
	var hungry := Trade.value(w, defs, orrin, "animal:goat")
	if hungry <= full:
		return "a hungry place with an empty larder prizes its goats more: %.1f against %.1f" % [hungry, full]
	if defs.get_def("animals", "goat").livestock.has("price"):
		return "no fixed price any more"
	return ""


# --- 4. coin and spears ------------------------------------------------------------------------

func coin_is_worth_having() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	var cv := float(defs.config.trade.coin_value)
	if Trade.value(w, defs, orrin, "coin") != cv or Trade.value(w, defs, hale, "coin") != cv:
		return "coin is worth the same to everyone"
	orrin.needs["food"] = 20.0
	if Trade.value(w, defs, orrin, "coin") != cv:
		return "hungry or full"
	orrin.needs["food"] = 100.0
	# A day's food is a coin or three, not nine (0.50.2: coin 2).
	var day := 100.0 / float(defs.get_def("needs", "food").change.empty_after_hours) * 24.0
	var coins := day * Trade.base_worth(defs, "dried_berries") / 1.5 / cv
	if coins > 3.0 or coins < 0.5:
		return "a day's food in coin: %.2f" % coins
	if cv < 6.0:
		return "coin worth more than it was (2): %.1f" % cv
	return ""


func a_household_with_plenty_of_spears_values_one_less() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var st = Places.store(w, defs, orrin, area)
	var people := Places.members(w, "brackenford").size()
	for m in Places.members(w, "brackenford"):
		_clear(w, m.inventory)
	for s in Places.stores(w, defs, area):
		w.ledger_change("spear", -Inventory.take(s.storage, "spear", 99).qty)
	var none := Trade.value(w, defs, orrin, "spear")
	_give(w, st.storage, "spear", people)
	var one := Trade.value(w, defs, orrin, "spear")
	_give(w, st.storage, "spear", 2 * people)
	var three := Trade.value(w, defs, orrin, "spear")
	if absf(none - one) > 1e-6:
		return "one a head is what they need: full worth (%.2f, %.2f)" % [none, one]
	if absf(three - none / 3.0) > 0.01:
		return "three a head: a third (%.2f of %.2f)" % [three, none]
	# Food is valued by the needs and scarcity, not this rule.
	_give(w, st.storage, "roots", 3)
	if Trade.is_kept_thing(defs, "roots") or not Trade.is_kept_thing(defs, "hide_cloak") or Trade.is_kept_thing(defs, "coin"):
		return "kept things: gear, clothes and tools, not food or coin"
	return ""


# --- 5. tired work -----------------------------------------------------------------------------

func work_pace_falls_with_rest() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var want := {100.0: 1.0, 70.0: 1.0, 55.0: 0.9, 40.0: 0.8, 20.0: 0.75, 0.0: 0.7}
	for level in want:
		pc.needs["rest"] = level
		var p := Needs.work_pace(defs, pc)
		if absf(p - float(want[level])) > 1e-6:
			return "rest %d: pace %.3f, expected %.2f" % [int(level), p, want[level]]
	# Continuous: no step anywhere along the way.
	var last := 1.0
	for i in range(100, -1, -1):
		pc.needs["rest"] = float(i)
		var p := Needs.work_pace(defs, pc)
		if p > last + 1e-9 or last - p > 0.01:
			return "a step at rest %d: %.3f after %.3f" % [i, p, last]
		last = p
	return ""


func tired_work_is_slower_in_every_tier() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.needs["rest"] = 100.0
	var fresh := Work.labour_seconds(defs, pc, "dig_roots")
	pc.needs["rest"] = 55.0
	var tired := Work.labour_seconds(defs, pc, "dig_roots")
	if absf(float(tired) / float(fresh) - 1.0 / 0.9) > 0.01:
		return "the bubble: tired (55) is a ninth slower: %d against %d s" % [tired, fresh]
	# The hourly tier: an hour's progress at a spot (dig roots is 90 minutes: no round finishes).
	var spot := AI._nearest_tag_spot(w, defs, hale.pos, "meadow", "dig_roots")
	if spot.x < 0:
		return "a meadow spot"
	var progress := []
	for rest in [100.0, 55.0]:
		hale.needs["rest"] = rest
		hale.t2["work"] = {}
		Tiers._work_hour(w, defs, hale, "dig_roots", spot)
		progress.append(float(hale.t2.work.get("progress", 0.0)))
	if float(progress[0]) <= 0.0 or absf(float(progress[1]) / float(progress[0]) - 0.9) > 1e-6:
		return "the hourly tier: tired, an hour's work is 0.9 of a rested one: %s" % [progress]
	# The day step and tier 3: a round's hours.
	hale.needs["rest"] = 55.0
	var tired_h: float = Lazy_farming().labour_hours(defs, hale, "dig_roots")
	hale.needs["rest"] = 100.0
	var fresh_h: float = Lazy_farming().labour_hours(defs, hale, "dig_roots")
	if absf(tired_h / fresh_h - 1.0 / 0.9) > 0.01:
		return "the day step's round: %.3f h against %.3f" % [tired_h, fresh_h]
	return ""


func Lazy_farming():
	return preload("res://sim/systems/farming.gd")


# --- 6. cooked meat ----------------------------------------------------------------------------

func cook_raw_meat_at_a_fire() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var fire = null
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns") and not bool(defs.get_def("structures", s.type).get("lamp", false)) and Places.area(w, "homestead").has_point(Vector2i(s.pos[0], s.pos[1])):
			fire = s
			break
	if fire == null:
		return "a fire at home"
	fire.fuel = 20.0
	pc.pos = Places.beside(w, defs, fire, pc.pos)
	_clear(w, pc.inventory, "nutrition")
	_give(w, pc.inventory, "raw_meat", 2)
	# A round's yield scales with skill (0.75 at 0: 1.5, a world.rng draw, which 0.54's new draws moved);
	# at cooking 12 it is the full two
	pc.skills["cooking"] = 12.0
	if Work.check(w, defs, pc, "cook_meat").why != "":
		return "cook meat at a lit fire: %s" % Work.check(w, defs, pc, "cook_meat").why
	_go(w, {"type": "work", "process": "cook_meat", "repeat": true})   # 0.72.1: one at a time, so two rounds
	var t := 0
	while pc.action != null and t < 60:
		_run(w, Clock.MINUTE)
		t += 1
	if Inventory.count(pc.inventory, "cooked_meat") < 2 or Inventory.count(pc.inventory, "raw_meat") != 0:
		return "2 raw meat -> 2 cooked: %s" % [pc.inventory]
	var raw: Dictionary = defs.get_def("items", "raw_meat")
	var ck: Dictionary = defs.get_def("items", "cooked_meat")
	if float(ck.properties.nutrition) <= float(raw.properties.nutrition) or float(ck.spoilage.fresh_for_hours) <= float(raw.spoilage.fresh_for_hours):
		return "cooked feeds more and keeps longer than raw"
	if not Chronicle._food_order(defs).has("cooked_meat") or not "meal" in ck.tags:
		return "the villagers' food lists know it (the day step's order, a feast's cooked dishes)"
	return _problems(w)


# --- 7. standing torches -----------------------------------------------------------------------

## A standing torch at the homestead, out, and the stores stocked with firewood to `wood`.
func _torch(w: World, wood: int) -> Dictionary:
	var area := Places.area(w, "homestead")
	var at := Vector2i(-1, -1)
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 1):
			if at.x < 0 and Building.placement_problem(w, defs, "standing_torch", Vector2i(x, y)) == "":
				at = Vector2i(x, y)
	var t := w.add_structure(defs, "standing_torch", at, 0.0)
	for s in Places.stores(w, defs, area):
		w.ledger_change("firewood", -Inventory.take(s.storage, "firewood", 9999).qty)
	_give(w, Places.stores(w, defs, area)[0].storage, "firewood", wood)
	return t


func villagers_refuel_a_standing_torch() -> String:
	var w := _world()
	_season(w, 1, 4, 19)   # (0.72.1: torches are seen to from dusk, two hours before sunset, to dawn)
	var t := _torch(w, 200)
	var hale = _who(w, "Hale")
	# The option is offered (its score below the hearth's chore), and the work is done.
	var home := Places.area(w, "homestead")
	if Places.lamp_to_keep(w, defs, home) != t:
		return "the torch, out, wants keeping"
	if not Priorities.lamp_wood(w, defs, hale):
		return "200 firewood in summer: the woodpile can spare it: %s" % [Priorities.of(w, defs, hale).get("fuel", {})]
	_run(w, 4 * Clock.HOUR)   # (0.72.1: a log a night, burned out by the next afternoon: lit by dark)
	if float(t.get("fuel", 0.0)) <= 0.0:
		return "someone at home fed the torch by dark"
	if AI.LAMP_SCORE >= 0.22 or AI.LAMP_OUT_SCORE >= 0.4:
		return "below the hearth's chore"
	return _problems(w)


func torches_wait_while_the_woodpile_is_short() -> String:
	var w := _world()
	_season(w, 2, 4, 9)   # autumn: the winter's wood is wanted
	var t := _torch(w, 4)
	var hale = _who(w, "Hale")
	if Priorities.lamp_wood(w, defs, hale):
		return "4 firewood in autumn is short: no wood for torches"
	var want: Dictionary = Priorities.of(w, defs, hale).get("fuel", {})
	var hearths := Priorities.burn_per_day(w, defs, Places.area(w, "homestead"))
	if want.is_empty() or float(want.want) < (hearths + Places.lamps_burn_per_day(w, defs, Places.area(w, "homestead"))) * Priorities.FUEL_DAYS - 1e-6:
		return "the torch's burning counts in the firewood wanted: %s" % [want]
	_run(w, 6 * Clock.HOUR)
	if float(t.get("fuel", 0.0)) > 0.0:
		return "the torch waits; the hearth comes first"
	return _problems(w)


func the_hourly_tier_and_the_day_step_refuel_torches() -> String:
	var w := _world()
	_season(w, 1, 4, 19)
	var t := _torch(w, 200)
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	Tiers._tend_lamp(w, defs, hale, home)
	if float(t.get("fuel", 0.0)) <= 0.0:
		return "the hourly tier's arm feeds it"
	# The day step's hearth-and-lamp feeding (Chronicle._member_day; tier 3 lives the same day).
	var w2 := _world()
	_season(w2, 1, 4, 9)
	var t2 := _torch(w2, 200)
	w2.skipping = true
	Chronicle.day(w2, defs)
	w2.skipping = false
	if float(t2.get("fuel", 0.0)) <= 0.0:
		return "the day step feeds the torch"
	return ""


# --- 8. leading animals ------------------------------------------------------------------------

## Two pens at the homestead that don't touch, a hen in the first. [pen A, pen B, hen].
func _two_pens(w: World) -> Array:
	var a := w.add_structure(defs, "pen", PEN_AT)
	var area := Places.area(w, "homestead")
	var b_at := Vector2i(-1, -1)
	for y in range(area.position.y, area.end.y - 2):
		for x in range(area.position.x, area.end.x - 2):
			var p := Vector2i(x, y)
			if b_at.x < 0 and Combat.dist(p, PEN_AT) >= 6 and Combat.dist(p, area.get_center()) > Combat.dist(PEN_AT, area.get_center()) \
					and Building.placement_problem(w, defs, "pen", p) == "":   # (further from the middle than A: the day step's old pick was the nearest)
				b_at = p
	var b := w.add_structure(defs, "pen", b_at)
	var hen := Livestock.keep(w, defs, "hen", "homestead", PEN_AT + Vector2i(1, 1))
	return [a, b, hen]


func _walk_to_pen(w: World, pen: Dictionary) -> void:
	var pc := w.pc_entity()
	var to := Places.free_beside(w, Rect2i(int(pen.pos[0]), int(pen.pos[1]), 3, 3), pc.pos)
	_go(w, {"type": "walk_to", "x": to.x, "y": to.y})
	var t := 0
	while pc.action != null and t < 600:
		_run(w, Clock.MINUTE)
		t += 1
	_run(w, 30 * Clock.MINUTE)   # (0.91.1: four ways, the last of a string of hens comes in a few minutes behind)


func lead_a_hen_to_another_pen_and_it_stays() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var three := _two_pens(w)
	var pen_b: Dictionary = three[1]
	var hen = three[2]
	var pc := w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT, Vector2i(3, 3)), PEN_AT)
	var err := _go(w, {"type": "lead_animal", "animal": hen.id})
	if err != "":
		return "lead: %s" % err
	if int(hen.ai.get("led_by", -1)) != pc.id:
		return "on the rope: led_by is Wren"
	_walk_to_pen(w, pen_b)
	if Livestock.pen_at(w, defs, hen.pos) != pen_b:
		return "the hen follows Wren to the other pen and goes in: at %s, pen B at %s" % [hen.pos, pen_b.pos]
	if hen.ai.has("led_by"):
		return "in the new pen, it is let go"
	# A day on (live, then a day step): it stays in pen B.
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT, Vector2i(3, 3)), PEN_AT)
	_run(w, Clock.DAY)
	if Livestock.pen_at(w, defs, hen.pos) != pen_b:
		return "a day on, still in pen B (not pulled back to the nearer pen): %s" % [hen.pos]
	var p := _problems(w)
	if p != "":
		return p
	# The day step (a skip, tier 3) keeps it in its own pen too, not the one nearest the middle.
	var place: Dictionary = {}
	for pl in w.map.places:
		if pl.id == "homestead":
			place = pl
	Livestock.day(w, defs, place, Places.members(w, "homestead"), null)
	if Livestock.pen_at(w, defs, hen.pos) != pen_b:
		return "the day step keeps it in its own pen"
	return ""


func lead_all_the_hens_at_once() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var three := _two_pens(w)
	var pen_b: Dictionary = three[1]
	var hen = three[2]
	var hens := [hen]
	for i in 3:
		hens.append(Livestock.keep(w, defs, "hen", "homestead", PEN_AT + Vector2i(i, 0)))
	var pc := w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT, Vector2i(3, 3)), PEN_AT)
	if _go(w, {"type": "lead_animal", "animal": hen.id, "all": true}) != "":
		return "lead all"
	if hens.any(func(h): return int(h.ai.get("led_by", -1)) != pc.id):
		return "every hen in the pen is on a rope"
	_walk_to_pen(w, pen_b)
	for h in hens:
		if Livestock.pen_at(w, defs, h.pos) != pen_b or h.ai.has("led_by"):
			return "every hen is in pen B, off its rope: %s (pen B at %s, the leader at %s)" % [hens.map(func(x): return [x.pos, x.ai.has("led_by"), x.ai.get("led_from", -1)]), pen_b.pos, w.pc_entity().pos] + " %s" % [w.events.filter(func(ev): return ev.kind == "let_go_animal").map(func(ev): return [ev.t, ev.who, ev.data.why])]
	_go(w, {"type": "let_go", "animal": hen.id})
	return _problems(w)


func a_lead_ends_when_the_leader_is_too_far() -> String:
	var w := _world()
	_season(w, 1, 4, 9)
	var three := _two_pens(w)
	var hen = three[2]
	var pc := w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(PEN_AT, Vector2i(3, 3)), PEN_AT)
	_go(w, {"type": "lead_animal", "animal": hen.id})
	if _go(w, {"type": "let_go", "animal": hen.id}) != "" or hen.ai.has("led_by"):
		return "let go by hand"
	_go(w, {"type": "lead_animal", "animal": hen.id})
	pc.pos = PEN_AT + Vector2i(20, 0)
	while not w.map.walkable(pc.pos):
		pc.pos += Vector2i(1, 0)
	_run(w, 2 * Clock.MINUTE)
	if hen.ai.has("led_by"):
		return "more than %d tiles off, the rope is dropped" % Livestock.LEAD_MOST
	var orrin = _who(w, "Orrin")
	if Livestock.lead_refusal(w, defs, orrin, hen) == "":
		return "not Orrin's to lead"
	return _problems(w)


## 0.54.2 (a village keeps its last breeding pair: Livestock.MIN_KEPT 2): Brackenford's two goats
## are kept back, so one more is added where a check wants one for sale.
func _third_goat(w: World) -> void:
	var goats: Array = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat" and a.alive)
	if goats.is_empty():
		return
	var at: Vector2i = goats[0].pos
	Livestock.keep(w, defs, "goat", "brackenford", at, int(goats[0].tier))
