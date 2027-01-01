extends SceneTree
## 0.70: cows and pigs (CLAUDE.md "0.70 cattle070"; systems/cattle.gd). Cows give milk,
## eat three times a goat's hay, slaughter for beef and three hides (1.6); cheese and butter from milk,
## leather from a tanned hide; pigs forage near the woods, eat what rots in the stores, breed
## in litters; villagers cull in the bubble, the hourly tier, and the day step (1.6: what the
## stores won't feed through the winter, the player's household too: tools/check_herds160.gd has the rest); manure and mucking out are gone (0.79); feral cows and pigs;
## map villages keep cows and pigs, and older worlds gain them once on load.
## tests/test_cattle070.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_cattle070.gd -- [--fixtures /abs/dir] [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Cattle := preload("res://sim/systems/cattle.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-03T00:00:00Z"

var defs: Defs
var fixtures := ""
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_data", "a_cow_is_dear_and_hungry", "milk_beef_and_a_hide", "cheese_butter_and_leather",
			"villagers_make_cheese_and_tan", "pigs_forage_only_near_woods", "pigs_eat_what_rots", "pigs_breed_in_litters",
			"manure_and_mucking_are_gone", "villagers_cull_in_every_tier", "a_full_pack_makes_room_or_leaves_the_milking",
			"the_players_beasts_too", "feral_cows_and_pigs", "map_villages_keep_cows_and_pigs",
			"older_worlds_gain_them_once"]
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

func _world(p_seed := 7, opts := {}) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, opts)
	w._defs = defs
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)
	return w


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


func _work(w: World, e, pid: String) -> String:
	var c: Dictionary = Work.check(w, defs, e, pid)
	if c.why != "":
		return c.why
	Work._complete(w, defs, e, pid, c.source)
	return ""


func _place(w: World, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


func _of(w: World, place: String, kind: String) -> Array:
	return Livestock.owned(w, place).filter(func(a): return a.alive and a.animal == kind)


func _pen_of(w: World, place: String):
	var area := Places.area(w, place)
	return Livestock.nearest_pen(w, defs, area, area.get_center())


## `n` of `kind` kept by `place`, in its pen (grown, fed).
func _herd(w: World, place: String, kind: String, n: int, tier := 1) -> Array:
	var pen = _pen_of(w, place)
	var area := Places.area(w, place)
	var out := []
	for i in n:
		var spot: Vector2i = Livestock.pen_tile(w, defs, pen, area.get_center()) if pen != null else area.get_center()
		out.append(Livestock.keep(w, defs, kind, place, spot, tier))
	return out


## The player at home with `n` of `kind` of the homestead's beside them, all grown.
func _beside_pc(w: World, kind: String, n: int) -> Array:
	var pc = w.pc_entity()
	var out := []
	for i in n:
		var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		out.append(Livestock.keep(w, defs, kind, "homestead", spot, 1))
	return out


func _empty(w: World, e) -> void:
	for st in e.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory.clear()


func _count_home(w: World, place: String, item: String) -> int:
	var n := Inventory.count(Places.stock(w, defs, Places.area(w, place)), item)
	for m in Places.members(w, place):
		n += Inventory.count(m.inventory, item)
	return n


# --- the scenarios ------------------------------------------------------------------------------

func the_data() -> String:
	for id in ["butter", "cheese", "leather", "leather_jerkin"]:
		if not defs.has("items", id):
			return "item %s" % id
	if not String(defs.sources.get("items/leather", "")).ends_with("items/cattle.json"):
		return "leather is defined in data/items/cattle.json (%s)" % defs.sources.get("items/leather", "")
	for k in ["cow", "pig"]:
		var d: Dictionary = defs.get_def("animals", k)
		if not d.has("livestock") or not d.livestock.has("feral") or not Cattle.butchered(defs, k):
			return "%s is kept, has feral herds, and can be slaughtered" % k
		for work in ["feed", "tame", "slaughter"]:   # (feed: what it eats, never work; 0.79)
			if Livestock.process_for(defs, k, work) == "":
				return "%s has no %s process" % [k, work]
	if Livestock.process_for(defs, "cow", "yield") != "milk_cow":
		return "cows are milked"
	if not Preserve.recipes(defs).any(func(r): return String(r.pid) == "make_cheese"):
		return "cheese is a laying-by recipe: %s" % [Preserve.recipes(defs).map(func(r): return r.pid)]
	if not Lazy_warm_has("res://sim/systems/cattle.gd"):
		return "cattle.gd is warmed (Lazy.WARM)"
	return ""


func Lazy_warm_has(path: String) -> bool:
	return path in load("res://sim/core/lazy.gd").WARM


func a_cow_is_dear_and_hungry() -> String:
	var goat: float = Trade.base_worth(defs, Trade.ANIMAL + "goat")
	var cow: float = Trade.base_worth(defs, Trade.ANIMAL + "cow")
	var pig: float = Trade.base_worth(defs, Trade.ANIMAL + "pig")
	print("  worth: goat %.0f, cow %.0f, pig %.0f" % [goat, cow, pig])
	if cow < 1.8 * goat:
		return "a cow is dear: %.0f against a goat's %.0f" % [cow, goat]
	if pig <= 0.0 or pig >= goat:
		return "a pig is worth something, less than a goat: %.0f" % pig
	var gd: float = Livestock.feed_per_day(defs, "goat")
	var cd: float = Livestock.feed_per_day(defs, "cow")
	if absf(cd - 3.0 * gd) > 0.01:
		return "a cow eats three times a goat's hay: %.2f against %.2f" % [cd, gd]
	if float(Livestock.block_of(defs, "cow").get("room", 1.0)) < 2.0:
		return "a cow takes two goats' room"
	# a winter's hay: the fodder the season before winter asks for, per cow
	var w := _world()
	_to_day(w, _season_day("autumn") + 2)
	var pc = w.pc_entity()
	_beside_pc(w, "cow", 2)
	var jobs: Array = Livestock.fodder_jobs(w, defs, pc, Places.area(w, "homestead"), null)
	var hay := jobs.filter(func(j): return String(j.item) == "hay")
	if hay.is_empty() or int(hay[0].short) < 2 * 3 * int(defs.config.calendar.season_days) - 40:
		return "two cows want about 90 hay for the winter: %s" % [jobs]
	return _problems(w)


func milk_beef_and_a_hide() -> String:
	var w := _world()
	_to_day(w, _season_day("winter") + 2)
	var pc = w.pc_entity()
	var cows := _beside_pc(w, "cow", 2)
	cows[0].needs["food"] = 30.0
	# 0.79: a hungry cow eats from the stores at home by itself; nobody feeds it by hand.
	if Work.check(w, defs, pc, "feed_cow").why != Livestock.FEEDS_ITSELF:
		return "feeding is no work: %s" % Work.check(w, defs, pc, "feed_cow").why
	var store = Places.store(w, defs, pc, Places.area(w, "homestead"))
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for item in ["hay", "oats"]:
			w.ledger_change(item, -Inventory.take(st.storage, item, 999).qty)
	Livestock.hour(w, defs, cows[0])
	if not Livestock.hungry(cows[0]):
		return "nothing in the stores, and the cow stays hungry"
	_stock(w, store, "hay", 2)
	w.time += Clock.HOUR
	Livestock.hour(w, defs, cows[0])
	if float(cows[0].needs.food) < 99.0 or Inventory.count(store.storage, "hay") >= 2:
		return "a hay from the store fills the hungry cow: %.0f, %d left" % [float(cows[0].needs.food), Inventory.count(store.storage, "hay")]
	var why := ""
	cows[1].needs["food"] = 100.0
	var before := Inventory.count(pc.inventory, "milk")
	why = _work(w, pc, "milk_cow")
	var got := Inventory.count(pc.inventory, "milk") - before
	if why != "" or got < 6:
		return "two fed cows give about 8 milk: %d (%s)" % [got, why]
	# a cow's food runs down three times a day out of the grazing (nothing left in the store to eat)
	w.ledger_change("hay", -Inventory.take(store.storage, "hay", 99).qty)
	var c = cows[1]
	c.needs["food"] = 100.0
	for h in 9:
		Livestock.hour(w, defs, c)
	if not Livestock.hungry(c):
		return "nine hours without grass and a cow is hungry: %.1f" % float(c.needs.food)
	_empty(w, pc)
	why = _work(w, pc, "slaughter_cow")
	if why != "" or Inventory.count(pc.inventory, "raw_meat") < 8 or Inventory.count(pc.inventory, "hide") != 3:
		return "a slaughtered cow: ten meat and three hides: %s %s" % [pc.inventory, why]
	return _problems(w)


func cheese_butter_and_leather() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2)
	var pc = w.pc_entity()
	var rack = null
	for s in w.structures:
		if String(s.type) == "drying_rack":
			rack = s
			break
	pc.pos = Places.beside(w, defs, rack, Vector2i(rack.pos[0], rack.pos[1]) + Vector2i(-3, 0))
	_give(w, pc, "milk", 7)
	if _work(w, pc, "churn_butter") != "" or Inventory.count(pc.inventory, "butter") != 1:
		return "three milk churn into a butter"
	if _work(w, pc, "make_cheese") != "" or Inventory.count(pc.inventory, "cheese") != 1:
		return "four milk at the rack make a cheese"
	var cheese: Dictionary = defs.get_def("items", "cheese")
	if float(cheese.spoilage.fresh_for_hours) < 24.0 * 90.0:
		return "a cheese keeps the winter"
	_give(w, pc, "hide", 3)
	for i in 3:
		if _work(w, pc, "tan_hide") != "":
			return "a hide tans at the rack: %s" % [pc.inventory]
	if Inventory.count(pc.inventory, "leather") < 2:
		return "a cow's three hides tan into about three leather (by skill): %s" % [pc.inventory]
	_give(w, pc, "leather", 1)
	pc.skills["crafting"] = 3.0
	if _work(w, pc, "sew_leather_jerkin") != "" or Inventory.count(pc.inventory, "leather_jerkin") != 1:
		return "two leather sew a jerkin: %s" % Work.check(w, defs, pc, "sew_leather_jerkin").why
	if _work(w, pc, "sew_leather_purse") != "" or Inventory.count(pc.inventory, "hide_purse") < 1:
		return "a leather sews a purse"
	# a hide keeps (1.6: a cowhide rotted in four days; a cow gives hides)
	var stacks := [{"item": "hide", "qty": 1, "spoil": 0.0}]
	w.ledger_change("hide", 1)
	Spoilage._spoil(w, defs, stacks, 24.0 * 90.0, pc.id)
	if stacks.is_empty():
		return "an untanned hide keeps"
	w.ledger_change("hide", -1)
	return _problems(w)


func villagers_make_cheese_and_tan() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 9)
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	for s in Places.stores(w, defs, home):   # the meat and fish out of the way: only milk and a hide to lay by
		for it in ["raw_meat", "raw_fish", "berries", "mushrooms"]:
			var n := Inventory.count(s.storage, it)
			if n > 0:
				Inventory.take(s.storage, it, n)
				w.ledger_change(it, -n)
	_stock(w, store, "milk", 8 + Preserve.reserve(w, defs, orrin, "milk", 24.0))   # 0.72.1: eight past what the household will drink
	var j: Dictionary = Preserve.job(w, defs, orrin, home, store)
	if j.is_empty() or String(j.pid) != "make_cheese":
		return "Orrin's laying by: cheese from the milk (%s)" % [j]
	var done := Preserve.dry(w, defs, orrin, store, j, 2)
	if done != 2 or _count_home(w, "brackenford", "cheese") != 2:
		return "two cheeses made at once from the store's milk, into the store: %d done, %d cheese" % [done, _count_home(w, "brackenford", "cheese")]
	for s in Places.stores(w, defs, home):   # 1.6: hides are tanned as a home craft (HomeCrafts), while leather is short
		for it in ["leather", "rabbit_pelt", "hide"]:
			var n := Inventory.count(s.storage, it)
			if n > 0:
				Inventory.take(s.storage, it, n)
				w.ledger_change(it, -n)
	_stock(w, store, "hide", 1)
	var HomeCrafts = load("res://sim/systems/home_crafts.gd")
	var hw: Dictionary = HomeCrafts.want(w, defs, home, [orrin], Places.stock(w, defs, home))
	if hw.is_empty() or String(hw.pid) != "tan_hide":
		return "then the hide tanned (%s)" % [hw]
	return _problems(w)


func pigs_forage_only_near_woods() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2)
	var pc = w.pc_entity()
	var pig = _beside_pc(w, "pig", 1)[0]
	var ld: Dictionary = Livestock.block(defs, pig)
	# find a spot near the woods and one far from them
	var near_p := Vector2i(-1, -1)
	var far_p := Vector2i(-1, -1)
	var r := int(ld.forages.within)
	for y in range(100, 200, 3):
		if near_p.x >= 0 and far_p.x >= 0:
			break
		for x in range(20, 250, 3):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or (near_p.x >= 0 and far_p.x >= 0):
				continue
			var any := false
			for dy in range(-r - 4, r + 5):
				for dx in range(-r - 4, r + 5):
					if w.map.has_tag(p + Vector2i(dx, dy), "forest"):
						any = true
			if any and near_p.x < 0 and w.map.has_tag(p + Vector2i(1, 0), "forest"):
				near_p = p
			if not any and far_p.x < 0:
				far_p = p
	if near_p.x < 0 or far_p.x < 0:
		return "found no spots to test (%s, %s)" % [near_p, far_p]
	pig.pos = near_p
	pig.needs["food"] = 40.0
	Livestock.hour(w, defs, pig)
	if float(pig.needs.food) < 99.0:
		return "beside the woods in summer a pig forages: %.1f" % float(pig.needs.food)
	pig.pos = far_p
	pig.needs["food"] = 100.0
	for fpid in Livestock.feed_processes(defs, "pig"):   # (0.79: nothing at home it could eat by itself)
		for inp in defs.get_def("processes", fpid).inputs:
			for st in Places.stores(w, defs, Places.area(w, "homestead")):
				w.ledger_change(String(inp.item), -Inventory.take(st.storage, String(inp.item), 9999).qty)
	for h in 30:
		Livestock.hour(w, defs, pig)
	if not Livestock.hungry(pig):
		return "far from any woods it goes hungry even in summer: %.1f" % float(pig.needs.food)
	if Livestock.state_words(w, defs, pig).find("forage") < 0 and not Livestock.hungry(pig):
		return "its card says why"
	pig.needs["food"] = 60.0
	if Livestock.state_words(w, defs, pig).find("forage") < 0:
		return "its card says it can't forage here: %s" % Livestock.state_words(w, defs, pig)
	# a goat grazes anywhere as before
	var goat = _beside_pc(w, "goat", 1)[0]
	goat.pos = far_p
	goat.needs["food"] = 40.0
	Livestock.hour(w, defs, goat)
	if float(goat.needs.food) < 99.0:
		return "a goat grazes anywhere in summer"
	return ""


func pigs_eat_what_rots() -> String:
	var w := _world()
	_to_day(w, _season_day("winter") + 2)
	var pigs := _herd(w, "brackenford", "pig", 3)
	for p in pigs:
		p.needs["food"] = 20.0
	var store = null
	for s in Places.stores(w, defs, Places.area(w, "brackenford")):
		store = s
		break
	Inventory.add(store.storage, "berries", 20)
	w.ledger_change("berries", 20)
	var before := _events(w, "ate_scraps").size()
	Spoilage._spoil(w, defs, store.storage, 1000.0, int(store.id), store)
	if Inventory.count(store.storage, "berries") > 0:
		return "the berries rot"
	if _events(w, "ate_scraps").size() != before + 1:
		return "the rot goes to the pigs: %s" % [_events(w, "ate_scraps")]
	var fed := pigs.filter(func(p): return float(p.needs.food) > 50.0).size()
	if fed < 1:
		return "twenty rotten berries feed a hungry pig or two: %s" % [pigs.map(func(p): return p.needs.food)]
	# a store elsewhere rots to nobody
	var hs = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(hs.storage, "berries", 10)
	w.ledger_change("berries", 10)
	var n := _events(w, "ate_scraps").size()
	Spoilage._spoil(w, defs, hs.storage, 1000.0, int(hs.id), hs)
	if _events(w, "ate_scraps").size() != n:
		return "no pigs at the homestead: nothing eats it"
	return _problems(w)


func pigs_breed_in_litters() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2)
	var place := _place(w, "eastmere")
	for a in Livestock.owned(w, "eastmere"):   # (1.5: a pen feeds 16: the pigs have it to themselves)
		load("res://sim/systems/animals.gd").remove(w, a)
	var sizes := {}
	for i in 200:
		for a in _of(w, "eastmere", "pig"):
			Livestock.slaughter(w, defs, w.pc_entity(), a)
			Inventory.take(w.pc_entity().inventory, "raw_meat", Inventory.count(w.pc_entity().inventory, "raw_meat"))
		for id in w.entity_ids().duplicate():
			var a = w.entities[id]
			if a.kind == "animal" and not a.alive:
				load("res://sim/systems/animals.gd").remove(w, a)
		w.ledger = {}
		_herd(w, "eastmere", "pig", 2)   # (x PLAIN_BIRTH: 0.79's one rate)
		Livestock._births(w, defs, place, Livestock.owned(w, "eastmere"))
		var n := _of(w, "eastmere", "pig").size() - 2
		sizes[n] = int(sizes.get(n, 0)) + 1
	print("  litters in 200 days: %s" % [sizes])
	var litters := 0
	for k in sizes:
		if int(k) >= 2:
			litters += int(sizes[k])
		if int(k) == 1 or int(k) > 4:
			return "a pig's litter is two to four: %s" % [sizes]
	if litters < 10:
		return "pigs breed often: %d litters in 200 tries" % litters
	return ""


## 0.79 (the designer: "remove mucking out stalls, remove manure as an item"): nothing heaps in
## a pen, nothing is mucked out, manure is no item and no field takes it; an older world's pen
## heap is forgotten on load.
func manure_and_mucking_are_gone() -> String:
	if defs.has("items", "manure") or defs.has("processes", "muck_out") or defs.has("processes", "spread_manure"):
		return "manure, mucking out and spreading are gone from the data"
	for k in ["cow", "pig", "goat", "hen", "sheep"]:
		if defs.has("animals", k) and Livestock.block_of(defs, k).has("manure_per_day"):
			return "%s still leaves manure" % k
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 9)
	var pen = _pen_of(w, "brackenford")
	_herd(w, "brackenford", "cow", 2)
	_herd(w, "brackenford", "pig", 2)
	for i in 5:
		Livestock.day_change(w, defs)
	if pen.has("muck"):
		return "nothing heaps in the pen"
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var j: Dictionary = Livestock.next_job(w, defs, orrin, home, Places.store(w, defs, orrin, home))
	if String(j.get("kind", "")) in ["muck", "feed", "nurture"]:
		return "no mucking, feeding or care job: %s" % [j]
	if ChoreList.now(w, defs, "brackenford").any(func(c): return String(c.id) in ["muck", "manure"] or String(c.id).begins_with("nurture:") or String(c.id).begins_with("feed:")):
		return "the chore board lists none of it: %s" % [ChoreList.now(w, defs, "brackenford").map(func(c): return c.id)]
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	for st in d.structures:
		if int(st.id) == int(pen.id):
			st["muck"] = 1234
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return String(r.error)
	for s in r.world.structures:
		if s.has("muck"):
			return "an older world's heap is forgotten on load"
	return _problems(w)


## The feed the pigs eat out of a place's stores: nothing to carry them through the winter.
func _no_pig_feed(w: World, place: String) -> void:
	for s in Places.stores(w, defs, Places.area(w, place)):
		for st in s.storage.duplicate():
			if String(st.item) in ["roots", "turnip", "barley", "oats", "carrot", "cabbage", "barley_seed"]:
				w.ledger_change(String(st.item), -int(st.qty))
				s.storage.erase(st)


func villagers_cull_in_every_tier() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 12, 9)
	_no_pig_feed(w, "brackenford")
	var home := Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	Tiers.update(w, defs)
	var pigs := _herd(w, "brackenford", "pig", 6, orrin.tier)
	for p in pigs:
		p.tier = orrin.tier
	var j: Dictionary = Livestock.next_job(w, defs, orrin, home, Places.store(w, defs, orrin, home), null, "cull:pig")
	if j.is_empty() or String(j.kind) != "cull" or int(j.animal) != pigs[5].id:
		return "six pigs, three days to winter, and no feed in: the newest culled first (%s)" % [j]
	if not ChoreList.now(w, defs, "brackenford").any(func(c): return String(c.id) == "cull:pig"):
		return "the chore board lists the killing"
	var meat := _count_home(w, "brackenford", "raw_meat")
	Livestock.tier2_tend(w, defs, orrin, j, home)
	if _of(w, "brackenford", "pig").size() != 5 or _count_home(w, "brackenford", "raw_meat") - meat < 6:
		return "an hour away: one pig killed, its meat in the stores (%d pigs, +%d meat)" % [_of(w, "brackenford", "pig").size(), _count_home(w, "brackenford", "raw_meat") - meat]
	if not Livestock.next_job(w, defs, orrin, home, Places.store(w, defs, orrin, home), null, "cull:pig").is_empty():
		return "one a day"
	# the day step, day by day, down to the pair left to breed
	for d in 5:
		w.time += Clock.DAY
		_no_pig_feed(w, "brackenford")
		for p in _of(w, "brackenford", "pig"):
			p.needs["food"] = 100.0   # (scraps enough for now: it is the winter they won't get through)
		Livestock.day(w, defs, _place(w, "brackenford"), Places.members(w, "brackenford"), null)
	if _of(w, "brackenford", "pig").size() != 2:
		return "the day step culls to a breeding pair: %d" % _of(w, "brackenford", "pig").size()
	# not in summer, however many
	var w2 := _world()
	_to_day(w2, _season_day("summer") + 2, 9)
	_no_pig_feed(w2, "brackenford")
	_herd(w2, "brackenford", "pig", 10)
	if Cattle.cull_target(w2, defs, "brackenford", Livestock.owned(w2, "brackenford")) != null:
		return "no killing in summer"
	# the bubble: the job is the slaughter, worked through Commands beside the beast
	var w3 := _world()
	_to_day(w3, _season_day("autumn") + 12, 9)
	_no_pig_feed(w3, "brackenford")
	var pc = w3.pc_entity()
	pc.pos = Places.free_beside(w3, Rect2i(Vector2i(205, 122), Vector2i.ONE), Vector2i(205, 122))
	Tiers.update(w3, defs)
	var bree = _who(w3, "Bree")
	_herd(w3, "brackenford", "pig", 5)
	var home3 := Places.area(w3, "brackenford")
	var j3: Dictionary = Livestock.next_job(w3, defs, bree, home3, Places.store(w3, defs, bree, home3), null, "cull:pig")
	if j3.is_empty():
		return "Bree has the cull in the bubble"
	bree.ai["asked"] = {"c": "cull:pig", "by": pc.id, "until": w3.time + 8 * Clock.HOUR}
	for h in 8:
		Sim.run(w3, defs, Clock.HOUR)
		if _of(w3, "brackenford", "pig").size() < 5:
			return _problems(w3)
	return "Bree never slaughtered the pig in the bubble (%s at %s, goal %s)" % [bree.action, bree.pos, bree.ai.get("goal", "")]


## A think that chose the milking, acted on.
func _turn(w: World, AI, e, job: Dictionary) -> void:
	var t = AI.think_of(e)
	t.best = {"name": "tend_animals", "job": job, "score": job.score}
	AI.tick_act(w, defs, e, t)


## 1.6.2 (nobody_stuck_at_the_pen; the designer: "Does anyone still stand about?"): a villager whose pack can't
## take the milk stood by the cows for hours. They take home what belongs there first, torches they made among
## it, and milk; with nothing to put away, the milking is set aside and they go and do something else.
func a_full_pack_makes_room_or_leaves_the_milking() -> String:
	var AI = load("res://sim/systems/ai.gd")
	for stuck in [false, true]:
		var w := _world()
		_to_day(w, _season_day("summer") + 2, 9)
		var pc = w.pc_entity()
		pc.pos = Places.free_beside(w, Rect2i(Vector2i(205, 122), Vector2i.ONE), Vector2i(205, 122))
		Tiers.update(w, defs)
		var bree = _who(w, "Bree")
		var cows := _herd(w, "brackenford", "cow", 2)
		var home := Places.area(w, "brackenford")
		_empty(w, bree)
		var item := "iron_spear" if stuck else "torch"   # (one they wield, and as heavy as it takes)
		if stuck:
			_give(w, bree, item, 1)
			bree.inventory[0]["qty"] = 1
			bree.attributes["strength"] = 1.0
		while Inventory.weight(defs, bree.inventory) + 1.0 < Inventory.carry_limit(defs, bree):
			_give(w, bree, "water" if stuck else item, 1)
		var job := {"kind": "yield", "pid": "milk_cow", "animal": cows[0].id, "score": Livestock.SCORE_YIELD}
		bree.pos = Livestock.beside_animal(w, defs, cows[0], bree.pos)
		if not Work.check(w, defs, bree, "milk_cow").why.contains("too full"):
			return "the pack can't take the milk, to begin with: '%s'" % Work.check(w, defs, bree, "milk_cow").why
		bree.ai["goal"] = "tend_animals"
		if stuck:
			_turn(w, AI, bree, job)
			if not AI.benched(w, bree, "tend_animals") or bree.action != null:
				return "nothing to put away: the milking set aside for others (%s)" % [bree.ai.get("bench", {})]
			continue
		_turn(w, AI, bree, job)
		for i in 180:
			if Inventory.count(bree.inventory, "torch") <= 1:
				break
			Sim.run(w, defs, 60)
		var stored := 0
		for s in Places.stores(w, defs, home):
			stored += Inventory.count(s.storage, "torch")
		if Inventory.count(bree.inventory, "torch") != 1 or stored < 10:
			return "the torches are in the store, but the one they keep: %d kept, %d in the stores" % [Inventory.count(bree.inventory, "torch"), stored]
		var p := _problems(w)
		if p != "":
			return p
		bree.action = null
		for a in cows:
			a.needs["food"] = 100.0
		bree.pos = Livestock.beside_animal(w, defs, cows[0], bree.pos)
		_turn(w, AI, bree, job)
		if bree.action == null or String(bree.action.get("process", "")) != "milk_cow":
			return "room made, and the cows milked: %s (%s)" % [bree.action, Work.check(w, defs, bree, "milk_cow").why]
	return ""


## 1.6 (cull_for_winter; the designer: "Villagers in my village should follow the same rules everywhere
## else"): the player's household does it too, but never the player.
func the_players_beasts_too() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 12, 9)
	_no_pig_feed(w, "homestead")
	var pigs := _beside_pc(w, "pig", 8)
	if Cattle.cull_target(w, defs, "homestead", Livestock.owned(w, "homestead")) == null:
		return "the player's pigs are culled by the same rule"
	if not Livestock.next_job(w, defs, w.pc_entity(), Places.area(w, "homestead"), null, null, "cull:pig").is_empty():
		return "the player isn't set to it"
	for p in pigs:
		p.ai["led_by"] = w.pc
	if Cattle.cull_target(w, defs, "homestead", Livestock.owned(w, "homestead").filter(func(a): return a.animal == "pig")) != null:
		return "one the player leads is left"
	return ""


func feral_cows_and_pigs() -> String:
	var w := _world()
	var herds: Dictionary = Feral.herds(w)
	if herds.get("cow", {}).is_empty() or herds.get("pig", {}).is_empty():
		return "feral cows and pigs at founding: %s" % [herds.keys()]
	var pig = null
	for hid in herds.pig:
		pig = herds.pig[hid][0]
		break
	if Livestock.tame_refusal(w, defs, w.pc_entity(), pig).find("yours") >= 0:
		return "a feral pig is nobody's"
	if Livestock.lure_process(defs, "pig", [[{"item": "roots", "qty": 4, "spoil": 0.0}]]) == "":
		return "roots in the pack lure a pig"
	return _problems(w)


func map_villages_keep_cows_and_pigs() -> String:
	var w := _world(7, {"map": "grown_region"})
	for want in [["westwick", "cow"], ["coldthorpe", "pig"], ["hazeldale", "pig"]]:
		if w.place_ids.has(want[0]) and Places.members(w, want[0]).size() > 0 and _of(w, want[0], want[1]).is_empty():
			return "%s keeps %s at founding" % want
	# the grown map is made by the same rules as a seed's map: herders keep cows, farmers and fishers pigs
	var kinds: Array = defs.config.mapgen.kinds
	var herders: Array = kinds.filter(func(k): return String(k.id) == "herders")
	var farmers: Array = kinds.filter(func(k): return String(k.id) == "farmers")
	if not herders[0].livestock.any(func(l): return String(l.animal) == "cow") or not farmers[0].livestock.any(func(l): return String(l.animal) == "pig"):
		return "made maps: herders keep cows, farmers pigs"
	return _problems(w)


const FIXTURES := ["v1_founded_day2.json", "v12_far.json", "v16_enchanted.json"]

## world19 (the player's, on 0.68.1) and a few fixtures: the map villages gain their cows and pigs
## once on load (a household to keep them, a pen or open ground), the feral herds come, and a
## reload brings nothing twice.
func older_worlds_gain_them_once() -> String:
	var files: Array = []
	if fixtures != "":
		for f in DirAccess.get_files_at(fixtures):
			if f in FIXTURES:   # (a few: each grows to the big map on load, and that is slow)
				files.append(fixtures.path_join(f))
	files.sort()
	if playtest != "":
		files.append(playtest)
	if files.is_empty():
		return "--fixtures or --playtest not given"
	var tried := 0
	for f in files:
		var r := Store.read_world_file(f, defs)
		if r.world == null:
			return "%s: %s" % [f.get_file(), r.error]
		var w: World = r.world
		if String(w.map.id) != "grown_region":
			continue
		tried += 1
		var came := {}
		for ev in _events(w, "flock_came"):
			if String(ev.data.get("animal", "")) in ["cow", "pig"]:
				came[String(ev.data.place)] = String(ev.data.animal)
		var lines := PackedStringArray()
		for want in [["westwick", "cow"], ["coldthorpe", "pig"], ["hazeldale", "pig"]]:
			var n := _of(w, want[0], want[1]).size()
			lines.append("%s %d %s" % [want[0], n, want[1]])
			if Places.members(w, want[0]).size() > 0 and n == 0:
				return "%s: %s should gain its %s (lived in)" % [f.get_file(), want[0], want[1]]
		var herds: Dictionary = Feral.herds(w)
		if herds.get("cow", {}).is_empty() or herds.get("pig", {}).is_empty():
			return "%s: feral cows and pigs come once on load" % f.get_file()
		print("  %s: %s; feral cow herds %d, pig herds %d; told %s" % [f.get_file(), ", ".join(lines), herds.cow.size(), herds.pig.size(), came])
		var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
		if r2.world == null:
			return "%s reloaded: %s" % [f.get_file(), r2.error]
		var w2: World = r2.world
		for want in [["westwick", "cow"], ["coldthorpe", "pig"], ["hazeldale", "pig"]]:
			if _of(w2, want[0], want[1]).size() != _of(w, want[0], want[1]).size():
				return "%s: %s's %s come once" % [f.get_file(), want[0], want[1]]
		if Feral.herds(w2).get("cow", {}).size() != herds.cow.size() or Feral.herds(w2).get("pig", {}).size() != herds.pig.size():
			return "%s: the feral herds come once" % f.get_file()
		var p := _problems(w2)
		if p != "" and not f.ends_with("world19.json"):
			return "%s: %s" % [f.get_file(), p]
		if f == playtest:
			Sim.run(w2, defs, 2 * Clock.HOUR)
			# a day on, then a skipped week: the world goes on
			Sim.run(w2, defs, Clock.DAY)
			for d in 7:
				load("res://sim/systems/chronicle.gd").day(w2, defs)
			print("  %s goes on: day %d, cows %d, pigs %d (kept)" % [f.get_file(), Clock.day(w2.time),
					w2.entities.values().filter(func(a): return a.kind == "animal" and a.alive and a.animal == "cow" and int(a.owner) >= 0).size(),
					w2.entities.values().filter(func(a): return a.kind == "animal" and a.alive and a.animal == "pig" and int(a.owner) >= 0).size()])
	if tried == 0:
		return "no grown-map world among %s" % [files.map(func(x): return x.get_file())]
	return ""
