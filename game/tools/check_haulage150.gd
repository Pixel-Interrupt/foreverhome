extends "res://tools/check_ways150.gd"
## 1.5 (oxcart_villagers; sim/systems/haulage.gd): a village's trader takes the oxcart when there's more to
## carry than a handcart holds, drives it there and back, near the player and away, and builds one when it
## keeps finding there is. A made world, with open ground laid along the walk between two villages.
## tests/test_haulage150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_haulage150.gd [-- <name> ...]

const Haul := preload("res://sim/systems/haulage.gd")
const Cart := preload("res://sim/systems/oxcarts.gd")
const Crossings := preload("res://sim/systems/crossings.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Animals2 := preload("res://sim/systems/animals.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Combat := preload("res://sim/systems/combat.gd")

const CASES := ["at_once_it_sells_by_the_cartload", "away_from_the_eyes_it_goes_by_the_road", "before_your_eyes_they_hitch_and_drive",
		"no_way_through_they_walk", "a_handful_goes_on_foot", "a_dead_drivers_cart_is_fetched", "a_village_wants_one_and_builds_it",
		"a_carts_hides_are_kept_and_its_reeds_in_season",
		"the_same_after_a_reload"]


var laid := []   # the open ground laid (a made map's own ground is what a save has)


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CASES:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `a` with food for years and `b` with none but coin; a way a cart can take between them; `a` with a cow and
## (`cart`) an oxcart. The player is far off.
func _farmers(cart := true, open_way := true) -> World:
	var w := _world()
	var route: Array = Ways2.foot_route(w.map, _mid(w, a), _mid(w, b))
	if open_way:
		var tiles := []
		laid = tiles
		for p: Vector2i in route:
			for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)]:
				if w.map.in_bounds(p + d) and w.structure_at(p + d) == null:
					tiles.append(p + d)
		_ground(w, tiles, "grass")
	var c8 := Vector2i(8 if _mid(w, a).x > w.map.width / 2 else w.map.width - 9, 8 if _mid(w, a).y > w.map.height / 2 else w.map.height - 9)
	w.pc_entity().pos = Places.free_beside(w, Rect2i(c8, Vector2i.ONE), c8)
	Tiers.update(w, defs)
	_all(w)
	_put(w, a, FOOD, 6000)
	_food_days(w, b, 1.0)
	_put(w, b, Rounds._coin(defs), 2000)
	var home: Rect2i = Places.area(w, a)
	var at := Cart.park_near(w, defs, home.get_center(), 30)
	var cow = Animals2.spawn_at(w, defs, "cow", Places.free_beside(w, Rect2i(at, Vector2i.ONE), at))
	cow.owner = int(w.place_ids[a])
	cow.persistent = true
	cow.hostile = false
	cow.needs["food"] = 100.0
	if cart:
		var s: Dictionary = w.add_structure(defs, "oxcart", at)
		s["owner"] = a
	return w


func _cart(w: World):
	return Haul.of_place(w, a)[0][0]


func _food_of(w: World, pid: String) -> int:
	return Places.count_at(w, defs, Places.area(w, pid), FOOD)


func _problems(w: World) -> String:
	var errs := Array(Invariants.check(w, defs))
	return "" if errs.is_empty() else "invariants: %s" % [errs.slice(0, 3)]


## A round from `a` to `b` with food to sell: its carrier.
func _send(w: World):
	var e = Rounds.carrier(w, defs, a)
	if e != null and e.tier == 3 and not w.skipping:
		Tier3.lift_one(w, defs, e)
	return e if e != null and Rounds._set_out(w, defs, e, a, b, "sell") else null


func _home_again(w: World, had: int, got: int) -> String:
	var s = _cart(w)
	var sold := _food_of(w, b) - got
	print("   %s sold %d of %s to %s; the cart at %s, holding %d kinds" % [a, sold, FOOD, b, Cart.at(s), s.storage.size()])
	if sold * float(defs.get_def("items", FOOD).weight) <= Crossings.handcart_kg(defs) * Rounds.PACK_SHARE:   # (what a round takes on foot)
		return "no more than a handcart's worth sold: %d (%d at home before)" % [sold, had]
	if not Haul.at_home(w, a, s) or not s.storage.is_empty():
		return "the cart isn't home and empty: %s %s" % [Cart.at(s), s.storage]
	if Cart.ox(w, s) != null:
		return "the cow is still in the shafts"
	return _problems(w)


func at_once_it_sells_by_the_cartload() -> String:
	var w := _farmers()
	var had := _food_of(w, a)
	var got := _food_of(w, b)
	Skip.begin(w, defs)
	var e = _send(w)
	if e == null or not Haul.on(e):
		return "no round by oxcart: %s; %.0f kg to carry; by cart %s" % [e.ai.get("round") if e != null else null, Haul.load_kg(w, defs, a), Ways2.cart(w, a, b)]
	Rounds._finish(w, defs, e)
	return _home_again(w, had, got)


func away_from_the_eyes_it_goes_by_the_road() -> String:
	var w := _farmers()
	var had := _food_of(w, a)
	var got := _food_of(w, b)
	var e = _send(w)
	if e == null or not Haul.on(e):
		return "no round by oxcart: %s; tier %s; %.0f kg" % [e.ai.get("round") if e != null else null, e.tier if e != null else -1, Haul.load_kg(w, defs, a)]
	print("   %s sets out: %d tiles of way, %.0f kg aboard" % [e.name, e.ai.round.way.size(), Cart.load_kg(defs, _cart(w))])
	var h := 0
	var drove := 0
	while h < 60 and e.ai.has("round"):
		Rounds.hour_away(w, defs, e)
		if Cart.driving(e):
			drove += 1
			if Cart.bar(w, defs, e.pos) != "":
				return "the cart is somewhere it can't be: %s, %s" % [e.pos, Cart.bar(w, defs, e.pos)]
		w.time += Clock.HOUR
		h += 1
	print("   home after %d hours, %d of them seen at the reins" % [h, drove])
	if e.ai.has("round") or drove == 0:
		return "%s hours on, still out (%s), at the reins %d" % [h, e.ai.get("round"), drove]
	return _home_again(w, had, got)


func before_your_eyes_they_hitch_and_drive() -> String:
	var w := _farmers()
	var had := _food_of(w, a)
	var got := _food_of(w, b)
	var pc = w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(Cart.at(_cart(w)), Vector2i.ONE), Cart.at(_cart(w)))
	for m in Places.members(w, a):
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	Tiers.update(w, defs)
	var e = _send(w)
	if e == null or not Haul.on(e):
		return "no round by oxcart: %s; %.0f kg" % [e.ai.get("round") if e != null else null, Haul.load_kg(w, defs, a)]
	var seen := {}
	var m := 0
	var cow = w.entities[int(e.ai.round.cow)]
	while m < 60 * 40 and e.ai.has("round"):
		Sim.run(w, defs, 60)
		m += 1
		for need in pc.needs:
			pc.needs[need] = 90.0
		var r: Dictionary = e.ai.get("round", {})
		if int(cow.ai.get("led_by", -1)) == int(e.id):
			seen["led"] = true
		if Cart.driving(e):
			if not seen.has("drove"):
				print("   at the reins %d minutes after setting out" % m)
			seen["drove"] = true
			if cow.pos != e.pos:
				return "the cow isn't with the cart: %s, %s" % [cow.pos, e.pos]
			if m % 5 == 0:
				pc.pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE).grow(3), e.pos)   # (walking along with them)
		elif e.pos != null and m % 30 == 0:
			pc.pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE).grow(3), e.pos)
		if "watch" in OS.get_cmdline_user_args() and m % 30 == 0:
			print("   %02d:%02d %s %s %s off %s way %d | %s %s | %s" % [Clock.hour(w.time), w.time / 60 % 60, e.pos, r.get("stage", "home"), "driving" if Cart.driving(e) else "", r.get("off", 0), r.get("way", []).size(), e.ai.get("goal", ""), e.action.type if e.action != null else "", cow.pos])
	print("   home after %.1f hours; %s" % [m / 60.0, seen.keys()])
	if e.ai.has("round"):
		return "still out: %s at %s" % [e.ai.round, e.pos]
	if not seen.has("drove"):
		return "never drove"
	return _home_again(w, had, got)


func no_way_through_they_walk() -> String:
	var w := _farmers()
	var r := _river(w, a, b)
	_ground(w, [r.at], "ford")
	_all(w)
	var e = _send(w)
	if e == null:
		return "no round at all"
	return "a cart sent over a ford" if Haul.on(e) else ""


func a_handful_goes_on_foot() -> String:
	var w := _farmers()
	_food_days(w, a, 24.0)
	_strip(w, a, func(item): return not _is_food(item))
	var e = _send(w)
	return "a cart sent out for %.0f kg" % Haul.load_kg(w, defs, a) if e != null and Haul.on(e) else ""


func a_dead_drivers_cart_is_fetched() -> String:
	var w := _farmers()
	var e = _send(w)
	if e == null or not Haul.on(e):
		return "no round by oxcart"
	Rounds.hour_away(w, defs, e)
	if not Cart.driving(e):
		return "not at the reins after an hour"
	e.alive = false
	Lazy2.l("res://sim/systems/rafts.gd").land(w, defs, e)
	Rounds._finish(w, defs, e)
	var s = _cart(w)
	if Haul.at_home(w, a, s) or s.storage.is_empty() or Cart.ox(w, s) == null:
		return "it should stand on the road, laden: %s %s" % [Cart.at(s), s.storage.size()]
	var had := _food_of(w, a)
	for d in 6:
		Haul.day(w, defs)
		if d < Haul.LEFT_DAYS and Haul.at_home(w, a, _cart(w)):
			return "fetched after %d days" % d
		w.time += Clock.DAY
	s = _cart(w)
	if not Haul.at_home(w, a, s) or not s.storage.is_empty() or _food_of(w, a) <= had:
		return "not fetched home and unloaded: %s %s" % [Cart.at(s), s.storage]
	return ""


const Lazy2 := preload("res://sim/core/lazy.gd")


func a_village_wants_one_and_builds_it() -> String:
	var w := _farmers(false)
	_put(w, a, "thatch", 12)   # (what a village is sure to come by: a season's reeds; the poles it cuts)
	var folk := Places.members(w, a)
	for m in folk:
		Inventory.take(m.inventory, "hide", Inventory.count(m.inventory, "hide"))
	var asks: Array = load("res://sim/systems/pricing.gd")._shortfalls(w, defs, folk[0], "hide").filter(func(r): return r.kind == "build")
	if asks.size() != 1 or int(asks[0].qty) != 2:
		return "it would buy the two hides the cart lacks, of whoever has them: %s" % [asks]
	for n in 2:   # 1.6 (oxcart_hides): not while the stores lack the hides it is harnessed with: nobody can go out and cut one
		if not Haul.want(w, defs, a, Places.area(w, a), folk, 0.5).is_empty():
			return "wanted with %d hides in store: the plan would stand waiting" % n
		_put(w, a, "hide", 1)
	var got := Haul.want(w, defs, a, Places.area(w, a), folk, 0.5)
	if String(got.get("type", "")) != "oxcart":
		return "it isn't wanted: %s, %.0f kg" % [got, Haul.load_kg(w, defs, a)]
	Skip.begin(w, defs)
	for d in 60:
		Chronicle.day(w, defs)
		if not Haul.of_place(w, a).is_empty():
			print("   built on day %d; wanted again: %s" % [d, Haul.want(w, defs, a, Places.area(w, a), folk, 0.5)])
			return _problems(w)
	return "none built in 60 skipped days (plans %s)" % [w.plans.map(func(p): return [p.type, p.pos])]


const Chronicle := preload("res://sim/systems/chronicle.gd")


## 1.6 (oxcart_hides): a village with a cow, no cart, and somewhere to take one keeps two hides by, from the
## maker of boots and the maker of goods to sell too; and it plans none as the reeds run out for the winter.
func a_carts_hides_are_kept_and_its_reeds_in_season() -> String:
	var w := _farmers(false)
	var home := Places.area(w, a)
	var folk := Places.members(w, a)
	_put(w, a, "hide", 2 - Places.count_at(w, defs, home, "hide"))
	var kept: Dictionary = load("res://sim/systems/smithing.gd").kept_for_plans(w, defs, home)
	if int(kept.get("hide", 0)) != 2:
		return "two hides kept for the cart: %s" % kept
	var Tailoring = load("res://sim/systems/tailoring.gd")
	var maker = folk[0]
	maker.skills["crafting"] = 30.0
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)
	var order := {"orders": [[maker.id, "feet", ["hide_boots"]]]}
	var j: Dictionary = Tailoring.job_for(w, defs, maker, order)
	if String(j.get("pid", "")) == "sew_hide_boots":
		return "no boots of the cart's hides: %s" % j
	_put(w, a, "hide", 2)
	j = Tailoring.job_for(w, defs, maker, order)
	if String(j.get("pid", "")) != "sew_hide_boots":
		return "boots of the hides past those: %s" % j
	var sd := int(defs.config.calendar.season_days)
	for st in Places.stores(w, defs, home):
		for x in st.storage.duplicate():
			if String(x.item) == "thatch":
				w.ledger_change("thatch", -int(x.qty))
				st.storage.erase(x)
	if load("res://sim/systems/supply.gd").sources(w, defs, home, "thatch").is_empty():
		return ""   # (no reeds about this village)
	for row in [[2, true], [sd - 3, false]]:
		w.time = (int(defs.config.calendar.seasons.find("autumn")) * sd + int(row[0])) * Clock.DAY + 9 * Clock.HOUR
		if Haul.want(w, defs, a, home, folk, 0.5).is_empty() == bool(row[1]):
			return "autumn day %d, no reeds in store: %s" % [row[0], "wanted" if bool(row[1]) else "not begun"]
	return ""


func the_same_after_a_reload() -> String:
	var w := _farmers()
	var e = _send(w)
	if e == null or not Haul.on(e):
		return "no round by oxcart"
	Rounds.hour_away(w, defs, e)
	if not Cart.driving(e):
		return "not at the reins"
	var w2: World = _reload(w)
	_ground(w2, laid, "grass")
	var e2 = w2.entities[e.id]
	for h in 40:
		for x in [[w, e], [w2, e2]]:
			if x[1].ai.has("round"):
				Rounds.hour_away(x[0], defs, x[1])
			x[0].time += Clock.HOUR
		if e.pos != e2.pos or e.ai.has("round") != e2.ai.has("round"):
			return "hour %d: %s at %s, and after a reload at %s" % [h, e.name, e.pos, e2.pos]
		if not e.ai.has("round"):
			return "" if _food_of(w, b) == _food_of(w2, b) else "sold %d and %d" % [_food_of(w, b), _food_of(w2, b)]
	return "still out"
