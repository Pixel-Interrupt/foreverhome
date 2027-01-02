extends "res://tools/check_ways150.gd"
## 1.5 (docs/ASKS.md oxcart; docs/FARMING_150_PLAN.md piece 1): systems/oxcarts.gd. A cart that a cow
## pulls and a person drives over land: what stops it, what it holds, what the cow eats and gives.
## tests/test_oxcart150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_oxcart150.gd [-- <name> ...]

const Cart := preload("res://sim/systems/oxcarts.gd")
const Rafts2 := preload("res://sim/systems/rafts.gd")
const Livestock2 := preload("res://sim/systems/livestock.gd")
const Movement2 := preload("res://sim/systems/movement.gd")
const Animals2 := preload("res://sim/systems/animals.gd")
const Sim2 := preload("res://sim/sim.gd")

const CART_NAMES := ["hitched_boarded_and_driven", "a_rider_gets_off_on_their_own", "what_stops_it", "a_road_is_quicker", "the_hold_bears_so_much_and_slows_it",
		"no_milk_on_a_day_she_pulls", "she_eats_what_the_cart_carries", "she_eats_on_the_move", "dealt_out_of_at_market", "it_saves_and_loads", "somebody_elses_is_stolen",
		"one_in_the_shafts_is_never_loose", "one_lost_from_the_shafts_comes_back", "a_store_by_the_cart_is_the_store", "anywhere_beside_the_cart_as_drawn_is_beside_it", "a_stall_sells_out_of_the_cart"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CART_NAMES:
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


## A new world, the player on a stretch of open grass by home, a cart beside them and a grown cow of
## theirs by it: {w, pc, cart, cow, at}. The grass runs 12 tiles east of `at`.
func _yard() -> Dictionary:
	var w := _world_of(3)
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	var at := Vector2i(-1, -1)
	for r in range(2, 40):
		for y in range(home.position.y - r, home.end.y + r):
			for x in range(home.position.x - r, home.end.x + r):
				if at.x >= 0:
					continue
				var ok := true
				for dx in range(-1, 13):
					for dy in range(-2, 3):
						var p := Vector2i(x + dx, y + dy)
						ok = ok and w.map.in_bounds(p) and w.map.ground_walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null
				if ok:
					at = Vector2i(x, y)
		if at.x >= 0:
			break
	var tiles := []
	for dx in range(-1, 13):
		for dy in range(-2, 3):
			tiles.append(at + Vector2i(dx, dy))
	_ground(w, tiles, "grass")
	pc.pos = at
	var s: Dictionary = w.add_structure(defs, "oxcart", at + Vector2i(1, 0))
	s["owner"] = Rafts2.home_of(w, pc)
	return {"w": w, "pc": pc, "cart": s, "cow": _cow(w, Places.home_id(w, pc), at + Vector2i(1, 1)), "at": at}


func _cow(w: World, place: String, p: Vector2i):
	var a = Animals2.spawn_at(w, defs, "cow", p)
	a.owner = int(w.place_ids[place])
	a.persistent = true
	a.hostile = false
	a.name = "Cow"
	a.needs["food"] = 100.0
	a.tier = 1
	return a


func _drive(w: World, dir: Vector2i, n: int) -> String:
	for i in n:
		var why: String = Commands.apply(w, defs, {"type": "walk_dir", "dx": dir.x, "dy": dir.y})
		if why != "":
			return why
		var from: Vector2i = w.pc_entity().pos
		for t in 200:
			Sim2.step(w, defs)
			if w.pc_entity().pos != from:
				break
		if w.pc_entity().pos == from:
			return "never got to the next tile: %s" % str(w.pc_entity().action)
	return ""


func hitched_boarded_and_driven() -> String:
	var y := _yard()
	var w: World = y.w
	var id := int(y.cart.id)
	if Commands.apply(w, defs, {"type": "board", "raft": id}) == "":
		return "boarded with no cow to pull it"
	var why: String = Commands.apply(w, defs, {"type": "hitch", "cart": id})
	if why != "":
		return "hitching: " + why
	why = Commands.apply(w, defs, {"type": "board", "raft": id})
	if why != "":
		return "boarding: " + why
	why = _drive(w, Vector2i(1, 0), 5)
	if why != "":
		return "driving: " + why
	if y.pc.pos != y.at + Vector2i(6, 0) or y.cow.pos != y.pc.pos:
		return "the driver at %s and the cow at %s, not both at %s" % [y.pc.pos, y.cow.pos, y.at + Vector2i(6, 0)]
	why = Commands.apply(w, defs, {"type": "leave_raft"})
	if why != "":
		return "stepping off: " + why
	var s = w.structure_at(y.pc.pos)
	if s == null or int(s.id) != id or Cart.ox(w, s) != y.cow:
		return "the cart isn't left where it stopped with the cow in it"
	why = Commands.apply(w, defs, {"type": "unhitch", "cart": id})
	if why != "" or y.cow.ai.has("hitched") or int(y.cow.ai.get("led_by", -1)) != y.pc.id:
		return "unhitched (%s), she isn't on a rope: %s" % [why, y.cow.ai]
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "\n".join(bad)


## 1.7 (riders_get_off): one of the household asked up rides along a good while, then steps down by themselves beside it.
func a_rider_gets_off_on_their_own() -> String:
	var y := _yard()
	var w: World = y.w
	var id := int(y.cart.id)
	var mate = null
	for e in w.living_people():
		if e.id != y.pc.id and e.kind == "person" and Places.home_id(w, e) == Places.home_id(w, y.pc):
			mate = e
	if mate == null:
		return "(a housemate)"
	Commands.apply(w, defs, {"type": "hitch", "cart": id})
	if Commands.apply(w, defs, {"type": "board", "raft": id}) != "":
		return "boarding"
	mate.pos = y.pc.pos + Vector2i(0, 1)
	mate.tier = 1
	mate.action = null
	load("res://sim/systems/social.gd").shift(w, mate.id, y.pc.id, 50.0)
	var why: String = Commands.apply(w, defs, {"type": "take_aboard", "of": mate.id})
	if why != "":
		return "asked up: " + why
	for h in 2:
		for k in ["food", "water", "rest"]:
			mate.needs[k] = 90.0
			y.pc.needs[k] = 90.0
		Sim2.run(w, defs, 3600)
	if not Rafts2.aboard(mate):
		return "asked up, they should ride along a while"
	w.time += Rafts2.RIDE_ALONG
	for k in ["food", "water", "rest"]:
		mate.needs[k] = 90.0
	Sim2.run(w, defs, 120)
	if Rafts2.aboard(mate) or mate.ai.has("rides"):
		return "long enough on it, and still aboard"
	if mate.pos == y.pc.pos or not w.map.walkable(mate.pos):
		return "down at %s, the cart at %s" % [mate.pos, y.pc.pos]
	return "" if Rafts2.at_helm(y.pc) else "the driver drives on"


func what_stops_it() -> String:
	var y := _yard()
	var w: World = y.w
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
	var on: Vector2i = y.pc.pos + Vector2i(1, 0)
	for g in ["forest", "ford", "stream", "rock", "rubble", "reeds"]:
		_ground(w, [on], g)
		var why: String = Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
		print("  %s: %s" % [g, why])
		if why == "":
			return "it went onto %s" % g
	_ground(w, [on], "stream")
	w.add_structure(defs, "timber_bridge", on)["axis"] = "x"
	w.index_structures(defs)
	var got := _drive(w, Vector2i(1, 0), 1)
	if got != "":
		return "a bridge doesn't bear it: " + got
	if Commands.apply(w, defs, {"type": "leave_raft"}) == "":
		return "it was left standing on the bridge"
	got = _drive(w, Vector2i(1, 0), 1)
	if got != "":
		return "off the bridge: " + got
	return "" if Commands.apply(w, defs, {"type": "leave_raft"}) == "" else "it can't be left on open ground"


func a_road_is_quicker() -> String:
	var y := _yard()
	var w: World = y.w
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
	var p: Vector2i = y.pc.pos + Vector2i(1, 0)
	var grass: int = Cart.step_seconds(w, defs, y.pc, p)
	_ground(w, [p], "path")
	var road: int = Cart.step_seconds(w, defs, y.pc, p)
	var walk: int = int(defs.config.clock.tile_walk_seconds)
	print("  a tile: grass %d s, a road %d s; on foot over open ground %d s" % [grass, road, walk])
	return "" if road * 2 == grass and road == walk else "a road isn't half the time of open ground"



func the_hold_bears_so_much_and_slows_it() -> String:
	var y := _yard()
	var w: World = y.w
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	var empty: float = Cart.slow(w, defs, y.cart)
	var each := float(defs.get_def("items", "stone").weight)
	var all := 0
	for i in 400:
		_give(w, y.pc, "stone", 5)
		if Commands.apply(w, defs, {"type": "store", "item": "stone", "qty": 5, "at": int(y.cart.id)}) != "":
			break
	all = Inventory.count(y.cart.storage, "stone")
	var full: float = Cart.slow(w, defs, y.cart)
	print("  it bears %d stone (%.0f kg); a step takes x%.2f empty, x%.2f full" % [all, all * each, empty, full])
	if all != int(600.0 / each):
		return "it holds %d stone, not %d" % [all, int(600.0 / each)]
	return "" if is_equal_approx(empty, 1.0) and full > 1.45 else "a full load doesn't slow it"


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func no_milk_on_a_day_she_pulls() -> String:
	var y := _yard()
	var w: World = y.w
	if not Livestock2.yield_ready(w, defs, y.cow):
		return "she had no milk to begin with"
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	if Livestock2.yield_ready(w, defs, y.cow):
		return "she is milked in the shafts"
	Commands.apply(w, defs, {"type": "unhitch", "cart": int(y.cart.id)})
	if not Livestock2.yield_ready(w, defs, y.cow):
		return "hitched and let go without pulling, she gives none"
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
	_drive(w, Vector2i(1, 0), 1)
	Commands.apply(w, defs, {"type": "leave_raft"})
	Commands.apply(w, defs, {"type": "unhitch", "cart": int(y.cart.id)})
	return "she gives milk on a day she pulled" if Livestock2.yield_ready(w, defs, y.cow) else ""


func she_eats_what_the_cart_carries() -> String:
	var y := _yard()
	var w: World = y.w
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	w.time = int(defs.config.calendar.season_days) * 3 * Clock.DAY + 12 * Clock.HOUR   # winter: no grass
	var far := Vector2i(-1, -1)
	for yy in range(4, w.map.height, 7):
		for x in range(4, w.map.width, 7):
			var p := Vector2i(x, yy)
			if far.x < 0 and Cart.parkable(w, defs, p) and w.map.place_at(p).is_empty() and Vector2(p).distance_to(y.at) > 80.0:
				far = p
	y.cart.pos = [far.x, far.y]
	w.index_structures(defs)
	Cart.keep(w, y.cow)
	y.cow.needs["food"] = 0.0
	Livestock2._feed_itself(w, defs, y.cow)
	if not Livestock2.hungry(y.cow):
		return "far from home with nothing in the cart, she was fed"
	var slow: float = Cart.slow(w, defs, y.cart)
	Inventory.add(y.cart.storage, "hay", 20)
	w.ledger_change("hay", 20)
	y.cow.ai.erase("sought")
	Livestock2._feed_itself(w, defs, y.cow)
	print("  hungry she pulls at x%.1f the time; %d of 20 hay left" % [slow, Inventory.count(y.cart.storage, "hay")])
	if Livestock2.hungry(y.cow) or Inventory.count(y.cart.storage, "hay") >= 20:
		return "she didn't eat the hay in the cart"
	return "" if slow >= 2.0 else "a hungry cow pulls as well as a fed one"


## 1.5.4 (the designer: "does the cow eat directly from the cart store?"): hungry on the road in winter, she eats the
## hay in the hold as she goes, and leaves the barley.
func she_eats_on_the_move() -> String:
	var y := _yard()
	var w: World = y.w
	w.time = int(defs.config.calendar.season_days) * 3 * Clock.DAY + 12 * Clock.HOUR
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	Inventory.add(y.cart.storage, "barley", 20)
	w.ledger_change("barley", 20)
	Inventory.add(y.cart.storage, "hay", 20)
	w.ledger_change("hay", 20)
	var why: String = Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
	if why != "":
		return why
	y.cow.needs["food"] = 45.0
	why = _drive(w, Vector2i(1, 0), 8)
	if why != "":
		return why
	var hold: Array = y.pc.ai.raft.storage
	if Livestock2.hungry(y.cow) or Inventory.count(hold, "hay") >= 20:
		return "eight tiles on she is at %.0f with %d of 20 hay left" % [float(y.cow.needs.food), Inventory.count(hold, "hay")]
	return "" if Inventory.count(hold, "barley") == 20 else "she ate the barley"


func dealt_out_of_at_market() -> String:
	var y := _yard()
	var w: World = y.w
	var who = null
	for m in w.living_people():
		if who == null and m.id != y.pc.id and m.kind == "person" and Places.home_id(w, m) != Places.home_id(w, y.pc) and Places.home_id(w, m) != "" and m.pos != null:
			who = m
	who.pos = y.at + Vector2i(0, 1)
	who.tier = 1
	Social.shift(w, who.id, y.pc.id, 60.0)
	y.pc.inventory.clear()
	w.ledger.clear()
	for k in Invariants.count_items(w):
		w.ledger[k] = Invariants.count_items(w)[k]
	Inventory.add(y.cart.storage, "barley", 300)
	w.ledger_change("barley", 300)
	Inventory.add(who.inventory, "coin", 2)
	w.ledger_change("coin", 2)
	var kg: float = Inventory.weight(defs, y.pc.inventory)
	var why: String = Commands.apply(w, defs, {"type": "trade", "of": who.id, "give": {"barley": 40}, "take": {"coin": 1}})
	print("  40 barley from the cart for a coin: %s %s" % [why, w.events[-1].data])
	if why != "":
		return why
	if Inventory.count(y.cart.storage, "barley") != 260 or Inventory.count(y.pc.inventory, "coin") != 1:
		return "%d barley left in the cart and %d coin in the pack" % [Inventory.count(y.cart.storage, "barley"), Inventory.count(y.pc.inventory, "coin")]
	if not Inventory.extra.is_empty() or Inventory.count(y.pc.inventory, "barley") != 0 or kg > 1.0:
		return "the rest wasn't put back in the cart"
	var before := str(y.pc.inventory) + str(y.cart.storage)
	var o: Dictionary = Cart.peek(w, defs, y.pc)
	if Inventory.count(y.pc.inventory, "barley") != 260:
		return "the sheet doesn't show the hold's barley"
	Cart.unpeek(y.pc, o)
	if str(y.pc.inventory) + str(y.cart.storage) != before:
		return "looking changed the pack or the hold"
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "\n".join(bad)


func it_saves_and_loads() -> String:
	var y := _yard()
	var w: World = y.w
	Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
	Inventory.add(y.cart.storage, "barley", 30)
	w.ledger_change("barley", 30)
	for ridden in [false, true]:
		if ridden:
			Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
			_drive(w, Vector2i(1, 0), 2)
		var text := Codec.to_json(Codec.to_dict(w, defs, "t"))
		var back: World = Codec.from_dict(JSON.parse_string(text), defs).world
		var cow = back.entities[y.cow.id]
		var c: Array = Cart.cart_of(back, cow)
		if c.is_empty() or c[1] != cow.pos or (c[2] != null) != ridden or Inventory.count(c[0].storage, "barley") != 30:
			return "%s, it came back as %s" % ["driven" if ridden else "standing", c]
		var again := Codec.to_json(Codec.to_dict(back, defs, "t"))
		if _undated(again) != _undated(text):
			var a: PackedStringArray = _undated(again).split(",")
			var b: PackedStringArray = _undated(text).split(",")
			var at := 0
			while at < mini(a.size(), b.size()) and a[at] == b[at]:
				at += 1
			return "%s, saved again it isn't the same: %s / %s" % ["driven" if ridden else "standing", ",".join(b.slice(maxi(0, at - 4), at + 4)), ",".join(a.slice(maxi(0, at - 4), at + 4))]
	return ""


func somebody_elses_is_stolen() -> String:
	var y := _yard()
	var w: World = y.w
	var other := ""
	for p in w.map.places:
		if other == "" and String(p.id) != Places.home_id(w, y.pc) and not Raids.members(w, String(p.id)).is_empty():
			other = String(p.id)
	y.cart["owner"] = other
	y.cow.owner = int(w.place_ids[other])
	Cart.hitch_now(w, y.cart, y.cow)
	Inventory.add(y.cart.storage, "barley", 30)
	w.ledger_change("barley", 30)
	if Commands.apply(w, defs, {"type": "take", "item": "barley", "qty": 5, "at": int(y.cart.id)}) == "":
		return "its load was taken without stealing"
	if Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)}) == "":
		return "it was driven off without stealing"
	var why: String = Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id), "steal": true})
	if why != "":
		return "stealing it: " + why
	return "" if int(y.cow.owner) == int(w.place_ids[Places.home_id(w, y.pc)]) else "the cow in the shafts is still theirs"


## 1.5.4 (harnessed_strays; the designer: "my cow is gone overnight, no notifications"): a cart left standing far
## from home, forty nights: the cow in its shafts is there every morning; let out of them there, she is lost.
func one_in_the_shafts_is_never_loose() -> String:
	var y := _far_yard()
	var w: World = y.w
	Cart.hitch_now(w, y.cart, y.cow)
	y.pc.pos = Places.home_area(w, y.pc).get_center()   # (1.6: a beast beside its keeper doesn't stray, so they're home)
	for i in 40:
		Livestock2.day_change(w, defs)
		if not w.entities.has(y.cow.id):
			return "lost out of the shafts on night %d" % (i + 1)
	Cart.free_ox(w, y.cart)
	y.cow.pos = y.at
	for i in 40:
		Livestock2.day_change(w, defs)
		if not w.entities.has(y.cow.id) or Livestock2.place_of(w, y.cow) == "":   # (1.6, stray_walks_off: it goes wild, and is nobody's)
			return ""
	return "a loose cow there is never lost, so the forty nights prove nothing"


## The yard with the cart, the cow, and the player well outside home and its outskirts.
func _far_yard() -> Dictionary:
	var y := _yard()
	var w: World = y.w
	var home: Rect2i = Places.home_area(w, y.pc)
	for x in range(5, w.map.width - 5):
		for yy in range(5, w.map.height - 5):
			var p := Vector2i(x, yy)
			if not Places.on_outskirts(w, home.grow(30), p) and String(w.map.place_at(p).get("id", "")) == "" and Cart.parkable(w, defs, p) and Cart.parkable(w, defs, p + Vector2i(1, 0)):
				y.at = p
				y.pc.pos = p
				y.cart["pos"] = [p.x + 1, p.y]
				w.index_structures(defs)
				y.cow.pos = p + Vector2i(1, 0)
				return y
	return y


func one_lost_from_the_shafts_comes_back() -> String:
	for ridden in [false, true]:
		var y := _far_yard()
		var w: World = y.w
		var why: String = Commands.apply(w, defs, {"type": "hitch", "cart": int(y.cart.id)})
		if why != "":
			return why
		if ridden:
			Commands.apply(w, defs, {"type": "board", "raft": int(y.cart.id)})
		var was: int = y.cow.id
		w.record("strayed", [was], {"animal": y.cow.animal, "place": Livestock2.place_of(w, y.cow)}, true)   # as 1.5.3 lost her: gone from the world
		load("res://sim/systems/animals.gd").remove(w, y.cow)
		var cows: int = Livestock2.owned(w, Places.home_id(w, y.pc)).size()
		var back: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		var kept: Array = Livestock2.owned(back, Places.home_id(back, back.pc_entity())).filter(func(a): return a.ai.has("hitched"))
		if back.entities.has(was) or kept.size() != 1:
			return "%d in the shafts after loading" % kept.size()
		var c: Array = Cart.cart_of(back, kept[0])
		if c.is_empty() or int(c[0].id) != int(y.cart.id) or Cart.ox(back, c[0]) != kept[0] or kept[0].pos != c[1] or (c[2] != null) != ridden:
			return "she isn't in her own cart's shafts: %s" % [c]
		var twice: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(back, defs, "t"))), defs).world
		if Livestock2.owned(twice, Places.home_id(twice, twice.pc_entity())).size() != cows + 1:
			return "loaded again, there are more"
		var bad := Invariants.check(back, defs)
		if not bad.is_empty():
			return "\n".join(bad)
	return ""


## 1.5.4 (cart_tab): parked by a storehouse, the store beside you is the storehouse, whichever was built first, and
## the cart is reached by name; up on it, the other way about.
func a_store_by_the_cart_is_the_store() -> String:
	var y := _yard()
	var w: World = y.w
	var house: Dictionary = w.add_structure(defs, "storehouse", y.at + Vector2i(0, 1) - Vector2i(int(defs.get_def("structures", "storehouse").footprint[0]) - 1, 0))
	_give(w, y.pc, "barley", 10)
	var id := int(y.cart.id)
	if Commands.apply(w, defs, {"type": "store", "item": "barley", "qty": 4}) != "" or Inventory.count(house.storage, "barley") != 4:
		return "stored with the cart beside it, the storehouse has %d barley, the cart %d" % [Inventory.count(house.storage, "barley"), Inventory.count(y.cart.storage, "barley")]
	if Commands.apply(w, defs, {"type": "store", "item": "barley", "qty": 6, "at": id}) != "" or Inventory.count(y.cart.storage, "barley") != 6:
		return "into the cart by name: %d" % Inventory.count(y.cart.storage, "barley")
	Commands.apply(w, defs, {"type": "hitch", "cart": id})
	var why: String = Commands.apply(w, defs, {"type": "board", "raft": id})
	if why != "":
		return why
	y.pc.pos = y.at
	why = Commands.apply(w, defs, {"type": "take", "item": "barley", "qty": 4, "at": int(house.id)})
	if why != "":
		return "from up on the cart, out of the storehouse: " + why
	why = Commands.apply(w, defs, {"type": "store", "item": "barley", "qty": 4})
	if why != "" or Inventory.count(y.pc.ai.raft.storage, "barley") != 10:
		return "and into the hold: %s, %d" % [why, Inventory.count(y.pc.ai.raft.storage, "barley")]
	return ""


## 1.6 (cart_beside; the designer: "Putting things into the oxcart storage only seems to work if you stand on top of
## it"): the cart is drawn three tiles long, so whoever stands beside any of the three loads it, takes from it,
## hitches it, and climbs up, whichever way it faces; a tile further off they don't.
func anywhere_beside_the_cart_as_drawn_is_beside_it() -> String:
	for face in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var y := _yard()
		var w: World = y.w
		var id := int(y.cart.id)
		y.cart["pos"] = [y.at.x + 5, y.at.y]
		y.cart["face"] = [face.x, face.y]
		w.index_structures(defs)
		var c: Vector2i = Cart.at(y.cart)
		y.cow.pos = c + face
		_give(w, y.pc, "barley", 20)
		var side := Vector2i(face.y, face.x)
		for p in [c - face * 2, c + face * 2, c - face * 2 + side, c + face * 2 - side, c + side, c - side, c]:
			y.pc.pos = p
			var was := Inventory.count(y.cart.storage, "barley")
			for cmd in [{"type": "store", "item": "barley", "qty": 2}, {"type": "store", "item": "barley", "qty": 2, "at": id}, {"type": "take", "item": "barley", "qty": 2, "at": id}]:
				var why: String = Commands.apply(w, defs, cmd)
				if why != "":
					return "facing %s, stood %s from its middle, %s: %s" % [face, p - c, cmd, why]
			if Inventory.count(y.cart.storage, "barley") != was + 2:
				return "facing %s, stood %s from its middle: %d in it, from %d" % [face, p - c, Inventory.count(y.cart.storage, "barley"), was]
		for p in [c - face * 3, c + face * 3, c + side * 2, c - side * 2]:
			y.pc.pos = p
			if Commands.apply(w, defs, {"type": "store", "item": "barley", "qty": 1, "at": id}) == "" or Commands.apply(w, defs, {"type": "hitch", "cart": id}) == "":
				return "facing %s, in reach from %s off" % [face, p - c]
		y.pc.pos = c - face * 2
		for cmd in [{"type": "hitch", "cart": id}, {"type": "board", "raft": id}]:
			var why: String = Commands.apply(w, defs, cmd)
			if why != "":
				return "facing %s, from the back of it, %s: %s" % [face, cmd.type, why]
		if y.pc.pos != c:
			return "up on it, not where it is: %s, %s" % [y.pc.pos, c]
	return ""


## 1.5.4 (sell_from_cart): what is in the cart by the stall is left with its keeper straight out of the hold.
func a_stall_sells_out_of_the_cart() -> String:
	var y := _yard()
	var w: World = y.w
	var other := ""
	for p in w.map.places:
		if other == "" and String(p.id) != Places.home_id(w, y.pc) and not Raids.members(w, String(p.id)).is_empty():
			other = String(p.id)
	var stall = load("res://sim/systems/buildings.gd").market(w, defs, other)
	if stall == null:
		var c: Vector2i = Places.area(w, other).get_center()
		for r in range(0, 20):
			for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
				if stall == null and w.structure_at(c + d) == null and w.structure_at(c + d + Vector2i(1, 0)) == null and w.map.walkable(c + d) and w.map.walkable(c + d + Vector2i(1, 0)):
					stall = w.add_structure(defs, "market_stall", c + d)
	if stall == null:
		return "no stall"
	var by := Vector2i(int(stall.pos[0]), int(stall.pos[1])) + Vector2i(-1, 0)
	y.pc.pos = by
	y.cart["pos"] = [by.x - 3, by.y]
	w.index_structures(defs)
	y.pc.inventory.clear()
	w.ledger.clear()
	for k in Invariants.count_items(w):
		w.ledger[k] = Invariants.count_items(w)[k]
	_give(w, y.pc, "stone_axe", 1)
	Inventory.add(y.cart.storage, "stone_axe", 5)
	w.ledger_change("stone_axe", 5)
	var why: String = Commands.apply(w, defs, {"type": "leave_to_sell", "item": "stone_axe", "qty": 4})
	if why != "":
		return why
	if Inventory.count(y.cart.storage, "stone_axe") != 1 or Inventory.count(y.pc.inventory, "stone_axe") != 1:
		return "%d axes left in the cart and %d in the pack" % [Inventory.count(y.cart.storage, "stone_axe"), Inventory.count(y.pc.inventory, "stone_axe")]
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "\n".join(bad)


## A save's text without the second it was written.
func _undated(text: String) -> String:
	var i := text.find("\"saved_at_utc\"")
	return text.substr(0, i) + text.substr(text.find(",", i))
