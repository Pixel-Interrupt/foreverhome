extends SceneTree
## 0.65: villagers and the handcart (CLAUDE.md "0.65: villagers and the handcart"; systems/carts.gd).
##  1. The player can make one: the Craft row is listed, greyed with the reason, and crafting 8
##     is a mid-game goal (the hours of crafting it takes from nothing are printed).
##  2. A household with a lot to haul wants one (made when one of them can, else bought), one is
##     enough, and the chore board says so; it is made in the bubble, the hourly tier and the day step.
##  3. A villager with a load bigger than two runs takes the household's cart from a store, brings
##     more a trip, and puts it back; not for a small load; never from the player's pack.
##  4. The hourly tier carries a cart's load at its pace; the day step's heavy gathering is quicker
##     with a cart at home; a save mid-haul reloads exactly.
## tests/test_cart065.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_cart065.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Building := preload("res://sim/systems/building.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Work := preload("res://sim/systems/work.gd")
const Trade := preload("res://sim/systems/trade.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-29T00:00:00Z"
const CART := "handcart"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_player_can_make_one", "a_hauling_household_wants_one", "villagers_make_one_in_the_bubble",
			"the_hourly_tier_makes_one", "the_day_step_cuts_poles_and_makes_one", "a_big_haul_takes_the_cart_and_puts_it_back",
			"a_small_load_leaves_the_cart", "never_the_players_cart", "the_hourly_tier_hauls_with_the_cart",
			"the_day_step_hauls_with_the_cart", "a_save_mid_haul_reloads_exactly"]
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
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 400 * Clock.DAY   # (no offers)
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)   # 0.68: this checks the cart's making and use, not who knows how
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _clear(w: World, home: Rect2i, item: String) -> void:
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, item)
		if n > 0:
			Inventory.take(s.storage, item, n)
			w.ledger_change(item, -n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _hut(w: World):
	return Places.store(w, defs, w.pc_entity(), _home(w))


## The homestead provisioned (food, firewood, water: nothing pressing), its stone and carts cleared.
func _provision(w: World) -> void:
	var home := _home(w)
	for it in ["stone", CART, "iron", "hide"]:
		_clear(w, home, it)
	_give(w, _hut(w).storage, "dried_berries", 300)
	_give(w, _hut(w).storage, "firewood", 120)
	_give(w, _hut(w).storage, "water", 30)


## A stone house planned at home at least `apart` tiles from the hut (and from other plans), its
## thatch delivered: what is still to bring is `stone` stone and `poles` poles. Returns the plan.
func _stone_plan(w: World, stone := 30, apart := 9, poles := 0):
	var home := _home(w)
	var hut = _hut(w)
	var hp := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	for y in range(home.position.y, home.end.y - 3):
		for x in range(home.position.x, home.end.x - 3):
			if maxi(absi(x - hp.x), absi(y - hp.y)) < apart:
				continue
			if Building.placement_problem(w, defs, "stone_house", Vector2i(x, y)) != "" or w.plans.any(func(q): return maxi(absi(int(q.pos[0]) - x), absi(int(q.pos[1]) - y)) < 5):
				continue
			if Building.place(w, defs, "stone_house", Vector2i(x, y)) == "":
				var pl = w.plans[-1]
				pl.delivered = {"poles": 12 - poles, "thatch": 12, "stone": 30 - stone}
				for it in pl.delivered:
					w.ledger_change(String(it), int(pl.delivered[it]))   # (delivered: entered once)
				return pl
	return null


func _cleared_plans(w: World) -> void:
	w.plans = []


func _hold(w: World, folk: Array) -> void:
	var pc := w.pc_entity()
	for n in ["food", "water", "warmth", "rest"]:
		if pc.needs.has(n):
			pc.needs[n] = 100.0
	for o in folk:
		if o.alive and o.id != w.pc:
			for nd in ["food", "water", "rest"]:
				if o.needs.has(nd):
					o.needs[nd] = maxf(float(o.needs[nd]), 70.0)


func _carts_in_stores(w: World) -> int:
	return Places.count_at(w, defs, _home(w), CART)


func _carts_carried(w: World, folk: Array) -> int:
	var n := 0
	for o in folk:
		if o.id != w.pc:
			n += Inventory.count(o.inventory, CART)
	return n


func _events(w: World, kind: String, since: int) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _villagers(w: World) -> Array:
	return Places.members(w, "homestead").filter(func(o): return o.id != w.pc)


# --- 1. craftable ---------------------------------------------------------------------------------

func the_player_can_make_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["crafting"] = 0.0
	var row := []
	for o in Work.options(w, defs, pc):
		if String(o[0]) == "make_handcart":
			row = o
	if row.is_empty():
		return "the Craft list has no handcart row"
	if not String(row[1]).contains("crafting 8"):
		return "greyed with the reason: '%s'" % row[1]
	# crafting 8 from nothing, by doing (the player has no leanings)
	var hours := 0.0
	while float(pc.skills.get("crafting", 0.0)) < 8.0 and hours < 1000.0:
		Work.grow_skill(defs, pc, "crafting", 0.25)
		hours += 0.25
	print("  crafting 0 -> 8 by doing: %.1f hours of crafting" % hours)
	if hours < 10.0 or hours > 80.0:
		return "crafting 8 should be a mid-game goal: %.1f hours" % hours
	_give(w, pc.inventory, "poles", 10)
	_give(w, pc.inventory, "hide", 2)
	_give(w, pc.inventory, "iron", 1)
	var why: String = Work.check(w, defs, pc, "make_handcart").why
	if why != "":
		return "at crafting 8 with the makings: '%s'" % why
	# standing at the hut, the poles come off its shelf (ten poles and the rest are more than a back)
	var w2 := _world()
	var pc2 := w2.pc_entity()
	pc2.skills["crafting"] = 8.0
	var hut = _hut(w2)
	pc2.pos = Places.beside(w2, defs, hut, pc2.pos)
	_give(w2, hut.storage, "poles", 10)
	_give(w2, pc2.inventory, "hide", 2)
	_give(w2, pc2.inventory, "iron", 1)
	why = Work.check(w2, defs, pc2, "make_handcart").why
	if why != "":
		return "beside the hut with its poles: '%s'" % why
	return ""


# --- 2. wanting one, making one ---------------------------------------------------------------

func a_hauling_household_wants_one() -> String:
	var w := _world()
	_provision(w)
	_cleared_plans(w)
	var hale = _who(w, "Hale")
	var pri: Dictionary = Priorities.of(w, defs, hale)
	if pri.has("cart"):
		return "nothing to haul: no cart wanted (%s)" % [pri.cart]
	var small = _stone_plan(w, 30)
	if small == null:
		return "room for a stone house at home"
	w.time += Clock.HOUR
	if Priorities.of(w, defs, hale).has("cart"):
		return "60 kg is two runs, not a lot of hauling: no cart wanted"
	for it in small.delivered:
		w.ledger_change(String(it), -int(small.delivered[it]))
	w.plans.erase(small)
	if _stone_plan(w, 30, 9, 12) == null:
		return "room for a stone house at home"
	w.time += Clock.HOUR
	pri = Priorities.of(w, defs, hale)
	if not pri.has("cart") or String(pri.cart.kind) != "buy":
		return "96 kg of stone and poles to bring and nobody who can make one: a cart to buy (%s)" % [pri.get("cart")]
	var words := ""
	for c in ChoreList.wants(w, defs, "homestead"):
		if String(c.k) == "cart":
			words = String(c.text)
	print("  " + words)
	if not words.contains("handcart") or not words.contains("buy"):
		return "the chore board shows the want: '%s'" % words
	if Trade.value(w, defs, hale, CART) <= Trade.base_worth(defs, CART) * 1.2:
		return "a cart is worth more to them while they want one: %.1f against %.1f" % [Trade.value(w, defs, hale, CART), Trade.base_worth(defs, CART)]
	hale.skills["crafting"] = 8.0
	_give(w, _hut(w).storage, "hide", 2)
	_give(w, _hut(w).storage, "iron", 1)
	w.time += Clock.HOUR
	pri = Priorities.of(w, defs, hale)
	if not pri.has("cart") or String(pri.cart.kind) != "make":
		return "Hale at crafting 8 with hides and iron at home (poles from the woods): a cart to make (%s)" % [pri.get("cart")]
	if Carts.job(w, defs, hale, pri).is_empty() or not Carts.job(w, defs, w.pc_entity(), pri).is_empty():
		return "Hale has the job, never the player"
	for c in ChoreList.wants(w, defs, "homestead"):
		if String(c.k) == "cart" and not String(c.text).contains("make"):
			return "the chore board: '%s'" % c.text
	# one is enough
	_give(w, _hut(w).storage, CART, 1)
	w.time += Clock.HOUR
	if Priorities.of(w, defs, hale).has("cart"):
		return "a cart in the store: no want"
	if absf(Trade.value(w, defs, hale, CART) - Trade.base_worth(defs, CART)) > 0.01:
		return "the cart they have is worth its worth: %.1f" % Trade.value(w, defs, hale, CART)
	return _problems(w)


func _making_world() -> World:
	var w := _world()
	_provision(w)
	_cleared_plans(w)
	_stone_plan(w, 30)
	_stone_plan(w, 30)   # (two to build: 120 kg of stone to bring)
	_stone_plan(w, 30)
	_stone_plan(w, 30)   # (0.98: four: supplies no longer go back and forth, so two were brought before a cart was worth making)
	var hale = _who(w, "Hale")
	hale.skills["crafting"] = 8.0
	_clear(w, _home(w), "poles")
	_give(w, _hut(w).storage, "poles", 10)
	_give(w, _hut(w).storage, "hide", 2)
	_give(w, _hut(w).storage, "iron", 1)
	return w


func villagers_make_one_in_the_bubble() -> String:
	var w := _making_world()
	var folk := _villagers(w)
	var t0 := w.time
	for h in 48:
		Sim.run(w, defs, Clock.HOUR)
		_hold(w, folk)
		if _events(w, "made", t0).any(func(ev): return String(ev.data.get("process", "")) == "make_handcart") and _carts_in_stores(w) + _carts_carried(w, folk) >= 1:
			break
	var made := _events(w, "made", t0).filter(func(ev): return String(ev.data.get("process", "")) == "make_handcart")
	if made.is_empty():
		return "two days and no cart made: %s (want %s)" % [folk.map(func(o): return "%s %s" % [o.name, o.ai.get("goal", "")]), Priorities.of(w, defs, folk[0]).get("cart")]
	if int(made[0].who[0]) == w.pc:
		return "never the player's hands"
	print("  made by %s at hour %d" % [w.entities[int(made[0].who[0])].name, (int(made[0].t) - t0) / Clock.HOUR])
	if Inventory.count(Places.stock(w, defs, _home(w)), "hide") != 0 or Inventory.count(Places.stock(w, defs, _home(w)), "iron") != 0:
		return "the makings used"
	# it goes into a store at home (a made cart isn't the maker's to keep)
	for h in 6:
		if _carts_in_stores(w) == 1:
			break
		Sim.run(w, defs, Clock.HOUR)
		_hold(w, folk)
	if _carts_in_stores(w) + _carts_carried(w, folk) != 1:
		return "one cart: %d in store, %d carried" % [_carts_in_stores(w), _carts_carried(w, folk)]
	w.time += Clock.HOUR
	if Priorities.of(w, defs, folk[0]).has("cart"):
		return "made: no want"
	return _problems(w)


func the_hourly_tier_makes_one() -> String:
	var w := _making_world()
	var hale = _who(w, "Hale")
	var j := Carts.job(w, defs, hale, Priorities.of(w, defs, hale))
	if j.is_empty() or String(j.gather) != "":
		return "Hale has the job, the makings at home: %s" % [j]
	var t0 := w.time
	for h in 12:
		Carts.act_away(w, defs, hale, j)
		w.time += Clock.HOUR
		if _carts_in_stores(w) > 0:
			break
	if _carts_in_stores(w) != 1 or Inventory.count(hale.inventory, CART) != 0:
		return "an hour at a time, the cart made and put in a store (%d in store)" % _carts_in_stores(w)
	print("  made in %d hours away" % ((w.time - t0) / Clock.HOUR))
	# and the hourly step chooses it itself
	var w2 := _making_world()
	var h2 = _who(w2, "Hale")
	h2.tier = 2
	var goals := []
	var t2 = _who(w2, "Tamsin")
	for h in 30:
		t2.ai["goal"] = "supply_plan"   # (a housemate at the plan's materials: the next hand makes the cart)
		Tiers.step(w2, defs, h2)
		goals.append(String(h2.ai.get("goal", "")))
		if goals[-1] == Carts.GOAL:
			break
		w2.time += Clock.HOUR
	if not Carts.GOAL in goals:
		return "the hourly tier never chose it: %s" % [goals]
	return _problems(w)


func the_day_step_cuts_poles_and_makes_one() -> String:
	var w := _making_world()
	_clear(w, _home(w), "poles")   # (the poles to cut first)
	var hale = _who(w, "Hale")
	var home := _home(w)
	var place: Dictionary = {}
	for p in w.map.places:
		if String(p.id) == "homestead":
			place = p
	var supply: Dictionary = Chronicle._supply_for(w, defs, place)
	var store = _hut(w)
	var slots: int = int(defs.get_def("structures", store.type).storage.slots)
	var days := 0
	var used := []
	for d in 4:
		var taken := {}
		used.append(snappedf(Carts.member_day(w, defs, hale, home, 9.0, supply, taken, slots, store.storage), 0.1))
		days += 1
		if _carts_in_stores(w) > 0:
			break
		w.time += Clock.DAY
	print("  hours a day: %s" % [used])
	if _carts_in_stores(w) != 1:
		return "in %d days the poles cut and the cart made: %d in store, poles %d" % [days, _carts_in_stores(w), Places.count_at(w, defs, home, "poles")]
	return _problems(w)


# --- 3. using it ----------------------------------------------------------------------------------

## The homestead with a stone house's 30 stone in the hut, and with or without a cart in it.
func _haul_world(cart: bool, stone := 30) -> World:
	var w := _world()
	_provision(w)
	_cleared_plans(w)
	_give(w, _hut(w).storage, "stone", stone)
	if cart:
		_give(w, _hut(w).storage, CART, 1)
	return w


## Run the bubble until the plan has its stone (or `hours`): [stone deliveries by villagers, hours].
func _haul(w: World, pl: Dictionary, hours := 30) -> Array:
	var folk := _villagers(w)
	var t0 := w.time
	var h := 0
	while h < hours and not Building.missing(defs, pl).is_empty():
		Sim.run(w, defs, Clock.HOUR)
		_hold(w, folk)
		h += 1
	var trips := []
	for ev in _events(w, "delivered", t0):
		if int(ev.who[0]) != w.pc and int(ev.data.get("plan", -1)) == int(pl.id) and int(ev.data.get("items", {}).get("stone", 0)) > 0:
			trips.append(int(ev.data.items.stone))
	return [trips, h]


func a_big_haul_takes_the_cart_and_puts_it_back() -> String:
	var wa := _haul_world(false)
	var pa = _stone_plan(wa, 30)
	var wb := _haul_world(true)
	var pb = _stone_plan(wb, 30)
	if pa == null or pb == null:
		return "room for the plan"
	var h := Carts.haul(wb, defs, _who(wb, "Hale"), {"name": "supply_plan", "plan": int(pb.id), "item": "stone"})
	print("  the haul: %.0f kg, a run %.0f kg" % [h[0], h[1]])
	if not Carts.worth(h):
		return "60 kg of stone is worth the cart: %s" % [h]
	var t0 := wb.time
	var a := _haul(wa, pa)
	var b := _haul(wb, pb)
	print("  by hand: %d trips %s in %d h; with the cart: %d trips %s in %d h" % [a[0].size(), a[0], a[1], b[0].size(), b[0], b[1]])
	if not Building.missing(defs, pa).has("stone") and not Building.missing(defs, pb).has("stone"):
		pass
	else:
		return "both brought the stone (by hand %s, cart %s)" % [Building.missing(defs, pa), Building.missing(defs, pb)]
	var taken := _events(wb, "cart_taken", t0)
	if taken.is_empty():
		return "nobody took the cart for 60 kg of stone"
	if b[0].size() >= a[0].size() or b[0].max() <= a[0].max():
		return "the cart brings more a trip, in fewer trips: by hand %s, cart %s" % [a[0], b[0]]
	# put back when done
	var folk := _villagers(wb)
	for i in 8:
		if _carts_in_stores(wb) == 1:
			break
		Sim.run(wb, defs, Clock.HOUR)
		_hold(wb, folk)
	if _carts_in_stores(wb) != 1 or _carts_carried(wb, folk) != 0:
		return "the cart back in a store at home: %d in store, %d carried (%s)" % [_carts_in_stores(wb), _carts_carried(wb, folk), folk.map(func(o): return "%s %s %s" % [o.name, o.ai.get("goal", ""), o.ai.get("cart")])]
	var p := _problems(wa)
	return p if p != "" else _problems(wb)


func a_small_load_leaves_the_cart() -> String:
	var w := _haul_world(true, 3)
	var pl = _stone_plan(w, 3)
	if pl == null:
		return "room for the plan"
	var hale = _who(w, "Hale")
	var g := {"name": "supply_plan", "plan": int(pl.id), "item": "stone"}
	if Carts.worth(Carts.haul(w, defs, hale, g)):
		return "6 kg of stone isn't worth the cart"
	hale.pos = Places.beside(w, defs, _hut(w), hale.pos)
	if Carts.fetch_step(w, defs, hale, g) or Inventory.count(hale.inventory, CART) != 0:
		return "beside the cart, a small load leaves it"
	var t0 := w.time
	var got := _haul(w, pl, 12)
	if Building.missing(defs, pl).has("stone"):
		return "the three stone brought by hand"
	if not _events(w, "cart_taken", t0).is_empty() or _carts_in_stores(w) != 1:
		return "the cart taken for three stone"
	print("  trips %s" % [got[0]])
	return _problems(w)


func never_the_players_cart() -> String:
	var w := _haul_world(false)
	var pl = _stone_plan(w, 30)
	var pc := w.pc_entity()
	_give(w, pc.inventory, CART, 1)
	var t0 := w.time
	_haul(w, pl, 12)
	if Inventory.count(pc.inventory, CART) != 1 or not _events(w, "cart_taken", t0).is_empty():
		return "the player's cart stays in their pack"
	if not Priorities.of(w, defs, _who(w, "Hale")).has("cart") and Building.missing(defs, pl).has("stone"):
		return "the player's cart isn't the household's"
	# left in a store at home, it is the household's
	var w2 := _haul_world(false)
	var pl2 = _stone_plan(w2, 30)
	var pc2 := w2.pc_entity()
	var hut = _hut(w2)
	pc2.pos = Places.beside(w2, defs, hut, pc2.pos)
	_give(w2, pc2.inventory, CART, 1)
	if Commands.apply(w2, defs, {"type": "store", "who": w2.pc, "item": CART, "qty": 1, "at": int(hut.id)}) != "":
		return "the player stores the cart"
	var t1 := w2.time
	_haul(w2, pl2, 20)
	if _events(w2, "cart_taken", t1).is_empty():
		return "the cart the player left in the hut is the household's to use"
	var p := _problems(w)
	return p if p != "" else _problems(w2)


# --- 4. the hourly tier, the day step, a reload --------------------------------------------------

func the_hourly_tier_hauls_with_the_cart() -> String:
	var got := []
	for cart in [false, true]:
		var w := _haul_world(cart)
		var pl = _stone_plan(w, 30)
		var hale = _who(w, "Hale")
		var g := {"name": "supply_plan", "plan": int(pl.id), "item": "stone"}
		Carts.hour(w, defs, hale, g)
		if Inventory.count(hale.inventory, CART) != (1 if cart else 0):
			return "the hour takes the cart for 60 kg (cart %s, carried %d)" % [cart, Inventory.count(hale.inventory, CART)]
		Tiers._supply_hour(w, defs, hale, int(pl.id), "stone", _home(w))
		got.append(int(pl.delivered.get("stone", 0)))
		if cart:
			# the rest no longer worth it, off the haul: back in the store at the next hour
			Carts.hour(w, defs, hale, {"name": "idle"})
			if Inventory.count(hale.inventory, CART) != 0 or _carts_in_stores(w) != 1:
				return "the cart back in the store after the haul (left %s)" % [Building.missing(defs, pl)]
	print("  an hour's stone: by hand %d, with the cart %d" % [got[0], got[1]])
	if got[1] <= got[0] or got[1] >= 30:
		return "a cart's load at its pace: more than a back, less than all of it (%s)" % [got]
	# an hour's firewood pushing a cart: fewer runs home
	var rounds := []
	for cart in [false, true]:
		var w := _world()
		var hale = _who(w, "Hale")
		if cart:
			_give(w, hale.inventory, CART, 1)
			hale.ai[Carts.KEY] = {"g": "stock_firewood", "p": -1, "i": "firewood", "s": 0, "t": w.time}
		var t0 := w.time
		for h in 8:
			var spot := AI._nearest_tag_spot(w, defs, hale.pos, "forest", "chop_firewood")
			Tiers._work_hour(w, defs, hale, "chop_firewood", spot)
			Tiers._deposit(w, defs, hale, _home(w))   # (the hour's wood home, as the hourly tier's own arm)
			w.time += Clock.HOUR
		rounds.append(_events(w, "made", t0).filter(func(ev): return String(ev.data.get("process", "")) == "chop_firewood").size())
	print("  eight hours' chopping: by hand %d rounds, with the cart %d" % rounds)
	if rounds[1] <= rounds[0]:
		return "the cart's firewood hours go further: %s" % [rounds]
	return ""


func the_day_step_hauls_with_the_cart() -> String:
	var got := []
	for cart in [false, true]:
		var w := _world()
		var hale = _who(w, "Hale")
		var home := _home(w)
		_clear(w, home, "firewood")
		if cart:
			_give(w, _hut(w).storage, CART, 1)
		var place: Dictionary = {}
		for p in w.map.places:
			if String(p.id) == "homestead":
				place = p
		var store = _hut(w)
		var used: float = Chronicle._work(w, defs, hale, "chop_firewood", 8.0, store.storage, 40, Chronicle._supply_for(w, defs, place), {}, home)
		got.append([Places.count_at(w, defs, home, "firewood"), snappedf(used, 0.01)])
		if cart and Carts.day_mult(w, defs, hale, defs.get_def("processes", "chop_firewood")) != Carts.DAY_MULT:
			return "a cart at home: the heavy work's hours x%.2f" % Carts.DAY_MULT
		if Carts.day_mult(w, defs, hale, defs.get_def("processes", "forage_berries")) != 1.0:
			return "berries aren't a haul"
	print("  a day's 8 h of firewood: by hand %s, with the cart %s" % got)
	if int(got[1][0]) <= int(got[0][0]):
		return "more firewood brought in a day with a cart at home: %s" % [got]
	# a cart left in a pack goes back at the day's work
	var w2 := _world()
	var t = _who(w2, "Tamsin")
	_give(w2, t.inventory, CART, 1)
	Carts.day_return(w2, defs, t, _home(w2))
	if Inventory.count(t.inventory, CART) != 0 or _carts_in_stores(w2) != 1:
		return "the day step puts a pushed cart back"
	return _problems(w2)


func _reload(w):
	var r: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x"))), defs)
	if r.world != null:
		r.world._defs = defs
		r.world.checks = true
	return r.world


func _form(w) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "x")
	d.erase("saved_at")
	d.erase("saved_at_utc")   # 0.83: the wall clock, not the world (a second's tick made it flaky)
	return JSON.stringify(d)


func a_save_mid_haul_reloads_exactly() -> String:
	var w := _haul_world(true)
	var pl = _stone_plan(w, 30)
	var folk := _villagers(w)
	var t0 := w.time
	for i in 24:
		Sim.run(w, defs, 10 * Clock.MINUTE)
		_hold(w, folk)
		if _carts_carried(w, folk) > 0:
			break
	if _carts_carried(w, folk) == 0:
		return "nobody took the cart (%s)" % [_events(w, "cart_taken", t0)]
	Sim.run(w, defs, 10 * Clock.MINUTE)
	var r = _reload(w)
	if r == null:
		return "didn't load"
	if _form(r) != _form(w):
		return "the reloaded world's save form differs at once"
	var rfolk := Places.members(r, "homestead").filter(func(o): return o.id != r.pc)
	for i in 6:
		Sim.run(w, defs, Clock.HOUR)
		_hold(w, folk)
		Sim.run(r, defs, Clock.HOUR)
		_hold(r, rfolk)
	if _form(r) != _form(w):
		return "six hours on, the reloaded world went another way (stone left %s against %s)" % [Building.missing(defs, pl), Building.missing(defs, Building.get_plan(r, int(pl.id)))]
	return _problems(w)
