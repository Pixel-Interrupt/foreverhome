extends SceneTree
## Livestock (Slice 5): the village herd, buying a goat and leading it home, the pen,
## milking, winter hunger and hay, wolves and pens, kids in spring, the day step, the tiers,
## the AI, the Do sheet's reasons, slaughter, strays, saves, old worlds gaining the pen.
## tests/test_livestock.py runs it.
##   godot --headless --path game --script res://tools/check_livestock.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Trade := preload("res://sim/systems/trade.gd")   # 0.50.3: animals bartered for
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const Vocab := preload("res://sim/defs/vocab.gd")

## A free 3 x 3 of grass south-east of the homestead's hut, inside its area.
const PEN_AT := Vector2i(52, 133)
## A tile beside that pen.
const BY_PEN := Vector2i(51, 134)

var defs: Defs
var fixtures := ""
var playtest := ""   # 0.79: --playtest <world file>: an older world loads clean without manure or care


func _initialize() -> void:
	var args := Args.parse()
	fixtures = args.get("fixtures", "")
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["data_and_the_village_herd", "buy_a_goat_and_it_follows_you_home", "a_pen_keeps_the_goat",
			"milk_when_fed_once_a_day", "hungry_in_winter_without_hay", "cut_hay_in_season",
			"wolves_take_loose_goats_not_penned_ones", "a_kid_in_spring", "a_lamb_is_born_beside_its_mother", "the_day_step_tends_the_herd",
			"the_tier_change_keeps_the_herd", "the_ai_tends_in_the_bubble", "the_sheet_and_its_reasons",
			"slaughter_for_meat_and_hide", "a_loose_goat_away_from_home_may_stray", "a_herd_survives_a_save",
			"an_old_world_gains_the_pen_once",
			"products_and_young_at_the_plain_rate", "animals_feed_themselves_in_every_tier",
			"an_old_world_loses_care_manure_and_mucking", "the_playtest_world_loads_clean", "hens_eat_seed_corn_but_the_village_keeps_its_seed"]:
		if args.has("only") and name != String(args.only):
			continue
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


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _count(stacks: Array, item: String) -> int:
	return Inventory.count(stacks, item)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


## The living animals of a kind a place keeps.
func _herd(w: World, place: String, kind := "") -> Array:
	return Livestock.owned(w, place).filter(func(a): return kind == "" or a.animal == kind)


## A pen standing at the homestead, built outright.
func _pen(w: World) -> Dictionary:
	var why := Building.placement_problem(w, defs, "pen", PEN_AT)
	assert(why == "", "no room for a pen at %s: %s" % [PEN_AT, why])
	return w.add_structure(defs, "pen", PEN_AT)


## Noon of a day in a season: 0 spring, 1 summer, 2 autumn, 3 winter (of the first year).
func _season(w: World, index: int, day_in := 0) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + 12 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## A walkable tile far from every settlement (the people drop to the settlement tier).
func _far(w: World) -> Vector2i:
	var village := Places.area(w, "brackenford").get_center()
	for y in range(0, w.map.height, 3):
		for x in range(0, w.map.width, 3):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and (p - w.map.spawn).length() > 70.0 and (p - village).length() > 70.0:
				return p
	return w.map.spawn


## A walkable tile outside every place's area, `margin` tiles clear of the nearest one and
## of any fire's warmth, as close to `from` as such a tile comes (check_combat's).
func _wild_tile(w: World, from: Vector2i, margin := 6) -> Vector2i:
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.warmth_at(p) > 0.0:
					continue
				var clear := true
				for pl in w.map.places:
					if _dist_to(Places.area(w, pl.id), p) < margin:
						clear = false
				if clear:
					return p
	return Vector2i(-1, -1)


static func _dist_to(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


## A walkable, unbuilt tile `d` away from `from`.
func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


func _made(w: World, pid: String, by := -1) -> Array:
	return _events(w, "made").filter(func(ev): return ev.data.process == pid and (by < 0 or ev.who[0] == by))


# --- scenarios ------------------------------------------------------------------------

func data_and_the_village_herd() -> String:
	for kind in ["goat", "hen"]:
		var d: Dictionary = defs.get_def("animals", kind)
		if not d.has("livestock") or d.has("spawn"):
			return "%s should be kept (a livestock block) and never spawn" % kind
	for kind in ["wolf", "deer"]:
		if not defs.get_def("animals", kind).has("spawn"):
			return "%s should still be wild" % kind
	var pen: Dictionary = defs.get_def("structures", "pen")
	if not "pen" in pen.get("station_tags", []) or float(pen.get("properties", {}).get("security", 0.0)) <= 0.0 or not pen.has("build"):
		return "the pen should be a buildable pen station with security"
	for pid in ["milk_goat", "collect_eggs", "feed_goat", "feed_hen", "slaughter_goat", "slaughter_hen"]:
		if not defs.get_def("processes", pid).has("animal_work"):
			return "%s should be animal work" % pid
	if Livestock.process_for(defs, "goat", "yield") != "milk_goat" or Livestock.process_for(defs, "hen", "feed") != "feed_hen":
		return "the processes should be found by kind and work"
	if not defs.has("skills", "animal_handling") or not defs.has("items", "milk") or not defs.has("items", "egg") or not defs.has("items", "hay"):
		return "the skill and the products should exist"
	if defs.get_def("items", "hay").get("properties", {}).get("nutrition", 0.0) > 0.0:
		return "hay isn't food for people"
	var w := _world(7, true)
	var goats := _herd(w, "brackenford", "goat")
	var hens := _herd(w, "brackenford", "hen")
	if goats.size() != 2 or hens.size() != 4:
		return "Brackenford should keep two goats and four hens, has %d and %d" % [goats.size(), hens.size()]
	for a in goats + hens:
		if not a.persistent or int(a.owner) != int(w.place_ids.brackenford) or Livestock.pen_at(w, defs, a.pos) == null or Livestock.hungry(a):
			return "the village's animals should be persistent, the village's, penned and fed: %s at %s (owner %d)" % [a.name, a.pos, a.owner]
	if not _herd(w, "homestead").is_empty():
		return "the homestead starts with no animals"
	if Livestock.place_of(w, goats[0]) != "brackenford":
		return "place_of should name the village"
	for i in 1000:  # spring: deer may come; goats and hens never do
		Animals.spawn_tick(w, defs)
	if _herd(w, "brackenford").size() != 6:
		return "the herd changed while wild animals spawned"
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "animal" and e.animal in ["goat", "hen"] and int(e.owner) < 0 and not Feral.is_feral(e):   # (0.48: the feral herds are placed, not spawned)
			return "a wild %s appeared" % e.animal
	if Animals.alive_count(w) > Animals.MAX_ALIVE:
		return "kept animals shouldn't count toward the wild cap"
	Animals.clear(w)
	if _herd(w, "brackenford").size() != 6:
		return "clearing the wild animals should leave the herd"
	return _problems(w)


func buy_a_goat_and_it_follows_you_home() -> String:
	var w := _world(7, true)
	_third_goat(w)
	var wren := w.pc_entity()
	var orrin = _who(w, "Orrin")
	wren.pos = _tile_at(w, orrin.pos, 1)
	Sim.run(w, defs, 60)
	orrin.action = null
	var by := {}
	for o in Requests.options(w, defs, wren, orrin):
		by[o[0]] = o[2]
	if not by.has("buy_animal:goat") or not by.has("buy_animal:hen"):
		return "Orrin should offer a goat and a hen: %s" % [by.keys()]
	# 0.50.3: bartered for on the trade sheet (Trade's `animal:goat` line), at its worth to Orrin.
	if by["buy_animal:goat"] != "":
		return "the row should be open (it leads to the trade sheet): '%s'" % by["buy_animal:goat"]
	if _go(w, {"type": "ask", "of": orrin.id, "request": "buy_animal:goat"}).find("trade sheet") < 0:
		return "asking outright points to the trade sheet"
	var worth: float = Trade.appraise(w, defs, wren, orrin, {}, {"animal:goat": 1}).need   # (0.71: his worth of the goat he'd part with, systems/pricing.gd)
	var coin := int(ceil(worth / float(defs.config.trade.coin_value))) + 1
	var refused := _go(w, {"type": "trade", "of": orrin.id, "give": {"coin": coin}, "take": {"animal:goat": 1}})
	if refused == "" and w.events[-1].kind == "reply" and w.events[-1].data.kind == "agreed":
		return "with no coin in the pack the trade can't go through"
	_give(w, wren, "coin", coin)
	var price := [{"item": "coin", "qty": coin}]
	var store = Places.store(w, defs, orrin, Places.area(w, "brackenford"))
	var before := {}
	for st in price:
		before[st.item] = _count(store.storage, st.item)
	var err := _go(w, {"type": "trade", "of": orrin.id, "give": {"coin": coin}, "take": {"animal:goat": 1}})
	if err != "":
		return "buying: %s" % err
	if w.events[-1].kind != "reply" or w.events[-1].data.kind != "agreed":
		return "Orrin should agree: %s" % [w.events[-1]]
	var bought := _events(w, "bought_animal")
	if bought.size() != 1 or bought[0].who[0] != wren.id or bought[0].data.animal != "goat":
		return "a bought_animal event: %s" % [bought]
	var goat = w.entities[bought[0].who[2]]
	if int(goat.owner) != int(w.place_ids.homestead) or Livestock.place_of(w, goat) != "homestead":
		return "the goat should be the homestead's now (owner %d)" % goat.owner
	for st in price:
		if _count(wren.inventory, st.item) != 0 or _count(store.storage, st.item) != int(before[st.item]) + int(st.qty):
			return "the price (%s) should move to Orrin's store" % st.item
	var last: Array = Requests.options(w, defs, wren, orrin).filter(func(o): return o[0] == "buy_animal:goat")
	if _herd(w, "brackenford", "goat").size() != Livestock.MIN_KEPT or last.size() != 1 or not String(last[0][2]).contains("won't sell"):
		return "Orrin keeps his last pair of goats (and the row says so, greyed): %s" % [last]
	# 0.50.3 (playtest: "no teleporting"): not set down beside her: led, it walks over a step at a time
	if int(goat.ai.get("led", -1)) != wren.id:
		return "the goat should be led by Wren (%s)" % [goat.ai]
	var p := _problems(w)
	if p != "":
		return p
	# Led home: it follows her, and stays with her at the homestead.
	err = _go(w, {"type": "walk_to", "x": 52, "y": 131})
	if err != "":
		return err
	_run(w, 4 * Clock.HOUR)
	if wren.pos != Vector2i(52, 131):
		return "Wren should be home by now (at %s)" % wren.pos
	if not goat.alive or not w.entities.has(goat.id):
		return "the goat should have come through"
	# (It follows whoever of its household is nearest: Tamsin, out about the place, will do.)
	var near_keeper = Livestock._nearest_keeper(w, goat, "homestead")
	var with_keeper: bool = near_keeper != null and Combat.dist(goat.pos, near_keeper.pos) <= 3
	if not with_keeper and (not Places.area(w, "homestead").has_point(goat.pos) or Combat.dist(goat.pos, wren.pos) > 12):
		var k = near_keeper
		return "the goat should have followed her home (it's at %s, Wren at %s; nearest keeper %s at %s, doing %s)" % [goat.pos, wren.pos, k.name if k != null else "-", k.pos if k != null else "-", k.action if k != null else "-"]
	return _problems(w)


func a_pen_keeps_the_goat() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var goat := Livestock.keep(w, defs, "goat", "homestead", _tile_at(w, wren.pos, 2))
	var err := _go(w, {"type": "place_plan", "structure": "pen", "x": PEN_AT.x, "y": PEN_AT.y})
	if err != "":
		return err
	wren.pos = BY_PEN
	err = _go(w, {"type": "build"})
	if not err.begins_with("It still needs"):
		return "a pen needs materials: '%s'" % err
	_give(w, wren, "poles", 6)
	_give(w, wren, "thatch", 4)
	err = _go(w, {"type": "build"})
	if err != "":
		return err
	_run(w, 5 * Clock.HOUR)
	if w.plans.size() != 1:
		return "six labour hours: not done after five"
	_run(w, Clock.HOUR + 10 * 60)
	var pen = Livestock.pen_at(w, defs, PEN_AT)
	if not w.plans.is_empty() or pen == null:
		return "the pen should stand after six labour hours"
	_run(w, Clock.HOUR)
	if Livestock.pen_at(w, defs, goat.pos) == null:
		return "a loose goat near its place's new pen should walk into it (it's at %s)" % goat.pos
	if not Combat.safe_livestock(w, defs, goat):
		return "a penned goat is safe from wolves"
	var spots := {}
	for h in 12:
		_run(w, Clock.HOUR)
		if Livestock.pen_at(w, defs, goat.pos) == null:
			return "the goat left the pen (at %s)" % goat.pos
		spots[goat.pos] = true
	if spots.size() < 2:
		return "a penned goat should potter about the pen"
	return _problems(w)


func milk_when_fed_once_a_day() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var pen := _pen(w)
	var a := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	var b := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	wren.pos = BY_PEN
	var opts := {}
	for o in Work.options(w, defs, wren):
		opts[o[0]] = o[1]
	if not opts.has("milk_goat") or opts.milk_goat != "":
		return "beside the pen, milking should be on offer: %s" % [opts]
	if Livestock.near(w, defs, wren, "goat").size() != 2:
		return "both penned goats are within reach from beside the pen"
	var err := _go(w, {"type": "work", "process": "milk_goat"})
	if err != "":
		return err
	_run(w, 25 * 60)
	var milk := _count(wren.inventory, "milk")
	if milk < 2 or milk > 4 or wren.action != null:
		return "two goats at skill 0 give 2 to 4 milk in one round, got %d" % milk
	if int(a.ai.get("yielded_day", -1)) != Clock.day(w.time) or int(b.ai.get("yielded_day", -1)) != Clock.day(w.time):
		return "both goats should be marked as milked today"
	if _made(w, "milk_goat", wren.id).size() != 1 or int(_made(w, "milk_goat")[0].data.made.milk) != milk:
		return "the milking is what was made: %s" % [_made(w, "milk_goat")]
	if float(wren.skills.get("animal_handling", 0.0)) <= 0.0:
		return "milking teaches animal handling"
	var why := _go(w, {"type": "work", "process": "milk_goat"})
	if why != "The goats have given today's milk already.":
		return "milking twice: '%s'" % why
	_run(w, 24 * Clock.HOUR)
	wren.pos = BY_PEN
	if _go(w, {"type": "work", "process": "milk_goat"}) != "":
		return "the next day they give again"
	_run(w, 25 * 60)
	if _count(wren.inventory, "milk") < milk + 2:
		return "the second day's milk should be in the pack"
	return _problems(w)


func hungry_in_winter_without_hay() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var pen := _pen(w)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	_season(w, 3)
	wren.pos = BY_PEN
	if Livestock.hungry(goat):
		return "it starts winter fed"
	_run(w, 30 * Clock.HOUR)
	if not Livestock.hungry(goat) or float(goat.needs.food) > 40.0:
		return "a goat can't graze in winter: hungry after a day and a bit (food %.0f)" % goat.needs.food
	wren.pos = BY_PEN
	var why := _go(w, {"type": "work", "process": "milk_goat"})
	if not why.begins_with("The goats are too hungry to give any milk"):
		return "a hungry goat gives no milk: '%s'" % why
	# 0.79: feeding is no work; the goat eats from the stores at home by itself.
	_give(w, wren, "hay", 1)
	why = _go(w, {"type": "work", "process": "feed_goat", "target": goat.id})
	if why != Livestock.FEEDS_ITSELF:
		return "feeding by hand is no work any more: '%s'" % why
	_run(w, 2 * Clock.HOUR)
	if not Livestock.hungry(goat) or _count(wren.inventory, "hay") != 1:
		return "hay in a pack feeds nothing: it eats from the stores (food %.0f)" % goat.needs.food
	var store = Places.store(w, defs, wren, Places.home_area(w, wren))
	if store == null:
		return "the homestead should have a store"
	w.ledger_change("hay", -Inventory.take(wren.inventory, "hay", 1).qty)
	Inventory.add(store.storage, "hay", 1)
	w.ledger_change("hay", 1)
	_run(w, 61 * 60)
	if _count(store.storage, "hay") != 0 or int(w.ledger.get("hay", 0)) != 0:
		return "the hay in the store should be eaten by the goat itself, within the hour, through the ledger"
	if Livestock.hungry(goat) or float(goat.needs.food) < 95.0 or not _events(w, "fed_animal").is_empty():
		return "a goat that ate is full, and nobody fed it: %.0f" % goat.needs.food
	wren.pos = BY_PEN
	if _go(w, {"type": "work", "process": "milk_goat"}) != "":
		return "a fed goat can be milked in winter"
	_run(w, 25 * 60)
	if _count(wren.inventory, "milk") < 1:
		return "winter milk"
	if Livestock.state_words(w, defs, goat).find("Today's milk is taken") < 0:
		return "the sheet's words after milking: '%s'" % Livestock.state_words(w, defs, goat)
	# Then no more hay: starving after two days, dead four days after that, gone a day later.
	_run(w, 2 * Clock.DAY + Clock.HOUR)
	if float(goat.needs.food) > 0.0 or not goat.ai.has("starving_since"):
		return "two winter days unfed should empty it (food %.0f)" % goat.needs.food
	if Livestock.state_words(w, defs, goat).find("Starving") < 0:
		return "the sheet should say starving: '%s'" % Livestock.state_words(w, defs, goat)
	_run(w, 3 * Clock.DAY)
	if not goat.alive:
		return "it should last four days at nothing"
	_run(w, Clock.DAY + Clock.HOUR)
	if goat.alive or goat.cause != "hunger":
		return "it should have starved by now (food %.0f, since %s)" % [goat.needs.food, goat.ai.get("starving_since")]
	var starved := _events(w, "livestock_starved")
	if starved.size() != 1 or not w.events.any(func(ev): return ev.kind == "livestock_starved"):
		return "a starved animal at home is history: %s" % [starved]
	var p := _problems(w)
	if p != "":
		return p
	_run(w, 25 * Clock.HOUR)
	if w.entities.has(goat.id):
		return "a dead goat should be cleared away within a day"
	return _problems(w)


func cut_hay_in_season() -> String:
	var w := _world()
	var wren := w.pc_entity()
	wren.pos = Vector2i(52, 138)  # beside the meadow south of the homestead
	if not w.map.has_tag(Vector2i(52, 139), "meadow"):
		return "the test's meadow moved"
	var why := _go(w, {"type": "work", "process": "cut_hay"})
	if why != "Only in summer and autumn.":
		return "hay in spring: '%s'" % why
	_season(w, 1)
	var err := _go(w, {"type": "work", "process": "cut_hay"})
	if err != "":
		return err
	_run(w, 65 * 60)
	var hay := _count(wren.inventory, "hay")
	if hay < 4 or hay > 5:
		return "a round at skill 0 cuts 4 or 5 hay, got %d" % hay
	if int(w.ledger.get("hay", 0)) != hay:
		return "hay is in the ledger"
	return _problems(w)


func wolves_take_loose_goats_not_penned_ones() -> String:
	# A goat loose in the woods: a hungry wolf goes for it and takes it.
	var w := _world(9)
	var wren := w.pc_entity()
	var spot := _wild_tile(w, wren.pos)
	var loose := Livestock.keep(w, defs, "goat", "homestead", spot)
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, spot, 6))
	wolf.needs["food"] = 10.0
	for i in 60:
		Sim.run(w, defs, 60)
		if not loose.alive:
			break
	var engaged := _events(w, "engaged").filter(func(ev): return ev.who[0] == wolf.id and int(ev.data.target) == loose.id)
	if engaged.is_empty():
		return "a hungry wolf should go for a loose goat"
	if loose.alive:
		return "a wolf should take a goat in the open within the hour (goat hp %d)" % loose.hp
	var killed := _events(w, "livestock_killed")
	if killed.size() != 1 or killed[0].data.place != "homestead" or not w.events.any(func(ev): return ev.kind == "livestock_killed"):
		return "a kill of the homestead's goat is history: %s" % [killed]
	var p := _problems(w)
	if p != "":
		return p
	# A penned goat at home: the same wolf leaves it alone.
	var x := _world(9)
	var pen := _pen(x)
	var penned := Livestock.keep(x, defs, "goat", "homestead", Livestock.pen_tile(x, defs, pen, BY_PEN))
	x.pc_entity().pos = Vector2i(44, 130)  # out of the way, inside the settlement (safe)
	var hunter = Animals.spawn_at(x, defs, "wolf", _tile_at(x, PEN_AT + Vector2i(3, 3), 4))
	hunter.needs["food"] = 10.0
	Sim.run(x, defs, Clock.HOUR)
	if not penned.alive or not _events(x, "engaged").filter(func(ev): return ev.who[0] == hunter.id).is_empty():
		return "a penned goat shouldn't be hunted"
	# A goat loose in the yard is prey all the same: wolves take livestock.
	var y := _world(9)
	var yard := Livestock.keep(y, defs, "goat", "homestead", Vector2i(55, 131))
	y.pc_entity().pos = Vector2i(44, 130)
	var prowler = Animals.spawn_at(y, defs, "wolf", _tile_at(y, yard.pos, 5))
	prowler.needs["food"] = 10.0
	Sim.run(y, defs, 3 * 60)
	if _events(y, "engaged").filter(func(ev): return ev.who[0] == prowler.id and int(ev.data.target) == yard.id).is_empty():
		return "a goat loose in the yard is fair game"
	return _problems(y)


## 1.5 (born_beside_mother; the designer: "the new lamb magically appeared in the pen before i'd got the sheep
## home"): two ewes on their way home, one led: the lamb is on the ground by its mother and follows whom she follows.
func a_lamb_is_born_beside_its_mother() -> String:
	var w := _world(5)
	var pen := _pen(w)
	var pc = w.pc_entity()
	var out := Vector2i(-1, -1)
	for r in range(12, 40):
		for dx in range(-r, r + 1):
			var p: Vector2i = Vector2i(int(pen.pos[0]), int(pen.pos[1])) + Vector2i(dx, r)
			if out.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and w.map.walkable(p + Vector2i(1, 0)) and w.structure_at(p) == null:
				out = p
	pc.pos = out
	for i in 2:
		var ewe = Livestock.keep(w, defs, "sheep", "homestead", out + Vector2i(i, 0))
		ewe.ai["led_by"] = int(pc.id)
		ewe.ai["led_from"] = -1
	for i in 200:
		w.time = (i % 14 + 1) * Clock.DAY + 6 * Clock.HOUR
		Livestock.day_change(w, defs)
		if not _events(w, "born_animal").is_empty():
			break
	if _events(w, "born_animal").is_empty():
		return "two fed ewes should have a lamb within two hundred spring days"
	var kid = w.entities[_events(w, "born_animal")[0].who[0]]
	if Livestock.pen_at(w, defs, kid.pos) != null or maxi(absi(kid.pos.x - out.x), absi(kid.pos.y - out.y)) > 2:
		return "born beside its mother at %s, not at %s" % [out, kid.pos]
	return "" if int(kid.ai.get("led_by", -1)) == int(pc.id) else "it follows whom she follows: %s" % [kid.ai]


func a_kid_in_spring() -> String:
	var w := _world(5)
	var pen := _pen(w)
	for i in 2:
		Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	var born := -1
	for i in 100:  # spring day changes (the roll is a tenth a day)
		w.time = (i % 14 + 1) * Clock.DAY + 6 * Clock.HOUR
		Livestock.day_change(w, defs)
		if not _events(w, "born_animal").is_empty():
			born = i
			break
	if born < 0:
		return "two fed goats should have a kid within a hundred spring days"
	var kid = w.entities[_events(w, "born_animal")[0].who[0]]
	if kid.animal != "goat" or int(kid.owner) != int(w.place_ids.homestead) or Livestock.pen_at(w, defs, kid.pos) == null:
		return "the kid is the homestead's goat, in the pen: %s at %s" % [kid.name, kid.pos]
	if not w.events.any(func(ev): return ev.kind == "born_animal"):
		return "a birth at home is history"
	w.add_structure(defs, "pen", Vector2i(int(pen.pos[0]) + 3, int(pen.pos[1])))   # (1.5: a pen feeds four goats: two for the whole herd)
	for i in 300:
		w.time = (i % 14 + 1) * Clock.DAY + 6 * Clock.HOUR
		Livestock.day_change(w, defs)
	var herd := _herd(w, "homestead", "goat")
	if herd.size() != int(defs.get_def("animals", "goat").livestock.breeds.max_herd):
		return "the herd should grow to max_herd and stop, is %d" % herd.size()
	var p := _problems(w)
	if p != "":
		return p
	# Not in summer; not when hungry.
	var x := _world(5)
	var xpen := _pen(x)
	for i in 2:
		Livestock.keep(x, defs, "goat", "homestead", Livestock.pen_tile(x, defs, xpen, BY_PEN))
	for i in 100:
		x.time = (15 + i % 14) * Clock.DAY + 6 * Clock.HOUR
		Livestock.day_change(x, defs)
	if not _events(x, "born_animal").is_empty():
		return "no kids in summer"
	for a in _herd(x, "homestead"):
		a.needs["food"] = 10.0
	for i in 100:
		x.time = (i % 14 + 1) * Clock.DAY + 6 * Clock.HOUR
		for a in _herd(x, "homestead"):
			a.needs["food"] = 10.0
		Livestock.day_change(x, defs)
	return "" if _events(x, "born_animal").is_empty() else "hungry goats have no kids"


const HAY_EACH := 24


func the_day_step_tends_the_herd() -> String:
	var w := _world(7, true)
	w.skipping = true
	var village := Places.area(w, "brackenford")
	var ids := [_who(w, "Orrin").id, _who(w, "Bree").id]
	Chronicle.run_days(w, defs, 3)
	var milked := _made(w, "milk_goat").filter(func(ev): return ev.who[0] in ids)
	var eggs := _made(w, "collect_eggs").filter(func(ev): return ev.who[0] in ids)
	if milked.size() != 3 or eggs.size() != 3:
		return "the village should milk and collect every day: %d / %d" % [milked.size(), eggs.size()]
	if int(milked[0].data.made.get("milk", 0)) < 2 or int(eggs[0].data.made.get("egg", 0)) < 4:
		return "two goats give 2+ milk, four hens 4 eggs: %s %s" % [milked[0].data.made, eggs[0].data.made]
	for a in _herd(w, "brackenford"):
		if a.tier != 2 or Livestock.pen_at(w, defs, a.pos) == null or Livestock.hungry(a):
			return "in the day step the herd is penned, fed and in the settlement tier: %s" % a.name
	var p := _problems(w)
	if p != "":
		return p
	# Winter with hay in the store: the goats are fed from it and live.
	_season(w, 3)
	var store = Places.store(w, defs, _who(w, "Orrin"), village)
	_give(w, _who(w, "Orrin"), "hay", 0)
	# Hay for the winter and over (1.6, cull_for_winter: with less, those it won't feed are slaughtered ahead): a kid may have come in the three spring days above (it depends on the dice).
	var goats: int = _herd(w, "brackenford", "goat").size()
	if goats < 2:
		return "the village starts with two goats, has %d" % goats
	w.ledger_change("hay", HAY_EACH * goats - Inventory.take(store.storage, "hay", 999).qty)   # (1.3.2: a market round may have brought some)
	Inventory.add(store.storage, "hay", HAY_EACH * goats)
	Chronicle.run_days(w, defs, 5)
	var hay := _count(store.storage, "hay")
	var eaten := HAY_EACH * goats - hay
	if eaten < 2 * goats or eaten > 5 * goats:
		return "five winter days should eat two to five hay a goat (ate %d, %d goats)" % [eaten, goats]
	if _herd(w, "brackenford", "goat").size() != goats:
		return "fed goats live through the winter days"
	# Then nothing left: the goats are starving in two days or so, and 1.6 (cull_for_winter) they are
	# slaughtered for their meat before they die for nothing, the deaths told and the carcasses cleared away.
	w.ledger_change("hay", -Inventory.take(store.storage, "hay", 99).qty)
	Chronicle.run_days(w, defs, 8)
	if not _herd(w, "brackenford", "goat").is_empty():
		return "unfed goats should be gone within eight winter days"
	var starving := _events(w, "slaughtered").filter(func(ev): return ev.data.animal == "goat" and int(ev.data.get("starving", 0)) == 1)
	if starving.size() < 2 or not _events(w, "livestock_starved").filter(func(ev): return ev.data.animal == "goat").is_empty():
		return "starving, they should be slaughtered, and recorded so: %s" % [starving]
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "animal" and not e.alive and w.time - e.died > Clock.DAY:
			return "a carcass should be cleared the next day in the day step"
	return _problems(w)


func the_tier_change_keeps_the_herd() -> String:
	var w := _world(7, true)
	var wren := w.pc_entity()
	wren.pos = _far(w)
	_run(w, 2 * Clock.HOUR)
	var herd := _herd(w, "brackenford")
	if herd.size() != 6:
		return "the herd should be whole, is %d" % herd.size()
	for a in herd:
		if a.tier < 2 or Livestock.pen_at(w, defs, a.pos) == null or (a.tier == 2 and not a.t2.get("penned", false)):   # (0.49: or tier 3, with its far place)
			return "%s should be away, in its pen (remembered as penned in tier 2)" % a.name
	var p := _problems(w)
	if p != "":
		return p
	_run(w, Clock.DAY)
	if _made(w, "milk_goat").is_empty() or _made(w, "collect_eggs").is_empty():
		return "the settlement tier should milk and collect through the day"
	for a in _herd(w, "brackenford"):
		if Livestock.hungry(a):
			return "the herd grazes in spring away from the player"
	p = _problems(w)
	if p != "":
		return p
	var n := _herd(w, "brackenford").size()  # six, or seven if a spring night brought a kid
	wren.pos = Places.area(w, "brackenford").get_center()
	_run(w, 2 * 60)
	herd = _herd(w, "brackenford")
	if herd.size() != n or n < 6:
		return "the herd should come back whole: %d of %d" % [herd.size(), n]
	for a in herd:
		if a.ai.has("driven"):   # 1.5 (systems/droving.gd): on the way to another village's market
			continue
		if a.tier != 1 or Livestock.pen_at(w, defs, a.pos) == null:
			return "%s should be promoted into the pen (at %s, tier %d)" % [a.name, a.pos, a.tier]
	return _problems(w)


func the_ai_tends_in_the_bubble() -> String:
	var w := _world(7, true)
	var wren := w.pc_entity()
	wren.pos = Places.area(w, "brackenford").get_center()
	_run(w, 12 * Clock.HOUR)
	var ids := [_who(w, "Orrin").id, _who(w, "Bree").id]
	var milked := _made(w, "milk_goat").filter(func(ev): return ev.who[0] in ids)
	var eggs := _made(w, "collect_eggs").filter(func(ev): return ev.who[0] in ids)
	if milked.is_empty() or eggs.is_empty():
		return "the villagers should milk and collect in the bubble: %d / %d" % [milked.size(), eggs.size()]
	var p := _problems(w)
	if p != "":
		return p
	# Winter, hay in the store, hungry goats: they eat it by themselves (0.79), nobody walks it to them.
	var x := _world(7, true)
	x.pc_entity().pos = Places.area(x, "brackenford").get_center()
	_season(x, 3, 1)
	x.time -= 4 * Clock.HOUR  # 08:00
	var store = Places.store(x, defs, _who(x, "Orrin"), Places.area(x, "brackenford"))
	Inventory.add(store.storage, "hay", 10)
	x.ledger_change("hay", 10)
	for a in _herd(x, "brackenford", "goat"):
		a.needs["food"] = 40.0
	var goats := _herd(x, "brackenford", "goat").size()
	_run(x, Clock.HOUR + 60)
	if _herd(x, "brackenford", "goat").any(func(a): return Livestock.hungry(a)):
		return "the hungry goats should eat from the store's hay by themselves within the hour"
	if _count(store.storage, "hay") != 10 - goats:
		return "a hay each, from the store: %d left of 10 for %d goats" % [_count(store.storage, "hay"), goats]
	if not _events(x, "fed_animal").is_empty():
		return "nobody fed them: %s" % [_events(x, "fed_animal")]
	_run(x, 6 * Clock.HOUR)
	if [_who(x, "Orrin"), _who(x, "Bree")].any(func(m): return m.action != null and m.action.type == "work" and Livestock.is_feed(defs.get_def("processes", String(m.action.process)))):
		return "no villager works a feeding"
	return _problems(x)


func the_sheet_and_its_reasons() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var pen := _pen(w)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	Livestock.keep(w, defs, "hen", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	var away := {}
	for o in Work.options(w, defs, wren):
		away[o[0]] = o[1]
	if away.has("milk_goat") or away.has("slaughter_hen"):
		return "away from the animals, their work isn't offered"
	wren.pos = BY_PEN
	var by := {}
	for o in Work.options(w, defs, wren):
		by[o[0]] = o[1]
	for pid in ["milk_goat", "collect_eggs", "slaughter_goat", "slaughter_hen"]:
		if by.get(pid, "x") != "":
			return "%s should be open beside the pen: '%s'" % [pid, by.get(pid, "(missing)")]
	if by.has("feed_goat") or by.has("feed_hen") or by.has("care_goat"):
		return "feeding and care are no rows (0.79): %s" % [by.keys()]
	var milk := Livestock.describe(w, defs, "milk_goat", wren)
	if not milk.begins_with("Takes today's milk from the 1 goat within reach: about 1 milk."):
		return "milking's description: '%s'" % milk
	var kill := Livestock.describe(w, defs, "slaughter_goat", wren)
	if not kill.begins_with("Kills a goat for 3 raw meat and 1 hide."):
		return "slaughter's description: '%s'" % kill
	if Livestock.state_words(w, defs, goat) != "Fed. Its milk is ready.":   # (0.79: no care to speak of)
		return "the goat's words: '%s'" % Livestock.state_words(w, defs, goat)
	var why := _go(w, {"type": "work", "process": "feed_goat", "target": goat.id})
	if why != Livestock.FEEDS_ITSELF:
		return "feeding a goat by hand: '%s'" % why
	goat.needs["food"] = 30.0
	if Livestock.state_words(w, defs, goat) != "Hungry. It eats hay or oats from the stores at home. No milk while it's hungry.":
		return "a hungry goat's words: '%s'" % Livestock.state_words(w, defs, goat)
	why = _go(w, {"type": "work", "process": "milk_goat"})
	if why != "The goats are too hungry to give any milk: they want hay or oats in the stores at home.":
		return "milking a hungry goat: '%s'" % why
	wren.pos = w.map.spawn
	why = _go(w, {"type": "work", "process": "milk_goat"})
	if why != "No goat of yours within reach.":
		return "from across the yard: '%s'" % why
	return ""


func slaughter_for_meat_and_hide() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var pen := _pen(w)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	var other := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	wren.pos = BY_PEN
	var err := _go(w, {"type": "work", "process": "slaughter_goat", "target": goat.id})
	if err != "":
		return err
	_run(w, 65 * 60)
	if goat.alive or goat.cause != "slaughtered" or not w.entities.has(other.id) or not other.alive:
		return "the goat chosen should be dead and the other kept"
	if Livestock.near(w, defs, wren, "goat").size() != 1:
		return "a carcass isn't within reach for work"
	if _count(wren.inventory, "raw_meat") != 3 or _count(wren.inventory, "hide") != 1:
		return "a goat gives 3 raw meat and a hide: %s" % [wren.inventory]
	var ev := _events(w, "slaughtered")
	if ev.size() != 1 or int(ev[0].data.drops.get("hide", 0)) != 1 or not w.events.any(func(x): return x.kind == "slaughtered"):
		return "the slaughter is recorded and history: %s" % [ev]
	if _made(w, "slaughter_goat").size() != 1 or not _events(w, "hunted").is_empty():
		return "it's made, not hunted"
	var p := _problems(w)
	if p != "":
		return p
	_run(w, 25 * Clock.HOUR)
	if w.entities.has(goat.id):
		return "the carcass should be cleared away within a day"
	return _problems(w)


func a_loose_goat_away_from_home_may_stray() -> String:
	var w := _world(3)
	var pen := _pen(w)
	var penned := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	var yard := Livestock.keep(w, defs, "goat", "homestead", Vector2i(45, 133))
	var far := Livestock.keep(w, defs, "goat", "homestead", _wild_tile(w, w.map.spawn, 10))
	var lost := -1
	for i in 60:
		w.time += Clock.DAY
		Livestock.day_change(w, defs)
		if far.owner < 0:   # (1.6: nobody's, and gone wild; it was gone from the world)
			lost = i
			break
	if lost < 0:
		return "a goat left out in the wild should stray within sixty nights (a quarter a night)"
	var strayed := _events(w, "strayed")
	if strayed.size() != 1 or strayed[0].data.animal != "goat" or not w.events.any(func(ev): return ev.kind == "strayed"):
		return "a stray is recorded and history: %s" % [strayed]
	if not w.entities.has(far.id) or not far.alive:
		return "it is still in the world"
	for i in 60:
		w.time += Clock.DAY
		Livestock.day_change(w, defs)
	if not w.entities.has(penned.id) or not w.entities.has(yard.id) or penned.owner < 0 or yard.owner < 0:
		return "a penned goat and one in the home area never stray"
	return _problems(w)


func a_herd_survives_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_livestock_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(17, true)
	var wren := w.pc_entity()
	var pen := _pen(w)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	Livestock.keep(w, defs, "hen", "homestead", Vector2i(45, 133))
	wren.pos = BY_PEN
	_run(w, 3 * Clock.HOUR)
	goat.ai["yielded_day"] = Clock.day(w.time)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	if w2 == null:
		return "the save didn't load"
	w2.checks = true
	var g2 = w2.entities.get(goat.id)
	if g2 == null or int(g2.owner) != int(goat.owner) or not g2.persistent or int(g2.ai.get("yielded_day", -1)) != Clock.day(w.time) or not g2.ai.yielded_day is int:
		return "the goat should come back as saved: %s" % [g2.to_dict() if g2 != null else null]
	if _herd(w2, "brackenford").size() != 6 or _herd(w2, "homestead").size() != 2:
		return "loading shouldn't add animals to a world that has them (%d / %d)" % [_herd(w2, "brackenford").size(), _herd(w2, "homestead").size()]
	if _form(w) != _form(w2):
		return "the save form should round-trip"
	for x in [w, w2]:
		_run(x, 3 * Clock.DAY)
	s.wipe()
	if _form(w) != _form(w2):
		return "three days went differently after a reload"
	return _problems(w2)


func an_old_world_gains_the_pen_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	for name in ["v10_magic.json", "v11_conditions_owner.json"]:
		var r := Store.read_world_file(fixtures.path_join(name), defs)
		if r.world == null:
			return "%s: %s" % [name, r.error]
		var w: World = r.world
		var pen = Livestock.pen_at(w, defs, Vector2i(201, 115))
		if pen == null:
			return "%s: Brackenford should gain its pen on load" % name
		if _herd(w, "brackenford", "goat").size() != 2 or _herd(w, "brackenford", "hen").size() != 4:
			return "%s: and its goats and hens with it (%d / %d)" % [name, _herd(w, "brackenford", "goat").size(), _herd(w, "brackenford", "hen").size()]
		for a in _herd(w, "brackenford"):
			if Livestock.pen_at(w, defs, a.pos) == null:
				return "%s: the animals should be in the pen" % name
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "animal" and int(e.owner) < 0 and e.animal in ["goat", "hen"] and not Feral.is_feral(e):   # (0.48: but the feral herds come)
				return "%s: no animal from the save should become wild livestock" % name
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "%s: %s" % [name, p]
		var again: World = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs).world
		if again == null or _herd(again, "brackenford").size() != _herd(w, "brackenford").size() or again.structures.size() != w.structures.size():   # (0.70: and its cows, on the grown map)
			return "%s: a second load must not add a second pen or herd" % name
		w.checks = true
		Sim.run(w, defs, Clock.HOUR)
		var q := _problems(w)
		if q != "":
			return "%s: %s" % [name, q]
	return ""


# --- 0.79: no care, no feeding by hand -------------------------------------------------------

## 0.79 (the designer: "Remove 'Caring for' animals"): a goat gives its milk at PLAIN_YIELD x the
## data's, and a herd has young at PLAIN_BIRTH x the data's chance: what care used to give a
## herd about half cared for.
func products_and_young_at_the_plain_rate() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var pen := _pen(w)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	wren.skills["animal_handling"] = 10.0  # yield x 1.0: the data's 2 milk x PLAIN_YIELD
	var total := 0
	for i in 200:
		goat.ai.erase("yielded_day")
		var made := Livestock._yield_into(w, defs, wren, "milk_goat", [goat], null)
		total += int(made.get("milk", 0))
		_go(w, {"type": "drop", "item": "milk", "qty": 99})
	var want := 400.0 * Livestock.PLAIN_YIELD
	if absf(total - want) > 30.0:
		return "200 milkings at skill 10 should be about %d (x%s), got %d" % [roundi(want), Livestock.PLAIN_YIELD, total]
	if defs.has("processes", "care_goat") or "nurture" in Vocab.ANIMAL_WORK:
		return "care is gone from the data"
	var x := _world(5)
	var pen2 := _pen(x)
	var herd := []
	for i in 2:
		herd.append(Livestock.keep(x, defs, "goat", "homestead", Livestock.pen_tile(x, defs, pen2, BY_PEN)))
	var born := 0
	for i in 2000:  # spring day changes
		x.time = (i % 14 + 1) * Clock.DAY + 6 * Clock.HOUR
		Livestock.day_change(x, defs)
		for ev in _events(x, "born_animal"):
			born += 1
			Animals.remove(x, x.entities[ev.who[0]])
		x.events.clear()
	# The data's chance is 0.1 a day: x1.35, about 270 kids in 2000 days.
	var expect := 2000.0 * float(defs.get_def("animals", "goat").livestock.breeds.chance_per_day) * Livestock.PLAIN_BIRTH
	if absf(born - expect) > 60.0:
		return "kids in 2000 spring days should be about %d, got %d" % [roundi(expect), born]
	var p := _problems(x)
	return p if p != "" else _problems(w)


## 0.79 (the designer: "Animals get fed, they graze"): a hungry kept animal eats from its
## household's stores by itself, in every tier, the staple first, through the ledger; no job,
## no claim, no event. In the bubble, an hour away and the day step alike.
func animals_feed_themselves_in_every_tier() -> String:
	for tier in [1, 2, 0]:   # 0: the day step
		var w := _world(7, true)
		if tier == 1:
			w.pc_entity().pos = Places.area(w, "brackenford").get_center()
		var home := Places.area(w, "brackenford")
		var orrin = _who(w, "Orrin")
		_season(w, 3, 1)
		var store = Places.store(w, defs, orrin, home)
		for item in ["hay", "oats"]:
			for st in Places.stores(w, defs, home):
				w.ledger_change(item, -Inventory.take(st.storage, item, 999).qty)
		Inventory.add(store.storage, "hay", 20)
		w.ledger_change("hay", 20)
		var goats := _herd(w, "brackenford", "goat")
		for a in goats:
			a.needs["food"] = 30.0
		if tier == 0:
			w.skipping = true
			Chronicle.run_days(w, defs, 1)
		else:
			_run(w, Clock.HOUR + 60)
		var want_tier: int = 1 if tier == 1 else 2
		if tier != 0 and goats.any(func(a): return a.tier < want_tier):
			return "tier %d: the goats should be in that tier: %s" % [tier, goats.map(func(a): return a.tier)]
		if goats.any(func(a): return Livestock.hungry(a)):
			return "tier %d: every goat should have eaten from the store by itself: %s" % [tier, goats.map(func(a): return a.needs.food)]
		if _count(store.storage, "hay") >= 20 or not _events(w, "fed_animal").is_empty():
			return "tier %d: the hay from the store, by nobody's hand: %d left, %d fed" % [tier, _count(store.storage, "hay"), _events(w, "fed_animal").size()]
		for m in Places.members(w, "brackenford"):
			var job: Dictionary = Livestock.next_job(w, defs, m, home, store)
			if String(job.get("kind", "")) in ["feed", "nurture", "muck"]:
				return "tier %d: no feeding, care or mucking job: %s" % [tier, job]
		var p := _problems(w)
		if p != "":
			return "tier %d: %s" % [tier, p]
	return ""


## 0.79, one world per phone: an older world's manure (stores and packs) leaves the ledger as
## discarded, a pen's heap and an animal's care are forgotten, and claims on feeding, care and
## mucking out go. The world loads clean and its invariants hold.
func an_old_world_loses_care_manure_and_mucking() -> String:
	var w := _world(7, true)
	var dir := ProjectSettings.globalize_path("user://check_livestock_old079_tmp")
	var s := Store.new(dir)
	s.wipe()
	s.save(w, defs, "t")
	var path := dir.path_join("world.json")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "no world file at %s" % path
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var stored := 0
	for st in d.structures:
		if st.type == "pen":
			st["muck"] = 1250
		elif st.get("storage") is Array and stored == 0 and defs.get_def("structures", String(st.type)).has("storage") and not defs.get_def("structures", String(st.type)).get("nest", false):
			st.storage.append({"item": "manure", "qty": 30, "spoil": 0.0})
			stored = 30
	for e in d.entities:
		if e.kind == "person" and String(e.name) == "Orrin":
			e.inventory.append({"item": "manure", "qty": 5, "spoil": 0.0})
			e.ai["claim"] = {"k": "nurture:brackenford:goat", "until": int(d.clock.game_seconds) + 3600, "a": 1}
		if e.kind == "animal" and int(e.get("owner", -1)) >= 0:
			e.ai["cared"] = int(d.clock.game_seconds)
		if int(e.id) == int(d.homestead):
			e.ai["almanac"] = e.ai.get("almanac", {})
			e.ai.almanac["item:manure"] = 3
	d.ledger["manure"] = 35
	var r: Dictionary = Codec.from_dict(d, defs)
	if r.world == null:
		return "the older world should load: %s" % r.error
	var x: World = r.world
	if not r.problems.is_empty():
		return "nothing to report as a problem: %s" % [r.problems]
	if x.ledger.has("manure") or Invariants.count_items(x).has("manure"):
		return "manure gone, from the ledger too: %s" % x.ledger.get("manure")
	for st in x.structures:
		if st.has("muck"):
			return "a pen's heap is forgotten"
	for id in x.entity_ids():
		var e = x.entities[id]
		if e.ai.has("cared") or (e.ai.get("claim") is Dictionary and String(e.ai.claim.k).begins_with("nurture:")):
			return "%s keeps care or a care claim: %s" % [e.name, e.ai]
	if x.entities[x.homestead].ai.get("almanac", {}).has("item:manure"):
		return "the almanac's manure page goes"
	s.wipe()
	if stored != 30:
		return "the scene wants a store to put manure in"
	return _problems(x)


## 0.79: the designer's own world (--playtest; skipped without it) loads with its manure gone
## through the ledger, no heap, care or claim on the retired jobs left, the invariants clean, and
## two hours on its animals still eat and nothing goes wrong.
func the_playtest_world_loads_clean() -> String:
	if playtest == "":
		print("  (no --playtest world: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var raw: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var had := 0
	for st in raw.get("structures", []):
		for stack in st.get("storage", []) if st.get("storage") is Array else []:
			if String(stack.get("item", "")) == "manure":
				had += int(stack.qty)
	var t0 := Time.get_ticks_msec()
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "the world should load: %s" % r.get("error", "")
	var w: World = r.world
	print("  loaded in %.1f s: %d manure in stores before, ledger now %d; problems %s" % [(Time.get_ticks_msec() - t0) / 1000.0, had, int(w.ledger.get("manure", 0)), r.get("problems", [])])
	if not (r.get("problems", []) as Array).filter(func(p): return String(p).contains("manure") or String(p).contains("muck") or String(p).contains("care")).is_empty():
		return "nothing retired should come up as a problem: %s" % [r.problems]
	if w.ledger.has("manure") or Invariants.count_items(w).has("manure"):
		return "no manure anywhere, and none in the ledger"
	for st in w.structures:
		if st.has("muck"):
			return "a pen's heap is forgotten"
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.ai.has("cared") or (e.ai.get("claim") is Dictionary and Livestock.RETIRED_CLAIMS.any(func(k): return String(e.ai.claim.k).begins_with(k))):
			return "%s keeps care or a retired claim" % e.name
		if e.action != null and e.action.get("type", "") == "work" and Livestock.is_feed(defs.get_def("processes", String(e.action.get("process", "")))):
			return "%s is at a feeding" % e.name
	w.checks = true
	var n0 := w.events.size()
	var p := _own_problems(w, n0)
	if p != "":
		return "as loaded: %s" % p
	_run(w, 2 * Clock.HOUR)
	return _own_problems(w, n0)


## The designer's world comes with complaints of its own about stores holding clothes their
## kind doesn't take (there before 0.79, as 0.50 found of world15): discounted here.
func _own_problems(w: World, since: int) -> String:
	var p := Array(Invariants.check(w, defs)).filter(func(x): return not String(x).ends_with("which it doesn't take"))
	for ev in w.events.slice(since):
		if ev.kind == "invariant_failed":
			p.append_array(Array(ev.data.problems).filter(func(x): return not String(x).ends_with("which it doesn't take")))
	return "" if p.is_empty() else "invariants: %s" % [p]


## 0.35 (the player's hens starved in winter beside 22 barley seed): a hen eats seed corn when
## there's no barley; SEED_RESERVE is kept back for sowing (0.79: the hens keep it themselves).
func hens_eat_seed_corn_but_the_village_keeps_its_seed() -> String:
	var w := _world(7, true)
	w.skipping = true
	var village := Places.area(w, "brackenford")
	var store = Places.store(w, defs, _who(w, "Orrin"), village)
	_season(w, 3)
	for item in ["barley", "barley_seed"]:
		var got: int = Inventory.take(store.storage, item, 999).qty
		w.ledger_change(item, -got)
	for e in [_who(w, "Orrin"), _who(w, "Bree")]:
		for item in ["barley", "barley_seed"]:
			var got: int = Inventory.take(e.inventory, item, 999).qty
			w.ledger_change(item, -got)
	Inventory.add(store.storage, "barley_seed", Livestock.SEED_RESERVE + 6)
	w.ledger_change("barley_seed", Livestock.SEED_RESERVE + 6)
	var hens := _herd(w, "brackenford", "hen")
	if hens.is_empty():
		return "the village keeps hens"
	if not "feed_hen_seed" in Livestock.feed_processes(defs, "hen"):
		return "a hen should have a seed feed: %s" % [Livestock.feed_processes(defs, "hen")]
	hens[0].needs["food"] = 10.0
	if not Livestock.state_words(w, defs, hens[0]).contains("barley, barley seed, or oats"):
		return "a hungry hen wants barley or seed: %s" % Livestock.state_words(w, defs, hens[0])
	Chronicle.run_days(w, defs, 6)
	if _count(store.storage, "barley_seed") >= Livestock.SEED_RESERVE + 6:
		return "with no barley, the hens should eat seed corn"
	if _count(store.storage, "barley_seed") != Livestock.SEED_RESERVE:
		return "the village feeds seed down to its reserve and no further (left %d)" % _count(store.storage, "barley_seed")
	return _problems(w)


## 0.54.2 (a village keeps its last breeding pair: Livestock.MIN_KEPT 2): Brackenford's two goats
## are kept back, so one more is added where a check wants one for sale.
func _third_goat(w: World) -> void:
	var goats: Array = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat" and a.alive)
	if goats.is_empty():
		return
	var at: Vector2i = goats[0].pos
	Livestock.keep(w, defs, "goat", "brackenford", at, int(goats[0].tier))
