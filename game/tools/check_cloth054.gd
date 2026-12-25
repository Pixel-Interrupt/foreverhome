extends SceneTree
## 0.54: textiles (CLAUDE.md "0.54: textiles"; systems/textiles.gd). Sheep kept like goats and
## shorn once a year in summer; flax sown and pulled; a drop spindle whittled from a pole and
## needed to spin; a plan-gated loom Eastmere knows and has standing; the whole chain to peasant
## clothes and a wool cloak; villagers short of clothes spin, weave and sew, in the bubble, the
## hourly tier and the day step; saves; older worlds gain Eastmere's flock, its loom and the feral
## sheep once.
## tests/test_cloth054.py runs it (with --fixtures). Prints PASS/FAIL per scenario, then
## "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_cloth054.gd -- --fixtures /abs/fixtures/saves [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Textiles := preload("res://sim/systems/textiles.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-22T00:00:00Z"

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_data_and_the_map", "sheep_are_kept_like_goats", "sheep_are_bartered_for", "shearing_in_season_once_a_year",
			"the_day_step_shears_in_summer", "flax_is_sown_and_pulled", "flax_is_kept_to_a_field_while_short",
			"a_spindle_is_whittled_and_needed_to_spin", "the_loom_is_plan_gated_and_studied_at_eastmere",
			"the_whole_chain_to_clothes_and_a_cloak", "villagers_short_of_a_cloak_make_one_in_the_bubble",
			"the_hourly_tier_keeps_up", "the_day_step_keeps_up", "a_household_raises_a_loom_when_it_needs_one",
			"trade_worths_and_traders", "a_textile_world_round_trips_a_save", "old_saves_gain_the_flock_once"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)   # 0.68 (systems/knowledge.gd): spinning, weaving and sewing are learned now; this checks the work
	return w


## To `day` of the year (0 = the first of spring), at `hour`, in the world's current year.
func _to_day(w: World, day: int, hour := 10) -> void:
	var yd := Clock.year_days(defs.config.calendar)
	var target: int = (Clock.day(w.time) / yd) * yd + day
	if target * Clock.DAY + hour * Clock.HOUR < w.time:
		target += yd
	w.time = target * Clock.DAY + hour * Clock.HOUR


func _season_day(season: String) -> int:
	return int(defs.config.calendar.seasons.find(season)) * int(defs.config.calendar.season_days)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _stock(w: World, s, item: String, n: int) -> void:
	Inventory.add(s.storage, item, n)
	w.ledger_change(item, n)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _sheep(w: World, place: String) -> Array:
	return Livestock.owned(w, place).filter(func(a): return a.alive and a.animal == "sheep")


func _structure(w: World, type: String, at: Vector2i):
	for s in w.structures:
		if String(s.type) == type and Vector2i(s.pos[0], s.pos[1]) == at:
			return s
	return null


## A round of `pid` by `e` where they stand, as the work command completes one ("" or why not).
func _work(w: World, e, pid: String) -> String:
	var c: Dictionary = Work.check(w, defs, e, pid)
	if c.why != "":
		return c.why
	Work._complete(w, defs, e, pid, c.source)
	return ""


## The player at home with `n` sheep of the homestead's beside them, all grown.
func _flock_at_home(w: World, n: int) -> Array:
	var pc = w.pc_entity()
	var out := []
	for i in n:
		var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		var a = Livestock.keep(w, defs, "sheep", "homestead", spot, 1)
		out.append(a)
	return out


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


# --- the scenarios ------------------------------------------------------------------------------

func the_data_and_the_map() -> String:
	var w := _world()
	var flock := _sheep(w, "eastmere")
	if flock.size() != 3:
		return "Eastmere should keep 3 sheep at founding, has %d" % flock.size()
	var pen = _structure(w, "pen", Vector2i(326, 128))
	if pen == null or flock.any(func(a): return Livestock.pen_at(w, defs, a.pos) == null):
		return "Eastmere's sheep should stand in its pen"
	if _structure(w, "loom", Vector2i(314, 122)) == null:
		return "Eastmere should have a loom standing"
	for nm in ["Wynn", "Aldith"]:
		if not Plans.knows(_who(w, nm), "loom"):
			return "%s should know the loom's plan" % nm
	if Plans.knows(w.pc_entity(), "loom") or Plans.place_refusal(defs, w.pc_entity(), "loom") == "":
		return "the player shouldn't know the loom's plan at the start"
	var herds: Dictionary = Feral.herds(w).get("sheep", {})
	if herds.size() != 2:
		return "two feral flocks of sheep at founding, %d" % herds.size()
	for h in herds.values():
		if Feral.near_a_place(w, Feral.centre(h[0]), Feral.FAR_FROM_PLACES):
			return "a feral flock too near a village"
	if Livestock.plural(defs, "sheep") != "sheep" or Livestock.plural(defs, "goat") != "goats":
		return "plurals: %s, %s" % [Livestock.plural(defs, "sheep"), Livestock.plural(defs, "goat")]
	var gs: Array = Textiles.garments(defs).map(func(g): return g[0])
	if gs != ["wool_cloak", "peasant_clothes"]:
		return "the chain's garments should be the wool cloak and peasant clothes (warmest first), not hide or reeds: %s" % [gs]
	if Textiles.maker(defs, "yarn") != "spin_wool" or Textiles.maker(defs, "linen") != "weave_linen" or Textiles.maker(defs, "drop_spindle") != "make_spindle":
		return "makers"
	# not circular: the spindle and the loom want nothing the chain makes
	for inp in defs.get_def("processes", "make_spindle").inputs:
		if Textiles.is_textile(defs, String(inp.item)) or Textiles.maker(defs, String(inp.item)) != "":
			return "the spindle should be made of what the land gives (%s)" % inp.item
	for inp in defs.get_def("structures", "loom").build.inputs:
		if Textiles.is_textile(defs, String(inp.item)):
			return "the loom should be built of what isn't the chain's (%s)" % inp.item
	# the warmth order of the clothes (0.62, tools/check_balance062.gd: woven wool warmer than a
	# hide cloak, which keeps its armour; it had been as warm)
	var wv := func(i): return Needs._warmth(defs, i)
	if not (wv.call("reed_cape") < wv.call("hide_cloak") and wv.call("hide_cloak") < wv.call("wool_cloak") and wv.call("peasant_clothes") == 6.0):
		return "clothes' warmth order changed"
	return _problems(w)


func sheep_are_kept_like_goats() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, _season_day("winter") + 2)
	var flock := _flock_at_home(w, 2)
	var a = flock[0]
	a.needs["food"] = 30.0
	if not Livestock.hungry(a):
		return "a sheep at 30 food should be hungry"
	var why := _work(w, pc, "feed_sheep")
	if why != Livestock.FEEDS_ITSELF:
		return "feeding by hand is no work (0.79): %s" % why
	var home := Places.area(w, "homestead")
	var store = Places.stores(w, defs, home)[0]
	for st in Places.stores(w, defs, home):
		for item in ["hay", "oats"]:
			w.ledger_change(item, -Inventory.take(st.storage, item, 999).qty)
	Inventory.add(store.storage, "hay", 2)
	w.ledger_change("hay", 2)
	Livestock.hour(w, defs, a)
	if Livestock.hungry(a) or Inventory.count(store.storage, "hay") != 1:
		return "the hungry sheep eats a hay from the store by itself"
	# lambs in spring, from two fed grown ewes, young a while, and nothing to shear while young
	_to_day(w, 3)
	var ld: Dictionary = defs.get_def("animals", "sheep").livestock
	var keep: float = float(ld.breeds.chance_per_day)
	ld.breeds.chance_per_day = 1.0
	Livestock._births(w, defs, _place(w, "homestead"), Livestock.owned(w, "homestead"))
	ld.breeds.chance_per_day = keep
	var lambs := _sheep(w, "homestead").filter(func(x): return Livestock.young(w, x))
	if lambs.size() != 1:
		return "a spring day at full chance should bring one lamb: %d" % lambs.size()
	if not Livestock.name_of(w, defs, lambs[0]).to_lower().contains("lamb"):
		return "a young sheep is a lamb: %s" % Livestock.name_of(w, defs, lambs[0])
	_to_day(w, _season_day("summer") + 1)
	if Livestock.yield_ready(w, defs, lambs[0]) or not Livestock.yield_ready(w, defs, flock[1]):
		return "a lamb has no fleece to shear yet; a grown sheep has in summer"
	# slaughtered for meat and a hide
	var got: Dictionary = Livestock.slaughter(w, defs, pc, flock[1])
	if int(got.get("raw_meat", 0)) < 3 or int(got.get("hide", 0)) < 1:
		return "a slaughtered sheep gives meat and a hide: %s" % [got]
	return _problems(w)


func sheep_are_bartered_for() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var wynn = _who(w, "Wynn")
	pc.pos = Places.free_beside(w, Rect2i(wynn.pos, Vector2i.ONE), wynn.pos)
	Tiers.update(w, defs)
	Sim.run(w, defs, 60)
	wynn.action = null
	var sale: Array = Livestock.for_sale(w, defs, wynn)
	if not "sheep" in sale:
		return "Eastmere should have sheep to spare: %s" % [sale]
	var worth: float = Trade.value(w, defs, wynn, "animal:sheep")
	if worth <= 0.0:
		return "a sheep should be worth something to Wynn"
	var coin := int(ceil(worth / float(defs.config.trade.coin_value))) + 2
	_give(w, pc, "coin", coin)
	var err := Commands.apply(w, defs, {"type": "trade", "of": wynn.id, "give": {"coin": coin}, "take": {"animal:sheep": 1}, "who": pc.id})
	if err != "" or w.events[-1].kind != "reply" or String(w.events[-1].data.kind) != "agreed":
		return "Wynn should sell a sheep for %d coin: %s %s" % [coin, err, w.events[-1]]
	if _sheep(w, "homestead").size() != 1 or _sheep(w, "eastmere").size() != 2:
		return "the sheep should be the homestead's now"
	return _problems(w)


func shearing_in_season_once_a_year() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, 4)
	var flock := _flock_at_home(w, 3)
	var why := _work(w, pc, "shear_sheep")
	if not why.contains("summer"):
		return "spring is too early to shear: '%s'" % why
	if not Livestock.state_words(w, defs, flock[0]).contains("growing"):
		return "out of season its fleece is growing: %s" % Livestock.state_words(w, defs, flock[0])
	_to_day(w, _season_day("summer") + 2)
	if not Livestock.state_words(w, defs, flock[0]).contains("shear"):
		return "in summer it's ready to shear: %s" % Livestock.state_words(w, defs, flock[0])
	var before := Inventory.count(pc.inventory, "wool")
	why = _work(w, pc, "shear_sheep")
	var got := Inventory.count(pc.inventory, "wool") - before
	if why != "" or got < 6:
		return "shearing three sheep should give about 9 wool: %d (%s)" % [got, why]
	why = _work(w, pc, "shear_sheep")
	if not why.contains("shorn this year"):
		return "they're shorn this year: '%s'" % why
	_to_day(w, _season_day("summer") + 9)
	if Livestock.yield_ready(w, defs, flock[0]):
		return "the fleece doesn't grow back within the summer"
	_to_day(w, _season_day("autumn") + 3)
	if not _work(w, pc, "shear_sheep").contains("summer"):
		return "autumn: not the season"
	var at: int = Livestock.next_yield_at(w, defs, "sheep")
	if Clock.season(at, defs.config.calendar) != "summer" or at <= w.time or at - w.time > Clock.year_seconds(defs.config.calendar):
		return "the next shearing is next summer (day %d, now %d)" % [Clock.day(at), Clock.day(w.time)]
	# grown back by next summer
	_to_day(w, _season_day("summer") + 1)
	if not Livestock.yield_ready(w, defs, flock[0]):
		return "the fleece should have grown back by next summer"
	if _work(w, pc, "shear_sheep") != "":
		return "next summer they can be shorn again"
	return _problems(w)


func the_day_step_shears_in_summer() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 1, 1)
	w.skipping = true
	var place := _place(w, "eastmere")
	var members := Places.members(w, "eastmere")
	var store = Places.store(w, defs, members[0], place.area)
	var before := Inventory.count(Places.stock(w, defs, place.area), "wool")
	for m in members:
		before += Inventory.count(m.inventory, "wool")
	Livestock.day(w, defs, place, members, store)
	var after := Inventory.count(Places.stock(w, defs, place.area), "wool")
	for m in members:
		after += Inventory.count(m.inventory, "wool")
	if after - before < 6:
		return "Eastmere's day in summer should shear its three sheep: +%d wool" % (after - before)
	Livestock.day(w, defs, place, members, store)
	var again := Inventory.count(Places.stock(w, defs, place.area), "wool")
	for m in members:
		again += Inventory.count(m.inventory, "wool")
	if again != after:
		return "only once a year: +%d the next day" % (again - after)
	return _problems(w)


func flax_is_sown_and_pulled() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, 2)
	var field = w.add_structure(defs, "field", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos) + Vector2i(1, 0))
	pc.pos = Places.beside(w, defs, field, pc.pos)
	_give(w, pc, "flax_seed", 4)
	var why := _work(w, pc, "sow_flax")
	if why != "" or String(Farming.crop_of(field).get("id", "")) != "flax":
		return "flax should be sown in spring: %s" % why
	pc.skills["farming"] = 4.0
	for d in int(defs.get_def("crops", "flax").grow_days) + 2:
		w.time += Clock.DAY
		Farming.day(w, defs)
		if Farming.tending_due(w, defs, Farming.crop_of(field)):
			_work(w, pc, "tend_field")
		if String(Farming.crop_of(field).get("failed", "")) != "":
			return "the flax failed: %s (day %d)" % [Farming.crop_of(field).failed, Clock.day(w.time)]
		if Farming.is_ripe(defs, Farming.crop_of(field)):
			break
	if not Farming.is_ripe(defs, Farming.crop_of(field)):
		return "the flax should be ripe in %s days" % defs.get_def("crops", "flax").grow_days
	why = _work(w, pc, "harvest")
	if why != "" or Inventory.count(pc.inventory, "flax") < 18 or Inventory.count(pc.inventory, "flax_seed") < 4:
		return "a harvest gives flax and seed: %d flax, %d seed (%s)" % [Inventory.count(pc.inventory, "flax"), Inventory.count(pc.inventory, "flax_seed"), why]
	return _problems(w)


func flax_is_kept_to_a_field_while_short() -> String:
	var w := _world()
	var wynn = _who(w, "Wynn")       # the flax seed is in the store by Wynn's bed...
	var aldith = _who(w, "Aldith")   # ...the barley seed by Aldith's
	_to_day(w, 2)
	var home: Rect2i = Places.area(w, "eastmere")
	var fields: Array = Farming.fields_in(w, defs, home)
	if fields.size() < 2:
		return "Eastmere has two fields"
	# food first: a food crop while there's seed for one at home, even for one standing by the flax
	# seed. 0.70: which food is the rotation's choice (oats, which the household has none of, over
	# barley: Soil.pick's variety), so the point held is food before flax.
	var j := Farming._unclaimed_job(w, defs, aldith, fields[0], Places.store(w, defs, aldith, home))
	var crop := String(defs.get_def("processes", String(j.get("pid", "sow_flax"))).get("plants", ""))
	var main := String(defs.get_def("crops", crop).yields[0].item) if crop != "" else ""
	if main == "" or float(defs.get_def("items", main).get("properties", {}).get("nutrition", 0.0)) <= 0.0:
		return "with food seed in spring, a food crop comes first: %s" % [j]
	# a larder short for the season: food first, while a food crop could be sown from the household's seed
	var food := {}
	for s in Places.stores(w, defs, home):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				var got := Inventory.take(s.storage, st.item, int(st.qty))
				food[st.item] = int(food.get(st.item, 0)) + int(got.qty)
				w.ledger_change(st.item, -int(got.qty))
	w.time += Clock.HOUR   # (Priorities is worked out an hour at a time)
	if not Priorities.of(w, defs, wynn).has("food"):
		return "with the stores emptied of food, Eastmere wants food"
	if Textiles.sow_ok(w, defs, wynn, "flax"):
		return "no flax while the larder is short and a food crop could be sown from the household's seed"
	var jw := Farming._unclaimed_job(w, defs, wynn, fields[0], Places.store(w, defs, wynn, home))
	if String(jw.get("pid", "")) == "sow_flax":
		return "Wynn, by the flax seed and not the barley, leaves the field for barley: %s" % [jw]
	var store = Places.store(w, defs, wynn, home)
	_stock(w, store, "dried_berries", 300)
	w.time += Clock.HOUR
	if Priorities.of(w, defs, wynn).has("food") or not Textiles.sow_ok(w, defs, wynn, "flax"):
		return "fed for the season, with two fields, one may go to flax though there's barley seed"
	_stock(w, store, "flax", 30)
	if Textiles.sow_ok(w, defs, wynn, "flax"):
		return "with a harvest's flax in store, no more is sown"
	Inventory.take(store.storage, "flax", 30)
	w.ledger_change("flax", -30)
	var sow := Farming._unclaimed_job(w, defs, wynn, fields[1], store)
	if String(sow.get("pid", "")) != "sow_flax":
		return "short of flax, with its seed and a bare field: sow it (%s)" % [sow]
	Farming._sow(w, wynn, fields[0], "flax")
	if Textiles.sow_ok(w, defs, wynn, "flax"):
		return "one field of flax at a time"
	return _problems(w)

func a_spindle_is_whittled_and_needed_to_spin() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "wool", 2)
	var why := _work(w, pc, "spin_wool")
	if not why.contains("drop spindle"):
		return "spinning without a spindle: '%s'" % why
	pc.skills["crafting"] = 0.0
	_give(w, pc, "poles", 1)
	if not _work(w, pc, "make_spindle").contains("crafting 1"):
		return "a spindle wants crafting 1"
	pc.skills["crafting"] = 1.0
	why = _work(w, pc, "make_spindle")
	if why != "" or Inventory.count(pc.inventory, "drop_spindle") != 1 or Inventory.count(pc.inventory, "poles") != 0:
		return "a pole whittled into a spindle: %s" % why
	why = _work(w, pc, "spin_wool")
	if why != "" or Inventory.count(pc.inventory, "yarn") < 1 or Inventory.count(pc.inventory, "drop_spindle") != 1:
		return "spinning with a spindle (kept): %s" % why
	return _problems(w)


func the_loom_is_plan_gated_and_studied_at_eastmere() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var loom = _structure(w, "loom", Vector2i(314, 122))
	if not Plans.place_refusal(defs, pc, "loom").contains("don't know"):
		return "the loom needs its plan: '%s'" % Plans.place_refusal(defs, pc, "loom")
	pc.pos = Places.beside(w, defs, loom, Vector2i(314, 124))
	Tiers.update(w, defs)
	pc.skills["construction"] = 1.0
	if not Plans.study_refusal(w, defs, pc, loom).contains("construction"):
		return "studying it wants construction 3: '%s'" % Plans.study_refusal(w, defs, pc, loom)
	pc.skills["construction"] = float(defs.get_def("structures", "loom").build.study_level)   # (0.54.2: 15, was 3)
	var why := Plans.begin_study(w, defs, pc, int(loom.id))
	if why != "":
		return "studying the loom: %s" % why
	w.time = int(pc.ai.study.until)
	Plans.study_tick(w, defs, pc)
	if not Plans.knows(pc, "loom") or Plans.place_refusal(defs, pc, "loom") != "":
		return "studied, the loom's plan is the player's: %s" % Plans.place_refusal(defs, pc, "loom")
	# and it could be taught by Eastmere's weavers
	var w2 := _world()
	if not "loom" in Plans.teachable(_who(w2, "Wynn"), w2.pc_entity()):
		return "Wynn could teach the loom's plan"
	# a written plan read teaches it too
	var pc2 = w2.pc_entity()
	_give(w2, pc2, "written_plan_loom", 1)
	if Plans.read(w2, defs, pc2, "written_plan_loom") != "" or not Plans.knows(pc2, "loom"):
		return "reading the written plan teaches the loom"
	return _problems(w)


func the_whole_chain_to_clothes_and_a_cloak() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["crafting"] = 3.0
	pc.skills["animal_handling"] = 2.0
	pc.skills["farming"] = 2.0
	# the wool: shorn from the player's own sheep in summer
	_to_day(w, _season_day("summer") + 1)
	_flock_at_home(w, 4)
	var why := _work(w, pc, "shear_sheep")
	if why != "":
		return "shearing: %s" % why
	_give(w, pc, "poles", 1)
	why = _work(w, pc, "make_spindle")
	if why != "":
		return "spindle: %s" % why
	var spun := 0
	while Inventory.count(pc.inventory, "wool") > 0 and spun < 20:
		why = _work(w, pc, "spin_wool")
		if why != "":
			return "spinning: %s" % why
		spun += 1
	if Inventory.count(pc.inventory, "yarn") < 6:
		return "about 12 wool spun should be 6+ yarn: %d" % Inventory.count(pc.inventory, "yarn")
	# weaving wants a loom beside you: build one (the plan learned from Wynn)
	why = _work(w, pc, "weave_wool_cloth")
	if not why.contains("loom"):
		return "weaving wants a loom beside you: '%s'" % why
	Plans.learn(w, defs, pc, "loom", "taught")
	var loom = w.add_structure(defs, "loom", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos) + Vector2i(0, 2))
	pc.pos = Places.beside(w, defs, loom, pc.pos)
	for i in 2:
		why = _work(w, pc, "weave_wool_cloth")
		if why != "":
			return "weaving wool cloth: %s" % why
	why = _work(w, pc, "sew_wool_cloak")
	if why != "" or Inventory.count(pc.inventory, "wool_cloak") != 1:
		return "sewing a wool cloak from two cloth: %s" % why
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak":
		return "the cloak is worn"
	# the linen: flax spun, woven, sewn
	_give(w, pc, "flax", 12)
	for i in 6:
		why = _work(w, pc, "spin_flax")
		if why != "":
			return "spinning flax: %s" % why
	for i in 2:
		why = _work(w, pc, "weave_linen")
		if why != "":
			return "weaving linen: %s" % why
	why = _work(w, pc, "sew_peasant_clothes")
	if why != "" or Inventory.count(pc.inventory, "peasant_clothes") < 2:
		return "sewing peasant clothes: %s" % why
	var ev := _events(w, "made").filter(func(e): return String(e.data.get("process", "")) == "sew_wool_cloak")
	if ev.is_empty():
		return "a made event for the cloak"
	return _problems(w)


## Eastmere's Corbin in a reed cape, the cloaks in store gone, wool and a spindle at home: the
## household wants clothes, and in the bubble someone spins, weaves at the loom and sews.
func villagers_short_of_a_cloak_make_one_in_the_bubble() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1, 8)
	var home: Rect2i = Places.area(w, "eastmere")
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, "wool_cloak")
		if n > 0:
			Inventory.take(s.storage, "wool_cloak", n)
			w.ledger_change("wool_cloak", -n)
	var wynn = _who(w, "Wynn")
	var store = Places.store(w, defs, wynn, home)
	_stock(w, store, "wool", 12)
	_stock(w, store, "dried_berries", 200)
	_stock(w, store, "firewood", 60)
	_stock(w, store, "water", 20)
	var pc = w.pc_entity()
	pc.pos = Vector2i(318, 126)
	Tiers.update(w, defs)
	var pri: Dictionary = Priorities.of(w, defs, wynn)
	if not pri.has("clothes") or not "wool_cloak" in pri.clothes.items:
		return "Eastmere should want a wool cloak (Aldith and Corbin in reed capes): %s" % [pri.get("clothes")]
	if Textiles.job(w, defs, wynn, pri).is_empty():
		return "Wynn has a step toward it"
	if not ChoreList.wants(w, defs, "eastmere").any(func(c): return String(c.k) == "clothes"):
		return "the chore board lists the want"
	var made := {}
	var packed0 := 0
	for nm in ["Wynn", "Aldith", "Corbin"]:
		packed0 += Inventory.count(_who(w, nm).inventory, "wool_cloak")
	for h in 96:   # (0.86: four days. The chain is the same, but the household's other chores shift who weaves: the cloak came at hour 73, against 53 on 0.85)
		Sim.run(w, defs, Clock.HOUR)
		for nm in ["Wynn", "Aldith", "Corbin"]:
			var o = _who(w, nm)
			if o.alive:
				for nd in ["food", "water"]:
					o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		for ev in w.events.slice(maxi(0, w.events.size() - 200)):
			if ev.kind == "made" and String(ev.data.get("process", "")) in ["spin_wool", "weave_wool_cloth", "sew_wool_cloak"]:
				made[String(ev.data.process) + str(ev.t)] = String(ev.data.process)
		var cloaks := 0
		for nm in ["Aldith", "Corbin"]:
			if String(Needs.worn(defs, _who(w, nm)).get("cloak", "")) == "wool_cloak":
				cloaks += 1
		var packed := 0
		for nm in ["Wynn", "Aldith", "Corbin"]:   # (0.70: the world's draws moved; the cloak sewn may still be in its maker's pack, on the way to the store)
			packed += Inventory.count(_who(w, nm).inventory, "wool_cloak")
		if packed > packed0:
			cloaks += packed - packed0
		if cloaks > 0 or Inventory.count(Places.stock(w, defs, home), "wool_cloak") > 0:
			var kinds := {}
			for k in made:
				kinds[made[k]] = true
			if not kinds.has("spin_wool") or not kinds.has("weave_wool_cloth"):
				return "the cloak should come of spinning and weaving: %s" % [kinds.keys()]
			return _problems(w)
	var counts := {}
	for k in made:
		counts[made[k]] = int(counts.get(made[k], 0)) + 1
	var where := ""
	for nm in ["Wynn", "Aldith", "Corbin"]:
		where += " %s: %s" % [nm, _who(w, nm).ai.get("goal", "")]
	return "four days and no wool cloak at Eastmere: %s;%s; yarn %d cloth %d" % [counts, where,
			Inventory.count(Places.stock(w, defs, home), "yarn"), Inventory.count(Places.stock(w, defs, home), "wool_cloth")]


func the_hourly_tier_keeps_up() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1, 8)
	var home: Rect2i = Places.area(w, "eastmere")
	var wynn = _who(w, "Wynn")
	var store = Places.store(w, defs, wynn, home)
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, "wool_cloak")
		if n > 0:
			Inventory.take(s.storage, "wool_cloak", n)
			w.ledger_change("wool_cloak", -n)
	_stock(w, store, "wool", 6)
	_stock(w, store, "dried_berries", 400)   # (the larder full and the woodpile: nothing pressing before it)
	_stock(w, store, "firewood", 80)
	_stock(w, store, "water", 20)
	Tiers.update(w, defs)
	if wynn.tier < 2:
		return "Wynn should be away from the player (tier %d)" % wynn.tier
	var pri: Dictionary = Priorities.of(w, defs, wynn)
	var j: Dictionary = Textiles.job(w, defs, wynn, pri)
	if j.is_empty() or String(j.pid) != "spin_wool":
		return "Wynn's step: spin the wool (%s)" % [j]
	var before := Inventory.count(Places.stock(w, defs, home), "yarn")
	for h in 4:
		Textiles.act_away(w, defs, wynn, Textiles.job(w, defs, wynn, Priorities.of(w, defs, wynn)))
		w.time += Clock.HOUR
	var yarn := Inventory.count(Places.stock(w, defs, home), "yarn") - before
	if yarn < 2:
		return "four hours away should spin two yarn or so into the store: %d" % yarn
	if Inventory.count(wynn.inventory, "yarn") > 0:
		return "the yarn goes into the store"
	# and the hourly step chooses it for itself
	var chose := false
	var goals := []
	for h in 24:
		Tiers.step(w, defs, wynn)
		goals.append(String(wynn.ai.get("goal", "")))
		if String(wynn.ai.get("goal", "")) == Textiles.GOAL:
			chose = true
			break
		w.time += Clock.HOUR
	if not chose:
		return "a day of Wynn's hours away and no spinning: %s (want %s)" % [goals, Priorities.of(w, defs, wynn).get("clothes")]
	return _problems(w)


func the_day_step_keeps_up() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1, 1)
	var home: Rect2i = Places.area(w, "eastmere")
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, "wool_cloak")
		if n > 0:
			Inventory.take(s.storage, "wool_cloak", n)
			w.ledger_change("wool_cloak", -n)
	var store = Places.stores(w, defs, home)[0]
	_stock(w, store, "wool", 12)
	_stock(w, store, "dried_berries", 400)
	_stock(w, store, "firewood", 80)
	w.skipping = true
	var corbin = _who(w, "Corbin")
	for d in 20:
		Chronicle.run_days(w, defs, 1)
		if String(Needs.worn(defs, corbin).get("cloak", "")) == "wool_cloak" or String(Needs.worn(defs, _who(w, "Aldith")).get("cloak", "")) == "wool_cloak":
			return _problems(w)
	return "twenty days of the day step and no wool cloak worn at Eastmere: yarn %d, cloth %d, cloaks in store %d" % [
			Inventory.count(Places.stock(w, defs, home), "yarn"), Inventory.count(Places.stock(w, defs, home), "wool_cloth"), Inventory.count(Places.stock(w, defs, home), "wool_cloak")]


func a_household_raises_a_loom_when_it_needs_one() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 1)
	var hale = _who(w, "Hale")
	var home: Rect2i = Places.area(w, "homestead")
	if not Textiles.loom_want(w, defs, "homestead", Priorities.members(w, "homestead")).is_empty():
		return "no loom wanted with nothing spun"
	var store = Places.store(w, defs, hale, home)
	_stock(w, store, "yarn", 6)
	if not Textiles.loom_want(w, defs, "homestead", Priorities.members(w, "homestead")).is_empty():
		return "nobody at the homestead knows the loom: none wanted"
	Plans.learn(w, defs, hale, "loom", "taught")
	var lw := Textiles.loom_want(w, defs, "homestead", Priorities.members(w, "homestead"))
	if String(lw.get("type", "")) != "loom" or int(lw.by) != hale.id:
		return "Hale knows the loom and there's yarn to weave: a loom wanted (%s)" % [lw]
	return _problems(w)


func trade_worths_and_traders() -> String:
	var bw := func(i): return Trade.base_worth(defs, i)
	var chain := [["wool_cloak", "wool_cloth", 2], ["wool_cloth", "yarn", 3], ["yarn", "wool", 1],
			["peasant_clothes", "linen", 2], ["linen", "linen_thread", 3], ["linen_thread", "flax", 2]]
	for c in chain:
		if float(bw.call(c[0])) < float(bw.call(c[1])) * int(c[2]):
			return "%s (%.1f) should be worth at least what it's made of: %d %s (%.1f)" % [c[0], bw.call(c[0]), c[2], c[1], bw.call(c[1])]
	if Trade.base_worth(defs, "animal:sheep") <= 0.0:
		return "a sheep has a worth"
	var makes: Array = defs.config.far.kinds.weavers.makes.map(func(m): return String(m.item))
	for it in ["wool", "linen", "flax_seed", "drop_spindle", "written_plan_loom"]:
		if not it in makes:
			return "weavers' traders should carry %s" % it
	return ""


func a_textile_world_round_trips_a_save() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, _season_day("summer") + 1)
	var flock := _flock_at_home(w, 2)
	_work(w, pc, "shear_sheep")
	var wynn = _who(w, "Wynn")
	wynn.t2["cloth"] = {"pid": "spin_wool", "h": 0.5}
	var d1 := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d1, defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var d2 := Codec.to_dict(w2, defs, "t")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	if Codec.to_json(d1) != Codec.to_json(d2):
		return "the world should save and load the same"
	var a2 = w2.entities[flock[0].id]
	if Livestock.yield_ready(w2, defs, a2):
		return "a shorn sheep stays shorn through a reload"
	if _sheep(w2, "eastmere").size() != 3 or _structure(w2, "loom", Vector2i(314, 122)) == null:
		return "nothing added twice on reload"
	if Feral.herds(w2).get("sheep", {}).size() != 2:
		return "no feral sheep added on reload of a world that has them"
	Sim.run(w2, defs, Clock.HOUR)
	return _problems(w2)


func old_saves_gain_the_flock_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var files: Array = []
	for f in DirAccess.get_files_at(fixtures):
		if f.ends_with(".json"):
			files.append(f)
	files.sort()
	var tried := 0
	for f in files:
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var w: World = r.world
		if not w.place_ids.has("eastmere"):
			continue
		tried += 1
		var flock := _sheep(w, "eastmere")
		if flock.size() != 3 or _structure(w, "pen", Vector2i(326, 128)) == null:
			return "%s: Eastmere's flock (3) and pen on load: %d sheep" % [f, flock.size()]
		if _structure(w, "loom", Vector2i(314, 122)) == null:
			return "%s: Eastmere's loom on load" % f
		var wynn = Places.map_person(w, "Wynn", "eastmere")
		if wynn != null and not Plans.knows(wynn, "loom"):
			return "%s: Wynn learns the loom's plan on load" % f
		if Feral.herds(w).get("sheep", {}).size() < 1:
			return "%s: the feral sheep come to an older world" % f
		var feral_goats: int = Feral.herds(w).get("goat", {}).size()
		var store = _structure(w, "hut", Vector2i(311, 118))
		if store != null and Inventory.count(store.storage, "flax_seed") <= 0:
			return "%s: Eastmere's store gains its flax seed" % f
		# loaded again: nothing comes twice
		var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
		if r2.world == null:
			return "%s reloaded: %s" % [f, r2.error]
		var w2: World = r2.world
		if _sheep(w2, "eastmere").size() != 3 or w2.structures.filter(func(s): return String(s.type) == "loom").size() != w.structures.filter(func(s): return String(s.type) == "loom").size():
			return "%s: the flock and the loom come once" % f
		if Feral.herds(w2).get("sheep", {}).size() != Feral.herds(w).get("sheep", {}).size() or Feral.herds(w2).get("goat", {}).size() != feral_goats:
			return "%s: the feral herds come once" % f
		var came := _events(w, "flock_came") + _events(w, "livestock_came")
		if came.is_empty() and flock.size() > 0 and not w.events.any(func(ev): return ev.kind in ["flock_came", "livestock_came"]):
			return "%s: the flock's coming is told" % f
		if _events(w2, "flock_came").size() != _events(w, "flock_came").size():
			return "%s: told once" % f
		var p := _problems(w2)
		if p != "":
			return "%s: %s" % [f, p]
	if tried == 0:
		return "no fixture with Eastmere in %s" % fixtures
	return ""
