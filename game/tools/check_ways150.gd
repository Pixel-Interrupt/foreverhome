extends "res://tools/check_mercantile130.gd"
## 1.5 (travel_time_trade, travel_time_shown; sim/systems/ways.gd): how long it is from village to
## village, by the way there is, and what trade does with it. A made world; a band of water laid
## across it between two villages makes the crossing the question. tests/test_ways150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_ways150.gd [-- <name> ...]

const Sim := preload("res://sim/sim.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const WaysText := preload("res://view/ways_text.gd")
const Ways2 := preload("res://sim/systems/ways.gd")

const NAMES := ["measured_in_the_small_hours_and_kept", "a_cart_needs_a_bridge", "a_road_brings_trade", "a_road_is_told_once",
		"no_way_no_trade", "a_road_through_the_woods_carries_a_cart", "only_the_ways_near_by_are_marked", "a_skip_measures_a_little_a_day"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in NAMES:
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


func _mid(w: World, pid: String) -> Vector2i:
	return Places.area(w, pid).get_center()


func _all(w: World) -> void:
	for p in Ways2.wanted(w):
		Ways2.measure(w, defs, p[2], p[3])


func _ground(w: World, tiles: Array, to: String) -> void:
	var key: String = Pathing.key_of(w.map)
	for p in tiles:
		w.map.set_terrain(p, to)
	Pathing.patch_tiles(w.map, tiles, key)


## A stream one tile wide from edge to edge, square to the way from `x` to `y`, half-way: the
## tiles, and where the walk crosses it.
func _river(w: World, x: String, y: String) -> Dictionary:
	var p := _mid(w, x)
	var q := _mid(w, y)
	var route: Array = Ways2.foot_route(w.map, Ways2._spot(w, defs, x), Ways2._spot(w, defs, y))
	var out := []
	var at := Vector2i(-1, -1)
	if absi(p.x - q.x) >= absi(p.y - q.y):
		var cx := (p.x + q.x) / 2
		for i in w.map.height:
			out.append(Vector2i(cx, i))
	else:
		var cy := (p.y + q.y) / 2
		for i in w.map.width:
			out.append(Vector2i(i, cy))
	for r in route:
		if r in out:
			at = r
	_ground(w, out, "stream")
	return {"tiles": out, "at": at}


func measured_in_the_small_hours_and_kept() -> String:
	var w := _world()
	w.time = Clock.day(w.time) * Clock.DAY + Ways2.FROM * 60
	var before: float = Ways2.between(w, a, b)
	if absf(before - Vector2(_mid(w, a)).distance_to(_mid(w, b))) > 0.01:
		return "not measured yet, it isn't the straight line: %.1f" % before
	Ways2.measure(w, defs, a, c)   # (the route grid and the lie of the land made: in play they long have been)
	var worst := 0
	var sum := 0
	var stops := {}
	var n := 0
	while not Ways2.wanted(w).is_empty() and n < 300:
		var t := Time.get_ticks_usec()
		Ways2.minute(w, defs)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		sum += Time.get_ticks_usec() - t
		w.time += 60
		n += 1
		if n % Ways2.MINUTES == 0:
			w.time += Clock.DAY - Ways2.MINUTES * 60
	var ratios := []
	var carts := 0
	var near := 0
	for x in Ways2._villages(w):
		for o in w.entities[int(w.place_ids[x])].ai.get("ways", {}):
			var row: Array = Ways2.way(w, x, o)
			if int(row[0]) > 0:
				ratios.append(int(row[0]) / 10.0 / Ways2._straight(w, x, o))
			if Ways2._straight(w, x, o) <= Ways2.CART_FAR:
				near += 1
				carts += 1 if int(row[1]) >= 0 else 0
				if int(row[1]) < 0:
					stops[row[3]] = int(stops.get(row[3], 0)) + 1
	ratios.sort()
	print("  %d ways in %d minutes, %.0f ms each, the longest %.0f; an ordinary way costs %.2f a straight tile (%.2f to %.2f); a cart gets through on %d of %d (else %s)" % [
			ratios.size(), n, sum / 1000.0 / n, worst / 1000.0, ratios[ratios.size() / 2], ratios[0], ratios[-1], carts, near, stops])
	if ratios.is_empty() or n >= 300:
		return "still not all measured after %d minutes" % n
	var w2 := _reload(w)
	for x in Ways2._villages(w):
		if str(w.entities[int(w.place_ids[x])].ai.get("ways", {})) != str(w2.entities[int(w2.place_ids[x])].ai.get("ways", {})):
			return "%s's ways aren't the same after a reload" % x
	if not Ways2.wanted(w2).is_empty():
		return "a reload wants them measured again: %s" % [Ways2.wanted(w2)]
	return ""


func a_cart_needs_a_bridge() -> String:
	var w := _world()
	var r := _river(w, a, b)
	if r.at.x < 0:
		return "the walk doesn't cross the river"
	_ground(w, [r.at], "ford")
	var row: Array = Ways2.measure(w, defs, a, b)
	print("  over a ford: %s; %s" % [row, WaysText.chips(w, defs, a, b).said.replace("\n", " ")])
	if int(row[0]) <= 0 or int(row[1]) != -1:
		return "over a ford, a walker gets through and a cart doesn't: %s" % [row]
	var by := Vector2i(int(row[4]), int(row[5]))   # (the water beside a ford, where a bridge would go: this one's, or the made map's own if a cart meets that first)
	var fords := 0
	for dy in range(-Ways2.FORD_BY, Ways2.FORD_BY + 1):
		for dx in range(-Ways2.FORD_BY, Ways2.FORD_BY + 1):
			fords += 1 if w.map.in_bounds(by + Vector2i(dx, dy)) and w.map.has_tag(by + Vector2i(dx, dy), "ford") else 0
	if String(row[3]) != "ford" or not w.map.has_tag(by, "water") or fords == 0:
		return "the ford in the way isn't named: %s" % [row]
	if not Ways2.wanted(w).filter(func(x): return x[2] == mini_s(a, b) and x[3] == maxi_s(a, b)).is_empty():
		return "wanted again just after"
	_ground(w, [r.at], "stream")
	w.add_structure(defs, "timber_bridge", r.at)
	if Ways2.wanted(w).filter(func(x): return x[1] == 1 and x[2] == mini_s(a, b) and x[3] == maxi_s(a, b)).is_empty():
		return "a bridge on the way didn't mark it"
	var row2: Array = Ways2.measure(w, defs, a, b)
	var more := 0
	while int(row2[1]) < 0 and String(row2[3]) in ["ford", "water"] and more < 8:   # (the made map's own fords on the way)
		var p := Vector2i(int(row2[4]), int(row2[5]))
		_ground(w, [p], "stream")
		w.add_structure(defs, "timber_bridge", p)
		row2 = Ways2.measure(w, defs, a, b)
		more += 1
	print("  over a bridge: %s; %s" % [row2, WaysText.chips(w, defs, a, b).said.replace("\n", " ")])
	if int(row2[1]) < 0:
		return "the bridge doesn't carry a cart: %s" % [row2]
	if int(row2[0]) > int(row[0]):
		return "the walk is longer over a bridge than through a ford"
	return ""


func mini_s(x: String, y: String) -> String:
	return x if x < y else y


func maxi_s(x: String, y: String) -> String:
	return y if x < y else x


## A stone road along the walk from `x` to `y`.
func _road(w: World, x: String, y: String) -> int:
	var n := 0
	for p in Ways2.foot_route(w.map, Ways2._spot(w, defs, x), Ways2._spot(w, defs, y)):
		if w.structure_at(p) == null:
			Paths.set_kind(w, defs, p, "stone_path")
			n += 1
	return n


func a_road_brings_trade() -> String:
	var w := _world()
	_all(w)
	# a's caravan for trade alone, two neighbours to choose from, alike in everything but the way
	var pick := func() -> String:
		var ms: Array = Rounds.markets(w, defs)
		var m: Dictionary = ms.filter(func(x): return String(x.id) == a)[0]
		var two: Array = ms.filter(func(x): return String(x.id) in [b, c])
		for o in two:
			o["days"] = 5.0
			o["coin"] = 20
		Rounds.aways(w, m, two)
		return Rounds.target(m, "sell", two)
	var first: String = pick.call()
	var other: String = c if first == b else b
	var was: float = Ways2.cost(w, a, other)
	var rival: float = Ways2.cost(w, a, first)
	_road(w, a, other)
	for p in Ways2.wanted(w):
		if a in [p[2], p[3]]:
			Ways2.measure(w, defs, p[2], p[3])
	var now: float = Ways2.cost(w, a, other)
	print("  %s went to %s (%.0f), not %s (%.0f); a stone road later %s is %.0f and %s %.0f, and it goes to %s" % [a, first, rival, other, was, other, now, first, Ways2.cost(w, a, first), pick.call()])
	if now >= was * 0.9:
		return "a stone road all the way saved next to nothing: %.0f, from %.0f" % [now, was]
	if now < Ways2.cost(w, a, first) and String(pick.call()) != other:
		return "the nearer by road isn't gone to"
	# as much to be had at either, the sooner reached wins (1.6: systems/setting_out.gd; it was the player's share of the rounds)
	var SO := preload("res://sim/systems/setting_out.gd")
	var ms2: Array = Rounds.markets(w, defs)
	var m2: Dictionary = SO._by_id(ms2, a)
	Rounds.aways(w, m2, ms2)
	var found := []
	for x in [other, first]:
		SO._weigh(w, defs, m2, Rounds.carrier(w, defs, a), SO._by_id(ms2, x), "goods", 1000.0, found)
	if found.size() < 2 or (now < Ways2.cost(w, a, first)) != (float(found[0].score) > float(found[1].score)):
		return "the sooner reached isn't chosen first: %s" % [found]
	return ""


func a_road_is_told_once() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var to := ""
	for x in Ways2._villages(w):
		if x != home and Ways2._straight(w, home, x) > 80.0 and (to == "" or Ways2._straight(w, home, x) < Ways2._straight(w, home, to)):
			to = x
	_all(w)
	var since := w.events.size()
	Ways2.tell(w, defs)
	if not _events(w, "way_quicker", since).is_empty():
		return "told of ways nobody has changed"
	_road(w, home, to)
	Ways2.tell(w, defs)
	if not _events(w, "way_quicker", since).is_empty():
		return "told before it was measured"
	_all(w)
	Ways2.tell(w, defs)
	Ways2.tell(w, defs)
	var told: Array = _events(w, "way_quicker", since).filter(func(ev): return String(ev.data.to) == to)
	if told.size() != 1:
		return "a road to %s told %d times" % [to, told.size()]
	var said: String = EventText.sentence(told[0], w, defs)
	print("  %s" % said)
	if not said.contains("quicker now"):
		return "said: " + said
	# taken up again and laid again, it is told again; a tile's difference isn't
	Paths.set_kind(w, defs, Ways2.foot_route(w.map, Ways2._spot(w, defs, home), Ways2._spot(w, defs, to))[20], "")
	_all(w)
	Ways2.tell(w, defs)
	if _events(w, "way_quicker", since).filter(func(ev): return String(ev.data.to) == to).size() != 1:
		return "a tile's difference was told"
	return ""


func no_way_no_trade() -> String:
	var w := _world()
	_river(w, a, b)
	Ways2.measure(w, defs, a, b)
	if Ways2.cost(w, a, b) != INF:
		return "a river with no crossing is crossed: %s" % [Ways2.way(w, a, b)]
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == a)[0]
	var two: Array = ms.filter(func(x): return String(x.id) == b)
	two[0]["days"] = 1.0
	Rounds.aways(w, m, two)
	if Rounds.target(m, "sell", two) != "":
		return "a caravan sets out with no way there"
	if String(WaysText.chips(w, defs, a, b).said) != "There's no way there on foot.":
		return "said: " + String(WaysText.chips(w, defs, a, b).said)
	return ""


func a_road_through_the_woods_carries_a_cart() -> String:
	var w := _world()
	var r := _river(w, a, b)
	# (the river made woods, three deep)
	var wood := []
	for p: Vector2i in r.tiles:
		for k in 3:
			var q: Vector2i = p + (Vector2i(k, 0) if r.tiles[0].x == r.tiles[1].x else Vector2i(0, k))
			if w.map.in_bounds(q):
				wood.append(q)
	_ground(w, wood, "forest")
	var row: Array = Ways2.measure(w, defs, a, b)
	if int(row[0]) <= 0 or int(row[1]) >= 0:
		return "through woods, a walker and no cart: %s" % [row]
	var cleared := 0
	for p in Ways2.foot_route(w.map, Ways2._spot(w, defs, a), Ways2._spot(w, defs, b)):
		if Ways2.cart_bar(w, p) == "woods":
			Paths.set_kind(w, defs, p, "earth_path")
			cleared += 1
		elif Ways2.cart_bar(w, p) != "":
			_ground(w, [p], "grass")
	var row2: Array = Ways2.measure(w, defs, a, b)
	print("  woods: %s; a road of %d tiles through them: %s" % [row, cleared, row2])
	return "" if int(row2[1]) > 0 else "a road through the woods doesn't carry a cart: %s" % [row2]


func only_the_ways_near_by_are_marked() -> String:
	var w := _world()
	_all(w)
	if not Ways2.wanted(w).is_empty():
		return "wanted just after: %s" % [Ways2.wanted(w)]
	var p: Vector2i = Ways2.foot_route(w.map, Ways2._spot(w, defs, a), Ways2._spot(w, defs, b))[30]
	Paths.set_kind(w, defs, p, "worn_path")
	if not Ways2.wanted(w).is_empty():
		return "a trodden tile marked %d ways" % Ways2.wanted(w).size()
	var all := 0
	for x in Ways2._villages(w):
		all += w.entities[int(w.place_ids[x])].ai.get("ways", {}).size()
	var t := Time.get_ticks_usec()
	Paths.set_kind(w, defs, p, "stone_path")
	var us := Time.get_ticks_usec() - t
	var n: int = Ways2.wanted(w).size()
	print("  a stone laid marks %d of %d ways, in %.2f ms" % [n, all, us / 1000.0])
	if n == 0 or n >= all:
		return "marked %d of %d" % [n, all]
	w.time += (Ways2.STALE_DAYS + 1) * Clock.DAY
	if Ways2.wanted(w).size() != all or Ways2.wanted(w, false).size() != n:
		return "three weeks on, %d wanted live and %d in a skip" % [Ways2.wanted(w).size(), Ways2.wanted(w, false).size()]
	return ""


func a_skip_measures_a_little_a_day() -> String:
	var w := _world()
	var n: int = Ways2.wanted(w).size()
	Ways2.day_step(w, defs)
	if Ways2.wanted(w).size() != n - 1:
		return "a day measured %d" % (n - Ways2.wanted(w).size())
	# The player's own village's ways marked again and again: the others still get their first measuring.
	var home := Places.home_id(w, w.pc_entity())
	var left := func() -> int: return Ways2.wanted(w).filter(func(r): return int(r[1]) == 0).size()
	for d in n:
		var before: int = left.call()
		for r in Ways2._villages(w):
			for pair in [[mini_s(home, r), maxi_s(home, r)]]:
				var pe = Ways2._entity(w, pair[0])
				if r != home and pe.ai.get(Ways2.KEY, {}).has(pair[1]):
					pe.ai[Ways2.DUE] = pe.ai.get(Ways2.DUE, {})
					pe.ai[Ways2.DUE][pair[1]] = 1
		Ways2.day_step(w, defs)
		w.time += Clock.DAY
		if before > 0 and left.call() != before - 1:
			return "%d ways never measured, and still %d after a day" % [before, left.call()]
	_all(w)
	Paths.set_kind(w, defs, Ways2.foot_route(w.map, Ways2._spot(w, defs, a), Ways2._spot(w, defs, b))[30], "stone_path")
	var due: int = Ways2.wanted(w, false).size()
	var t := Time.get_ticks_usec()
	for d in Ways2.SKIP_EVERY:
		w.time += Clock.DAY
		Ways2.day_step(w, defs)
	print("  %.1f ms a skipped day" % ((Time.get_ticks_usec() - t) / 1000.0 / Ways2.SKIP_EVERY))
	if Ways2.wanted(w, false).size() != due - 1:
		return "%d days measured %d of the marked" % [Ways2.SKIP_EVERY, due - Ways2.wanted(w, false).size()]
	return ""
