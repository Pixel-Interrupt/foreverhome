extends "res://tools/check_haulage150.gd"
## 1.5 (drive_to_market, cart_cows; sim/systems/droving.gd): a village with a cow to spare walks her to one
## that wants her, near the player and away, is paid, and brings her home when they can't pay; a village
## with a load and nothing to pull it gives more for a cow. tests/test_droving150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_droving150.gd [-- <name> ...]

const Drove := preload("res://sim/systems/droving.gd")
const Trade3 := preload("res://sim/systems/trade.gd")
const Pens := preload("res://sim/systems/pens.gd")

const DROVES := ["who_wants_one_and_who_can_spare_one", "a_cart_makes_a_cow_worth_more", "sold_at_once", "sold_away_from_the_eyes",
		"walked_before_your_eyes", "unsold_she_comes_home", "a_drover_lost_leaves_her_there", "the_player_buys_from_a_drover", "a_village_sends_one_itself"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in DROVES:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `a` with `n` cows and a pen, `b` with a pen and none, and coin.
func _herders(n := 4, coin := 400) -> World:
	var w := _farmers(false)
	var cow = null
	for o in Livestock.owned(w, a):
		if o.animal == "cow":
			cow = o
	for i in n - 1:
		var c = Animals2.spawn_at(w, defs, "cow", cow.pos)
		c.owner = cow.owner
		c.persistent = true
		c.hostile = false
		c.needs["food"] = 100.0
	for pid in [a, b]:
		var home: Rect2i = Places.area(w, pid)
		if Livestock.nearest_pen(w, defs, home, home.get_center()) == null:
			var at := Cart.park_near(w, defs, home.get_center(), 30)
			_ground(w, [at, at + Vector2i(1, 0), at + Vector2i(0, 1), at + Vector2i(1, 1), at + Vector2i(2, 0), at + Vector2i(2, 1)], "grass")
			for k in 2:
				var q := Cart.park_near(w, defs, at, 30)
				if w.structure_at(q) == null:
					w.add_structure(defs, "pen", q)
		Pens.forget(w, pid)
	for o in Livestock.owned(w, b).duplicate():
		if o.animal == "cow":
			o.alive = false
	_strip(w, b, func(item): return item == Rounds._coin(defs))
	_put(w, b, Rounds._coin(defs), coin)
	_all(w)
	return w


func _go(w: World):
	var e = Rounds.carrier(w, defs, a)
	if e.tier == 3 and not w.skipping:
		Tier3.lift_one(w, defs, e)
	var c = Drove.spare(w, defs, a).get("cow")
	return e if c != null and Rounds._set_out(w, defs, e, a, b, "goods", {}, {}, c) else null


func _cows(w: World, pid: String) -> int:
	return Livestock.owned(w, pid).filter(func(o): return o.animal == "cow" and o.alive).size()


func _coins(w: World, pid: String) -> int:
	return Places.count_at(w, defs, Places.area(w, pid), Rounds._coin(defs))


func _sold(w: World, had: Array) -> String:
	print("   cows: %s %d, %s %d; coin: %s %d -> %d, %s %d -> %d" % [a, _cows(w, a), b, _cows(w, b), a, had[0], _coins(w, a), b, had[1], _coins(w, b)])
	if _cows(w, a) != int(had[2]) - 1 or _cows(w, b) != 1:
		return "she should have changed hands"
	if _coins(w, b) >= int(had[1]) or _coins(w, a) <= int(had[0]):
		return "she wasn't paid for"
	for o in Livestock.owned(w, b):
		if o.animal == "cow" and (o.ai.has("driven") or not Places.area(w, b).grow(20).has_point(o.pos)):
			return "she isn't at her new home: %s %s" % [o.pos, o.ai]
	return _problems(w)


func _had(w: World) -> Array:
	return [_coins(w, a), _coins(w, b), _cows(w, a)]


func who_wants_one_and_who_can_spare_one() -> String:
	var w := _herders(2)
	if Drove.spare(w, defs, a).has("cow"):
		return "a pair isn't to spare"
	w = _herders(4)
	if not Drove.spare(w, defs, a).has("cow") or not "cow" in Drove.wants(w, defs, b) or "cow" in Drove.wants(w, defs, a):
		return "spare %s, they want %s, we want %s" % [Drove.spare(w, defs, a), Drove.wants(w, defs, b), Drove.wants(w, defs, a)]
	w.time += 0
	while Clock.season(w.time, defs.config.calendar) != "winter":
		w.time += Clock.DAY
	return "nobody drives in winter" if Drove.spare(w, defs, a).has("cow") else ""


func a_cart_makes_a_cow_worth_more() -> String:
	var w := _herders(4)
	var e = Places.members(w, b)[0]
	_put(w, b, FOOD, 6000)
	_all(w)
	var wanted := Haul.wants_cow(w, defs, b)
	var now := Trade3.animal_worth(w, defs, e, "cow")
	var c = Drove.spare(w, defs, a).cow
	c.owner = int(w.place_ids[b])   # (they have one: the next is milk and meat)
	var then := Trade3.animal_worth(w, defs, e, "cow")
	print("   with a cartload to haul, a cow is worth %.0f to %s; once they have one, another is worth %.0f" % [now, b, then])
	return "" if wanted and not Haul.wants_cow(w, defs, b) and now > then + 40.0 else "wanted before %s, after %s" % [wanted, Haul.wants_cow(w, defs, b)]


func sold_at_once() -> String:
	var w := _herders()
	var had := _had(w)
	Skip.begin(w, defs)
	var e = _go(w)
	if e == null:
		return "nobody set out"
	Rounds._finish(w, defs, e)
	return _sold(w, had)


func sold_away_from_the_eyes() -> String:
	var w := _herders()
	var had := _had(w)
	var e = _go(w)
	if e == null:
		return "nobody set out"
	var h := 0
	var along := 0
	while h < 60 and e.ai.has("round"):
		var c = Drove.animal_of(w, e)
		Rounds.hour_away(w, defs, e)
		if c != null and c.ai.has("driven"):
			along += 1
			if maxi(absi(c.pos.x - e.pos.x), absi(c.pos.y - e.pos.y)) > 2 or Drove.drover(w, c) != e:
				return "she isn't with them: %s, %s" % [c.pos, e.pos]
			if h == 1:
				Livestock.day(w, defs, w.map.places.filter(func(p): return p.id == a)[0], Places.members(w, a), null, {"herd": Livestock.owned(w, a), "chores": false})
				if maxi(absi(c.pos.x - e.pos.x), absi(c.pos.y - e.pos.y)) > 2:
					return "the herd's day took her home"
		w.time += Clock.HOUR
		h += 1
	print("   home after %d hours, %d with her" % [h, along])
	return _sold(w, had) if along > 0 and not e.ai.has("round") else "%d hours, with her %d" % [h, along]


func walked_before_your_eyes() -> String:
	var w := _herders()
	var had := _had(w)
	var pc = w.pc_entity()
	var c = Drove.spare(w, defs, a).get("cow")
	pc.pos = Places.free_beside(w, Rect2i(c.pos, Vector2i.ONE), c.pos)
	for m in Places.members(w, a) + Livestock.owned(w, a):
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	Tiers.update(w, defs)
	var e = _go(w)
	if e == null:
		return "nobody set out"
	c = Drove.animal_of(w, e)
	var m := 0
	var roped := -1
	var furthest := 0
	while m < 60 * 40 and e.ai.has("round"):
		Sim.run(w, defs, 60)
		m += 1
		for need in pc.needs:
			pc.needs[need] = 90.0
		if c.ai.has("driven"):
			roped = m if roped < 0 else roped
			if c.tier == 1 and e.tier == 1 and m > roped + 30:
				furthest = maxi(furthest, maxi(absi(c.pos.x - e.pos.x), absi(c.pos.y - e.pos.y)))
		if m % 5 == 0 and e.pos != null:
			pc.pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE).grow(3), e.pos)
		if "watch" in OS.get_cmdline_user_args() and m % 30 == 0:
			print("   %02d:%02d %s %s cow %s %s | %s" % [Clock.hour(w.time), w.time / 60 % 60, e.pos, e.ai.get("round", {}).get("stage", "home"), c.pos, c.ai.keys(), e.ai.get("goal", "")])
	print("   on the rope after %d minutes; home after %.1f hours; she fell %d tiles behind at most" % [roped, m / 60.0, furthest])
	if e.ai.has("round") or roped < 0 or furthest > 15:
		return "round %s, on the rope at %d, %d tiles behind" % [e.ai.get("round"), roped, furthest]
	return _sold(w, had)


func unsold_she_comes_home() -> String:
	var w := _herders(4, 0)
	_strip(w, b, func(_i): return true)
	var e = _go(w)
	if e == null:
		return "nobody set out"
	var c = Drove.animal_of(w, e)
	for h in 60:
		if e.ai.has("round"):
			Rounds.hour_away(w, defs, e)
			w.time += Clock.HOUR
	return "" if not e.ai.has("round") and _cows(w, a) == 4 and not c.ai.has("driven") and Places.area(w, a).grow(20).has_point(c.pos) else "%s: %s %s" % [e.ai.get("round"), c.pos, c.ai]


func a_drover_lost_leaves_her_there() -> String:
	var w := _herders()
	var e = _go(w)
	var c = Drove.animal_of(w, e)
	Rounds.hour_away(w, defs, e)
	if not c.ai.has("driven"):
		return "she isn't on the rope"
	e.alive = false
	if Drove.keep(w, c) or c.ai.has("driven"):
		return "she should be loose"
	return "" if not Places.area(w, a).has_point(c.pos) else "she should be out on the road"


func the_player_buys_from_a_drover() -> String:
	var w := _herders()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var e = Rounds.carrier(w, defs, a)
	var c = Drove.spare(w, defs, a).get("cow")
	if not Rounds._set_out(w, defs, e, a, home, "goods", {}, {}, c):
		return "nobody set out"
	pc.pos = Places.free_beside(w, Places.area(w, home), Places.area(w, home).get_center())
	Tier3.lift_one(w, defs, e)
	Tier3.lift_one(w, defs, c)
	Drove.rope(w, e, c)
	for o in [e, c]:
		o.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		o.tier = 1
	if Livestock.for_sale(w, defs, e) != ["cow"] or Livestock.sellable_count(w, defs, e, "cow") != 1:
		return "for sale: %s, %d" % [Livestock.for_sale(w, defs, e), Livestock.sellable_count(w, defs, e, "cow")]
	var got = Livestock.hand_over(w, defs, e, pc, "cow", {})
	return "" if got == c and Livestock.place_of(w, c) == home and Drove.animal_of(w, e) == null and not c.ai.has("driven") else "got %s" % got


func a_village_sends_one_itself() -> String:
	var w := _herders(5)
	_strip(w, a, func(_i): return true)
	_food_days(w, a, 14.0)
	Skip.begin(w, defs)
	for d in 60:
		Rounds.day_step(w, defs)
		for ev in w.events.slice(maxi(0, w.events.size() - 20)):
			if ev.kind == "round_set" and String(ev.data.get("drove", "")) == "cow":
				print("   on day %d: %s" % [d, EventText.line(ev, w, defs)])
				return _problems(w)
		w.time += Clock.DAY
	return "no cow driven in 60 days"

