extends SceneTree
## 0.38 playtest ("goats were too cheap... Make sure goats can have kids, pun
## intended (as well as all other animals), and chickens can hatch from eggs"): the prices,
## kids live (both tiers) and in the day step, the young, the nest and the sitting hen,
## nothing without one, no spoiling while she sits, the store/take commands at a nest,
## a save round trip mid-clutch, villagers' nests and eggs, and a flock that stays bounded.
## tests/test_hatching.py runs it.
##   godot --headless --path game --script res://tools/check_hatching.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Codec := preload("res://sim/save/codec.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

## A free 3 x 3 of grass south-east of the homestead's hut, inside its area (check_livestock's).
const PEN_AT := Vector2i(52, 133)
const BY_PEN := Vector2i(51, 134)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["prices_are_a_real_purchase", "goats_have_kids_live_in_both_tiers", "goats_have_kids_in_the_day_step",
			"the_young_give_nothing_until_grown", "eggs_hatch_under_a_sitting_hen", "nothing_hatches_without_a_hen",
			"the_nest_is_not_a_store", "a_save_keeps_the_clutch_exactly", "villagers_build_a_nest_and_set_eggs",
			"villagers_set_eggs_in_every_tier", "the_flock_stays_bounded"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7, with_people := false) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time an hour at a time, keeping the player character alive and well.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		seconds -= s


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _hatched(w: World) -> Array:
	return _events(w, "born_animal").filter(func(ev): return bool(ev.data.get("hatched", false)))


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _herd(w: World, place: String, kind := "") -> Array:
	return Livestock.owned(w, place).filter(func(a): return kind == "" or a.animal == kind)


func _pen(w: World) -> Dictionary:
	return w.add_structure(defs, "pen", PEN_AT)


## The homestead's pen, a nest beside it, and `hens` hens in the pen.
func _coop(w: World, hens := 2) -> Dictionary:
	var pen := _pen(w)
	var at := Livestock.nest_site(w, defs, Places.area(w, "homestead"), "nest")
	assert(at.x >= 0, "no room for a nest beside the pen")
	var nest := w.add_structure(defs, "nest", at)
	for i in hens:
		Livestock.keep(w, defs, "hen", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	return nest


## Noon of a day in a season: 0 spring, 1 summer, 2 autumn, 3 winter (of the first year).
func _season(w: World, index: int, day_in := 0, hour := 12) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _beside(w: World, s: Dictionary) -> Vector2i:
	return Places.beside(w, defs, s, Vector2i(s.pos[0], s.pos[1]) + Vector2i(0, 1))


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _far(w: World) -> Vector2i:
	var village := Places.area(w, "brackenford").get_center()
	for y in range(0, w.map.height, 3):
		for x in range(0, w.map.width, 3):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and (p - w.map.spawn).length() > 70.0 and (p - village).length() > 70.0:
				return p
	return w.map.spawn


func _worth(price: Array) -> float:
	var v := 0.0
	for st in price:
		v += Trade.base_worth(defs, String(st.item)) * int(st.qty)
	return v


# --- scenarios ------------------------------------------------------------------------

## A goat is several days' work; a hen about a day's; both paid back by what they give within
## a season or two. 0.50.3: no fixed price: each is bartered for at its worth (Trade.animal_worth),
## so here the plentiful worth, and a hen bought from Orrin with coin on the trade sheet.
func prices_are_a_real_purchase() -> String:
	var gw: float = Trade.base_worth(defs, "animal:goat")
	var hw: float = Trade.base_worth(defs, "animal:hen")
	# Orrin's wage (map.json): 8 dried berries for two rounds of chopping, two hours.
	var per_hour := _worth([{"item": "dried_berries", "qty": 8}]) / 2.0
	if gw / per_hour < 3.0 * 8.0 or gw / per_hour > 14.0 * 8.0:
		return "a goat should be three days' to a couple of weeks' work: %.0f worth, %.1f hours" % [gw, gw / per_hour]
	if hw / per_hour < 4.0 or hw >= gw / 2.0:
		return "a hen should be most of a day's work and well under a goat: %.0f worth" % hw
	if gw / float(defs.config.trade.coin_value) > 40.0:
		return "a goat should be within reach in coin (Orrin keeps 20): %.0f coin" % (gw / float(defs.config.trade.coin_value))
	var milk: float = Trade.base_worth(defs, "milk") * int(defs.get_def("animals", "goat").livestock.product.qty)
	var payback := gw / milk
	if payback < 10.0 or payback > 2.0 * float(defs.config.calendar.season_days) * 2.0:
		return "a goat should pay for itself in milk within a season or two: %.1f days" % payback
	# Bought in play: a hen from Orrin, the coin into his store.
	var w := _world(7, true)
	var wren := w.pc_entity()
	var orrin = _who(w, "Orrin")
	wren.pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos)
	Sim.run(w, defs, 60)
	orrin.action = null
	var opts := {}
	for o in Requests.options(w, defs, wren, orrin):
		opts[o[0]] = o[2]
	if not opts.has("buy_animal:hen"):
		return "Orrin should have a hen to part with: %s" % [opts.keys()]
	var coin := int(ceil(float(Trade.appraise(w, defs, wren, orrin, {}, {"animal:hen": 1}).need) / float(defs.config.trade.coin_value)))   # (0.71: his worth of the hen he'd part with, systems/pricing.gd)
	var table := {"type": "trade", "of": orrin.id, "give": {"coin": coin}, "take": {"animal:hen": 1}}
	if _go(w, table) == "" and w.events[-1].kind == "reply" and w.events[-1].data.kind == "agreed":
		return "without the coin the hen can't be had"
	_give(w, wren.inventory, "coin", coin)
	if _go(w, table) != "" or w.events[-1].data.get("kind", "") != "agreed":
		return "buying a hen for %d coin: %s" % [coin, w.events[-1]]
	if _events(w, "bought_animal").size() != 1:
		return "a hen bought"
	if Inventory.count(wren.inventory, "coin") != 0:
		return "the coin should be paid in full"
	return _problems(w)


## Live play, the bubble and the settlement tier: a spring day's turn brings a kid to two
## fed grown goats (the chance raised to a certainty for the check, then put back).
func goats_have_kids_live_in_both_tiers() -> String:
	var breeds: Dictionary = defs.get_def("animals", "goat").livestock.breeds
	var was: float = float(breeds.chance_per_day)
	breeds.chance_per_day = 1.0
	var out := ""
	for tier in [1, 2]:
		var w := _world(5)
		var pen := _pen(w)
		_season(w, 0, 2, 20)
		for i in 2:
			Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))   # (x PLAIN_BIRTH: the raised chance is a certainty)
		var pc := w.pc_entity()
		pc.pos = BY_PEN if tier == 1 else _far(w)
		Tiers.update(w, defs)
		_run(w, 6 * Clock.HOUR)   # over midnight
		var kids := _events(w, "born_animal")
		if kids.size() != 1:
			out = "tier %d: a kid at the day's turn, got %d" % [tier, kids.size()]
			break
		var kid = w.entities[kids[0].who[0]]
		if kid.animal != "goat" or Livestock.place_of(w, kid) != "homestead" or kid.tier != tier or not Livestock.young(w, kid):
			out = "tier %d: the kid is the homestead's young goat in its tier: %s tier %d" % [tier, kid.name, kid.tier]
			break
		if kid.name != "Kid":
			out = "a young goat is called a kid: %s" % kid.name
			break
		var p := _problems(w)
		if p != "":
			out = p
			break
	breeds.chance_per_day = was
	return out


## The day step: a spring of day steps at Brackenford brings kids (its two goats), and never
## past max_herd. Three worlds' springs: a
## spring's chance is about 2 kids a world, so none in all three would be a fault.
func goats_have_kids_in_the_day_step() -> String:
	var born := 0
	for p_seed in [11, 12, 13]:
		var w := _world(p_seed, true)
		w.skipping = true
		while Clock.season(w.time + Clock.DAY, defs.config.calendar) == "spring":
			Chronicle.day(w, defs)
		var kids := _events(w, "born_animal").filter(func(ev): return ev.data.animal == "goat")
		born += kids.size()
		for ev in kids:
			if not Livestock.young(w, w.entities[ev.who[0]]):
				return "a kid born this spring is young"
		if _herd(w, "brackenford", "goat").size() > int(defs.get_def("animals", "goat").livestock.breeds.max_herd):
			return "past max_herd"
		var p := _problems(w)
		if p != "":
			return p
	return "" if born > 0 else "three springs of day steps should bring Brackenford a kid"


## A kid or a chick gives nothing, doesn't breed, isn't sold; grown, it is an ordinary one.
func the_young_give_nothing_until_grown() -> String:
	var w := _world(5)
	var pen := _pen(w)
	_season(w, 0, 1)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	Livestock._newborn(w, defs, goat)
	if not Livestock.young(w, goat) or Livestock.yield_ready(w, defs, goat):
		return "a kid gives no milk"
	if not Livestock.state_words(w, defs, goat).contains("Young"):
		return "its sheet says it's young: %s" % Livestock.state_words(w, defs, goat)
	if Livestock._sellable(w, goat):
		return "a kid isn't sold"
	w.time += int(float(defs.get_def("animals", "goat").livestock.young_days) * Clock.DAY) + Clock.HOUR
	Livestock.hour(w, defs, goat)
	if Livestock.young(w, goat) or goat.ai.has("grown_at") or goat.name != "Goat" or not Livestock.yield_ready(w, defs, goat):
		return "grown, it's a goat that gives milk: %s %s" % [goat.name, goat.ai]
	return _problems(w)


## Spring: eggs set in the nest from the pack (store with `at`) are sat on, don't spoil,
## the hen lays nothing meanwhile, and after `days` they hatch into the homestead's chicks.
func eggs_hatch_under_a_sitting_hen() -> String:
	var w := _world(5)
	_season(w, 0, 1, 8)
	var nest := _coop(w, 2)
	var pc := w.pc_entity()
	pc.pos = _beside(w, nest)
	_give(w, pc.inventory, "egg", 4)
	if _go(w, {"type": "store", "item": "egg", "qty": 4, "at": nest.id}) != "":
		return "setting eggs"
	if Livestock.nest_eggs(defs, nest) != 4 or Inventory.count(pc.inventory, "egg") != 0:
		return "the eggs should be in the nest"
	_run(w, 2 * Clock.HOUR)
	if not nest.has("hen") or int(nest.get("brood", 0)) < 1:
		return "a hen should be sitting: %s" % [nest]
	var spoil0: float = float(nest.storage[0].spoil)   # (the eggs aged until she settled, within the hour)
	var hen = w.entities[int(nest.hen)]
	if int(hen.ai.get("sitting", -1)) != nest.id or Livestock.yield_ready(w, defs, hen):
		return "the sitting hen is marked and lays nothing"
	if Livestock.nest_refusal(w, defs, nest, "egg") == "":
		return "a clutch being sat takes no more eggs"
	if not Livestock.nest_words(w, defs, nest).contains("sitting"):
		return "the nest says a hen is sitting: %s" % Livestock.nest_words(w, defs, nest)
	var hatch_h := int(float(defs.get_def("animals", "hen").livestock.hatches.days) * 24.0)
	_run(w, (hatch_h - 4) * Clock.HOUR)
	if Livestock.nest_eggs(defs, nest) != 4 or absf(float(nest.storage[0].spoil) - spoil0) > 1e-6:
		return "sat on, the eggs don't spoil: %s -> %s" % [spoil0, nest.storage]
	if not _hatched(w).is_empty():
		return "too soon to hatch"
	_run(w, 4 * Clock.HOUR)
	var chicks := _hatched(w)
	if chicks.is_empty():
		return "the clutch should have hatched (seed 5): %s" % [nest]
	if Livestock.nest_eggs(defs, nest) != 0 or nest.has("hen") or nest.has("brood") or hen.ai.has("sitting"):
		return "the clutch is done and the hen gets up: %s %s" % [nest, hen.ai]
	for ev in chicks:
		var c = w.entities[ev.who[0]]
		if c.animal != "hen" or Livestock.place_of(w, c) != "homestead" or not Livestock.young(w, c) or c.name != "Chick":
			return "a chick is the homestead's young hen: %s" % c.name
	if not w.events.any(func(ev): return ev.kind == "born_animal" and bool(ev.data.get("hatched", false))):
		return "a chick at home is history"
	if _herd(w, "homestead", "hen").size() != 2 + chicks.size():
		return "the flock counts its chicks"
	return _problems(w)


## No hen within reach: nothing sits, the eggs spoil as in the open. Out of season, a hen
## beside it doesn't go broody.
func nothing_hatches_without_a_hen() -> String:
	var w := _world(5)
	_season(w, 0, 1, 8)
	var nest := _coop(w, 0)
	_give(w, nest.storage, "egg", 4)
	_run(w, 7 * Clock.DAY)
	if not _hatched(w).is_empty() or nest.has("hen"):
		return "no hen, no chicks"
	if Livestock.nest_eggs(defs, nest) == 4 and float(nest.storage[0].spoil) <= 0.0:
		return "unsat eggs should spoil: %s" % [nest.storage]
	if not Livestock.nest_words(w, defs, nest).contains("within") and Livestock.nest_eggs(defs, nest) > 0:
		return "the nest says no hen is near: %s" % Livestock.nest_words(w, defs, nest)
	var x := _world(5)
	_season(x, 2, 1, 8)   # autumn
	var xnest := _coop(x, 2)
	_give(x, xnest.storage, "egg", 4)
	_run(x, 7 * Clock.DAY)
	if not _hatched(x).is_empty() or xnest.has("hen"):
		return "no hen goes broody in autumn"
	if not Livestock.nest_words(x, defs, xnest).contains("broody") and Livestock.nest_eggs(defs, xnest) > 0:
		return "the nest says why: %s" % Livestock.nest_words(x, defs, xnest)
	# A clutch whose hen is taken off it goes cold.
	var y := _world(5)
	_season(y, 0, 1, 8)
	var ynest := _coop(y, 1)
	_give(y, ynest.storage, "egg", 3)
	_run(y, 3 * Clock.HOUR)
	var yhen = y.entities.get(int(ynest.get("hen", -1)))
	if yhen == null:
		return "the one hen should sit"
	yhen.pos = _far(y)   # carried off
	_run(y, (Livestock.COLD_HOURS + 1) * Clock.HOUR)
	if ynest.has("brood") or ynest.has("hen") or yhen.ai.has("sitting"):
		return "a clutch left half a day goes cold: %s" % [ynest]
	return _problems(w) + _problems(x) + _problems(y)


## A nest takes eggs only, up to its clutch; nobody stocks it, eats from it or raids it;
## the Pack sheet's store beside it is the hut's, not the nest; taking them back is a take.
func the_nest_is_not_a_store() -> String:
	var w := _world(5)
	_season(w, 0, 1, 8)
	var nest := _coop(w, 2)
	var pc := w.pc_entity()
	pc.pos = _beside(w, nest)
	_give(w, pc.inventory, "berries", 3)
	_give(w, pc.inventory, "egg", 9)
	if _go(w, {"type": "store", "item": "berries", "qty": 3, "at": nest.id}) == "":
		return "berries don't go in a nest"
	if _go(w, {"type": "store", "item": "egg", "qty": 9, "at": nest.id}) != "":
		return "eggs do"
	var clutch := int(defs.get_def("animals", "hen").livestock.hatches.clutch)
	if Livestock.nest_eggs(defs, nest) != clutch or Inventory.count(pc.inventory, "egg") != 9 - clutch:
		return "a nest takes a clutch (%d), the rest stay in the pack: %d" % [clutch, Livestock.nest_eggs(defs, nest)]
	if Commands.store_near(w, defs, pc.pos) == nest:
		return "the store beside you is never the nest"
	var home := Places.area(w, "homestead")
	if Places.stores(w, defs, home).has(nest) or Places.store(w, defs, pc, home) == nest or Places.food_at(w, defs, home) > 0.0 and Places.stock(w, defs, home).has(nest.storage[0]):
		return "a nest isn't a home store"
	if _go(w, {"type": "take", "item": "egg", "qty": 2, "at": nest.id}) != "":
		return "taking eggs back from your own nest"
	if Livestock.nest_eggs(defs, nest) != clutch - 2:
		return "two taken back"
	if _go(w, {"type": "store", "item": "egg", "qty": 1, "at": 999999}) == "":
		return "a nest that isn't there"
	return _problems(w)


## Codec round trip mid-clutch: the hours sat, the hen, her mark, the eggs' age; then both
## worlds hatch the same.
func a_save_keeps_the_clutch_exactly() -> String:
	var w := _world(5)
	_season(w, 0, 1, 8)
	var nest := _coop(w, 2)
	_give(w, nest.storage, "egg", 4)
	_run(w, 30 * Clock.HOUR)
	if int(nest.get("brood", 0)) < 24:
		return "a day and more sat: %s" % [nest]
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = r.world
	if w2 == null:
		return "the round trip: %s" % [r]
	w2.checks = true
	var n2 = Livestock.structure(w2, nest.id)
	for k in ["brood", "hen"]:
		if n2 == null or not n2.has(k) or not n2[k] is int or int(n2[k]) != int(nest[k]):
			return "the nest's %s should come back as saved: %s vs %s" % [k, n2, nest]
	var h2 = w2.entities.get(int(nest.hen))
	if h2 == null or int(h2.ai.get("sitting", -1)) != nest.id:
		return "the hen's mark should come back"
	if _form(w) != _form(w2):
		return "the save form should round-trip"
	_run(w, 5 * Clock.DAY)
	_run(w2, 5 * Clock.DAY)
	if _form(w) != _form(w2):
		return "the clutch went differently after a reload"
	if _hatched(w).is_empty():
		return "it should have hatched by now"
	return _problems(w2)


## Brackenford's hens and pen and no nest: a nest is wanted, planned beside the pen, built
## (the day step), and eggs to spare go in; a spring later there are chicks.
func villagers_build_a_nest_and_set_eggs() -> String:
	var w := _world(7, true)
	var village := Places.area(w, "brackenford")
	if Livestock.nest_wanted(w, defs, "brackenford", village) != "nest":
		return "Brackenford (four hens, a pen) wants a nest"
	if Livestock.nest_wanted(w, defs, "homestead", Places.area(w, "homestead")) != "":
		return "the player's home is the player's to build"
	if not Priorities.of(w, defs, _who(w, "Orrin")).has("nest"):
		return "Orrin's household priorities want a nest: %s" % [Priorities.of(w, defs, _who(w, "Orrin")).keys()]
	w.skipping = true
	var built = null
	for d in 12:
		Chronicle.day(w, defs)
		for s in w.structures:
			if s.type == "nest" and village.has_point(Vector2i(s.pos[0], s.pos[1])):
				built = s
		if built != null:
			break
	if built == null:
		return "the day step should plan and build a nest at Brackenford: plans %s" % [w.plans]
	var pen = Livestock.nearest_pen(w, defs, village, village.get_center())
	if not Places.touches(defs, built, Vector2i(pen.pos[0], pen.pos[1])) and Building.plan_at(w, defs, Vector2i(built.pos[0], built.pos[1])) == null:
		var fp: Array = defs.get_def("structures", pen.type).footprint
		if not Rect2i(pen.pos[0] - 1, pen.pos[1] - 1, fp[0] + 2, fp[1] + 2).has_point(Vector2i(built.pos[0], built.pos[1])):
			return "the nest stands beside the pen: %s, pen %s" % [built.pos, pen.pos]
	var store = Places.store(w, defs, _who(w, "Orrin"), village)
	_give(w, store.storage, "egg", 6)   # eggs to spare
	_give(w, store.storage, "dried_meat", 60)   # and food enough at home
	var set_any := false
	var chicks := 0
	for d in 20:
		Chronicle.day(w, defs)
		set_any = set_any or _events(w, "stored").any(func(ev): return int(ev.data.get("in", -1)) == built.id)
		chicks = _hatched(w).filter(func(ev): return ev.data.place == "brackenford").size()
		if chicks > 0:
			break
	if not set_any:
		return "the village should set eggs in its nest"
	if chicks == 0:
		return "and have chicks within a spring: nest %s" % [built]
	return _problems(w)


## Villagers set eggs live: the hourly tier's tend and the bubble's walk to the nest.
func villagers_set_eggs_in_every_tier() -> String:
	for tier in [2, 1]:
		var w := _world(7, true)
		_season(w, 0, 2, 9)
		var village := Places.area(w, "brackenford")
		var pen = Livestock.nearest_pen(w, defs, village, village.get_center())
		var at := Livestock.nest_site(w, defs, village, "nest")
		var nest := w.add_structure(defs, "nest", at)
		var orrin = _who(w, "Orrin")
		var store = Places.store(w, defs, orrin, village)
		_give(w, store.storage, "egg", 6)
		_give(w, store.storage, "dried_meat", 60)
		var job := Livestock.egg_job(w, defs, orrin, village, store)
		if job.is_empty() or int(job.nest) != nest.id:
			return "Orrin should want to set eggs: %s (pen %s, nest %s)" % [job, pen.pos, at]
		# The AI's animal work offers it once the day's milk and eggs are in (it ranks with care).
		for a in Livestock.owned(w, "brackenford"):
			a.ai["yielded_day"] = Clock.day(w.time)
		var next := Livestock.next_job(w, defs, orrin, village, store)
		if String(next.get("kind", "")) != "set_eggs":
			return "with the day's yield in, setting eggs is the herd's next job: %s" % [next]
		var no_food := _world(7, true)
		_season(no_food, 0, 2, 9)
		no_food.add_structure(defs, "nest", Livestock.nest_site(no_food, defs, village, "nest"))
		var nf_store = Places.store(no_food, defs, _who(no_food, "Orrin"), village)
		for s in Places.stores(no_food, defs, village):
			for st in s.storage.duplicate():
				if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					s.storage.erase(st)
					no_food.ledger_change(st.item, -int(st.qty))
		_give(no_food, nf_store.storage, "egg", 2)
		if float(Places.food_days(no_food, defs, "brackenford", Priorities._per_day(defs, "nutrition")).days) >= Livestock.SPARE_FOOD_DAYS:
			return "two eggs should be short of food to spare"
		if not Livestock.egg_job(no_food, defs, _who(no_food, "Orrin"), village, nf_store).is_empty():
			return "a household short of food eats its eggs rather than set them"
		if tier == 2:
			w.pc_entity().pos = _far(w)
			Tiers.update(w, defs)
			if orrin.tier != 2:
				return "Orrin should be away"
			Livestock.tier2_tend(w, defs, orrin, job, village)
			if Livestock.nest_eggs(defs, nest) != int(job.qty):
				return "the hourly tier sets the eggs at once: %d" % Livestock.nest_eggs(defs, nest)
		else:
			w.pc_entity().pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos)
			Tiers.update(w, defs)
			for i in 40:
				Livestock.act(w, defs, orrin, job)
				_run(w, 5 * Clock.MINUTE)
				if Livestock.nest_eggs(defs, nest) > 0:
					break
			if Livestock.nest_eggs(defs, nest) == 0:
				return "in the bubble Orrin fetches eggs and walks them to the nest: %s at %s" % [orrin.action, orrin.pos]
			# And the AI picks it on its own (a spring morning, eggs in the store, nothing pressing).
		var p := _problems(w)
		if p != "":
			return "tier %d: %s" % [tier, p]
	return ""


## Two years of day steps: Brackenford's flock and herd stay under their caps, chicks and
## kids come, and the ledger stays straight.
func the_flock_stays_bounded() -> String:
	var w := _world(13, true)
	w.skipping = true
	var max_flock := int(defs.get_def("animals", "hen").livestock.hatches.max_flock)
	var max_herd := int(defs.get_def("animals", "goat").livestock.breeds.max_herd)
	var most := 0
	var village := Places.area(w, "brackenford")
	for d in 120:
		Chronicle.day(w, defs)
		var hens := _herd(w, "brackenford", "hen").size()
		most = maxi(most, hens)
		if hens > max_flock:
			return "day %d: %d hens, the cap is %d" % [d, hens, max_flock]
		if _herd(w, "brackenford", "goat").size() > max_herd:
			return "day %d: too many goats" % d
		var store = Places.store(w, defs, _who(w, "Orrin"), village) if _who(w, "Orrin") != null else null
		if store != null and d % 10 == 0:
			_give(w, store.storage, "dried_meat", 20)   # keep the village fed enough to spare eggs
	if _hatched(w).filter(func(ev): return ev.data.place == "brackenford").is_empty():
		return "two springs should bring chicks (most hens %d)" % most
	return _problems(w)
