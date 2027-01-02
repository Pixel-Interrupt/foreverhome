extends SceneTree
## 0.74: villagers make clothes (the designer, 2026-12-05: "Villagers should make clothes";
## systems/tailoring.gd). A household with the makings, the skill and the station makes the better
## garments (wool tunic, quilted jerkin, wool cape, lined cloak, felt boots, mittens) for its own:
## winter's first, ahead of the cold, the warmest for whoever is coldest; then everyday upgrades out
## of the plain clothes. Spinning and weaving feed it; food and fuel come first; the seed and the
## fodder are never touched; one each a slot and a spare at most; the bubble, the hourly tier and the
## day step alike; the player's housemates too; and the player's world makes them within days.
## tests/test_clothes074.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `--playtest <world file>` for the player's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Tailoring := preload("res://sim/systems/tailoring.gd")
const Textiles := preload("res://sim/systems/textiles.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Codec := preload("res://sim/save/codec.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const FINE := ["wool_tunic", "quilted_jerkin", "wool_cape", "lined_cloak", "felt_boots", "wool_mittens"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["the_garments_and_the_reserves", "the_coldest_first_ahead_of_winter", "everyday_upgrades_out_of_the_plain",
			"a_wool_garment_for_the_coldest_in_the_bubble", "spinning_and_weaving_feed_it", "it_stops_at_enough",
			"food_and_fuel_come_first", "the_seed_and_the_fodder_are_kept", "the_hourly_tier_makes_them", "the_day_step_makes_them",
			"the_players_housemates_make_them_too", "one_on_the_way_saves_and_loads", "help_says_so", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)   # (the recipes are learned; this checks the work)
	return w


func _to_day(w: World, day: int, hour := 8) -> void:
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


func _stock(w: World, s, item: String, n: int) -> void:
	Inventory.add(s.storage, item, n)
	w.ledger_change(item, n)


func _drop_all(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## Eastmere as a weaving household ready for the work: no better clothes anywhere in it, the
## larder, the woodpile and the water full, wool and cloth in store, a workshop beside the loom.
func _eastmere(w: World, wool := 30, cloth := 6) -> Dictionary:
	var home: Rect2i = Places.area(w, "eastmere")
	for s in Places.stores(w, defs, home):
		for item in FINE:
			_drop_all(w, s.storage, item)
	for o in Priorities.members(w, "eastmere"):
		for item in FINE:
			_drop_all(w, o.inventory, item)
	var store = Places.stores(w, defs, home)[0]
	_stock(w, store, "wool", wool)
	_stock(w, store, "wool_cloth", cloth)
	_stock(w, store, "dried_berries", 400)
	_stock(w, store, "firewood", 120)
	_stock(w, store, "water", 30)
	if Places.station_in(w, defs, home, "craft") == null and _build(w, home, "workshop").is_empty():
		push_error("no room for a workshop at Eastmere")
	return {"home": home, "store": store}


func _build(w: World, area: Rect2i, type: String) -> Dictionary:
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(area.position.y, area.end.y - int(fp[1])):
		for x in range(area.position.x, area.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


## The warmth someone wears.
func _worn_warmth(o) -> float:
	var t := 0.0
	var on: Dictionary = Needs.worn(defs, o)
	for slot in on:
		if String(slot) != "":
			t += Textiles._warmth(defs, String(on[slot]))
	return t


## A household provided for: the larder, the woodpile and the water well past the winter's want,
## and everyone armed, so nothing above better clothes is left to do.
func _provide(w: World, store, home_id: String) -> void:
	_stock(w, store, "dried_berries", 2500)
	_stock(w, store, "firewood", 400)
	_stock(w, store, "water", 60)
	for o in Priorities.members(w, home_id):
		for item in ["spear", "sling"]:
			Inventory.add(o.inventory, item, 1)
			w.ledger_change(item, 1)


func _worn_warmth_was(warmth: Dictionary, o) -> float:
	return float(warmth.get(int(o.id), 0.0))


func _coldest(w: World, home_id: String):
	var best = null
	var least := INF
	for o in Priorities.members(w, home_id):
		if o.id == w.pc:
			continue
		var t := 0.0
		var on: Dictionary = Needs.worn(defs, o)
		for slot in on:
			if String(slot) != "":
				t += Textiles._warmth(defs, String(on[slot]))
		if t < least or (t == least and int(o.id) < int(best.id)):
			least = t
			best = o
	return best


## The better garments worn by the people of `home_id`: {name: [items]}.
func _wearing(w: World, home_id: String) -> Dictionary:
	var out := {}
	for o in Priorities.members(w, home_id):
		var got := []
		for item in Needs.worn(defs, o).values():
			if String(item) in FINE:
				got.append(String(item))
		if not got.is_empty():
			out[o.name] = got
	return out


func _fine_held(w: World, home_id: String) -> Dictionary:
	var out := {}
	var stacks: Array = Places.stock(w, defs, Places.area(w, home_id)).duplicate()
	for o in Priorities.members(w, home_id):
		stacks.append_array(o.inventory)
	for st in stacks:
		if String(st.item) in FINE:
			var slot := String(defs.get_def("items", String(st.item)).slot)
			out[slot] = int(out.get(slot, 0)) + int(st.qty)
	return out


func _made(w: World, since: int, pids: Array) -> Array:
	return w.events.filter(func(ev): return ev.kind == "made" and int(ev.t) >= since and String(ev.data.get("process", "")) in pids)


func _garment_pids() -> Array:
	var out := []
	for item in FINE:
		out.append(Textiles.maker(defs, item))
	return out


# --- the scenarios --------------------------------------------------------------------------------

func the_garments_and_the_reserves() -> String:
	var got := Tailoring.garments(defs).map(func(g): return String(g[0]))
	for item in FINE:
		if not item in got:
			return "%s should be one of the better garments: %s" % [item, got]
	if Textiles.garments(defs).any(func(g): return String(g[0]) in FINE):
		return "Textiles' want still passes the better clothes by"
	var res := Tailoring._reserved(defs)
	for item in ["barley_seed", "flax_seed", "hay"]:
		if defs.has("items", item) and not res.has(item):
			return "%s should be kept back: %s" % [item, res.keys()]
	for item in FINE:
		if Tailoring._touches(defs, item, res, 0):
			return "%s's making reaches a reserve" % item
	if Tailoring.score({"garments": {"u": 1.0}}) >= 0.24 or Tailoring.score({"garments": {"u": 0.0}}) <= 0.2:
		return "the score sits between idle (0.2) and arms at their least (0.24): %.3f..%.3f" % [Tailoring.score({"garments": {"u": 0.0}}), Tailoring.score({"garments": {"u": 1.0}})]
	return ""


func the_coldest_first_ahead_of_winter() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	_eastmere(w)
	var cold = _coldest(w, "eastmere")
	var wynn = _who(w, "Wynn")
	var pri: Dictionary = Priorities.of(w, defs, wynn)
	if not pri.has("garments"):
		return "Eastmere in autumn with wool and a loom should want better clothes: %s" % [pri.keys()]
	var g: Dictionary = pri.garments
	if not bool(g.winter):
		return "autumn is ahead of winter: the winter needs"
	if int(g.orders[0][0]) != int(cold.id):
		return "the coldest (%s) first: %s" % [cold.name, g.orders.slice(0, 4)]
	var slot := String(g.orders[0][1])
	var warmest := ""
	for gg in Tailoring.garments(defs):
		if String(gg[1]) == slot:
			warmest = String(gg[0])
			break
	if String(g.orders[0][2][0]) != warmest:
		return "the warmest for the %s first (%s): %s" % [slot, warmest, g.orders[0]]
	# person by person, the coldest first
	var warmth := func(o) -> float:
		var t := 0.0
		var on: Dictionary = Needs.worn(defs, o)
		for sl in on:
			if String(sl) != "":
				t += Textiles._warmth(defs, String(on[sl]))
		return t
	var last := -1.0
	var seen := {}
	var prev := -1
	for row in g.orders:
		var who := int(row[0])
		if who != prev:
			if seen.has(who):
				return "each one's rows together: %s" % [g.orders]
			seen[who] = true
			var t: float = warmth.call(w.entities[who])
			if t < last:
				return "coldest first: %s" % [g.orders]
			last = t
			prev = who
	if not g.orders.any(func(r): return String(r[1]) in ["feet", "hands"]):
		return "winter's want takes in boots and mittens: %s" % [g.orders]
	if not ChoreList.wants(w, defs, "eastmere").any(func(c): return String(c.k) == "garments" and String(c.text).begins_with("Winter clothes to make")):
		return "the chore board lists it: %s" % [ChoreList.wants(w, defs, "eastmere").map(func(c): return c.text)]
	if Tailoring.job(w, defs, wynn, pri).is_empty():
		return "Wynn has a step toward it"
	return _problems(w)


func everyday_upgrades_out_of_the_plain() -> String:
	var w := _world()
	_to_day(w, _season_day("spring") + 3)
	_eastmere(w)
	var pri: Dictionary = Priorities.of(w, defs, _who(w, "Wynn"))
	if not pri.has("garments"):
		return "in spring, people in plain clothes still want better: %s" % [pri.keys()]
	var g: Dictionary = pri.garments
	if bool(g.winter):
		return "spring is no winter"
	for row in g.orders:
		if not String(row[1]) in Tailoring.EVERYDAY_SLOTS:
			return "out of winter only the body and the cloak: %s" % [row]
	if float(g.u) > Tailoring.EVERYDAY_U + 1e-6:
		return "an everyday upgrade is a mild want: %.2f" % float(g.u)
	# someone already in a better body piece is passed by out of winter
	var o = Priorities.members(w, "eastmere")[0]
	Inventory.add(o.inventory, "wool_tunic", 1)
	w.ledger_change("wool_tunic", 1)
	w.time += Clock.HOUR
	var g2: Dictionary = Priorities.of(w, defs, o).get("garments", {})
	for row in g2.get("orders", []):
		if int(row[0]) == int(o.id) and String(row[1]) == "body":
			return "%s wears a wool tunic: no everyday upgrade for the body (%s)" % [o.name, row]
	return _problems(w)


func a_wool_garment_for_the_coldest_in_the_bubble() -> String:
	# the player's own household, the player at home: raw wool, a hide and a workshop, no loom
	var w := _world(5)   # (1.1: on seed 7 the hazelnuts' gathering moved the day's draws, and a wolf pack took Hale at dawn on a pole errand before any sewing; this is about who is clothed first)
	_to_day(w, _season_day("autumn") + 1)
	var home: Rect2i = Places.area(w, "homestead")
	var pc = w.pc_entity()
	var store = Places.store(w, defs, pc, home)
	_stock(w, store, "wool", 12)
	_stock(w, store, "hide", 2)
	_provide(w, store, "homestead")   # (a fresh homestead's autumn is all larder: better clothes come after it)
	if _build(w, home, "workshop").is_empty():
		return "no room for a workshop at home"
	var cold = _coldest(w, "homestead")
	var least := _worn_warmth(cold)
	Tiers.update(w, defs)
	if cold.tier != 1:
		return "home should be in the bubble"
	var since := w.time
	var start := Needs.worn(defs, cold).duplicate()
	var warmth := {}
	for o in Priorities.members(w, "homestead"):
		warmth[int(o.id)] = _worn_warmth(o)
	for h in 96:
		Sim.run(w, defs, Clock.HOUR)
		for o in Priorities.members(w, "homestead"):
			for nd in ["food", "water"]:
				o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		var made := _made(w, since, _garment_pids())
		if made.is_empty():
			continue
		var gave := w.events.filter(func(ev): return ev.kind == "made_for" and int(ev.t) >= since)
		var maker = w.entities[int(made[0].who[0])]
		var first_for: int = int(maker.id)   # (made for themselves, unless it is on its way to someone or was handed over)
		if not gave.is_empty():
			first_for = int(gave[0].who[1])
		elif maker.ai.has(Tailoring.PENDING) and not made[0].data.made.keys().any(func(it): return String(it) in Needs.worn(defs, maker).values()):   # (1.7: made, worn, and the next begun within the hour)
			first_for = int(maker.ai[Tailoring.PENDING][1])
		if float(warmth.get(first_for, INF)) > least:   # (the coldest, or one as cold)
			return "the first garment (%s) went to %s, not the coldest %s" % [made[0].data.process, w.entities[first_for].name, cold.name]
		if Clock.season(w.time, defs.config.calendar) == "winter":
			return "it should come before winter"
		if not _made(w, since, ["spin_wool"]).is_empty() or String(made[0].data.process) == "make_felt_boots":
			var to = w.entities[first_for]
			var item := String(made[0].data.made.keys()[0])
			for k in 12:   # (handed over: walked across and put on)
				if item in Needs.worn(defs, to).values():
					break
				Sim.run(w, defs, Clock.HOUR)
			if not item in Needs.worn(defs, to).values():
				return "%s's %s never reached them: wearing %s; %s carries %s, pending %s" % [to.name, item, Needs.worn(defs, to), maker.name,
						maker.inventory.map(func(st): return st.item), maker.ai.get(Tailoring.PENDING)]
			print("  (%s, the coldest, after %d h: %s; wearing %s)" % [to.name, h + 1, made.map(func(ev): return ev.data.process), Needs.worn(defs, to)])
			return _problems(w)
		return "a wool garment from raw wool: spun first, or felted (%s)" % [made.map(func(ev): return ev.data.process)]
	var goals := {}
	for o in Priorities.members(w, "homestead"):
		goals[o.name] = String(o.ai.get("goal", ""))
	return "four days and nothing made for the coldest (%s): %s; goals %s; want %s" % [cold.name, Needs.worn(defs, cold), goals,
			Priorities.of(w, defs, cold).get("garments", {}).get("orders", []).slice(0, 3)]


func spinning_and_weaving_feed_it() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	var e := _eastmere(w, 30, 0)
	_drop_all(w, e.store.storage, "yarn")
	for s in Places.stores(w, defs, e.home):
		for item in ["yarn", "wool_cloth", "linen", "linen_thread", "hide"]:
			_drop_all(w, s.storage, item)
	_provide(w, e.store, "eastmere")   # (food and fuel first: provided for, it's the clothes' turn)
	w.skipping = true
	var since := w.time
	for d in 30:
		Chronicle.run_days(w, defs, 1)
		if not _made(w, since, _garment_pids()).is_empty():
			var spun := _made(w, since, ["spin_wool"]).size()
			if spun == 0:
				return "a garment from raw wool means spinning first: %s" % [_made(w, since, _garment_pids()).map(func(ev): return ev.data.process)]
			return _problems(w)
	return "thirty days from raw wool and no garment: %s" % [w.events.filter(func(ev): return ev.kind == "made" and int(ev.t) >= since and String(ev.data.process) in ["spin_wool", "weave_wool_cloth"] + _garment_pids()).map(func(ev): return ev.data.process).slice(0, 30)]


func it_stops_at_enough() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	var e := _eastmere(w, 200, 40)
	_stock(w, e.store, "linen", 30)
	_stock(w, e.store, "hide", 30)
	_stock(w, e.store, "wool_cloak", 8)
	w.skipping = true
	var most := 0
	for d in 40:
		Chronicle.run_days(w, defs, 1)
		var n: int = Priorities.members(w, "eastmere").filter(func(o): return o.id != w.pc).size()   # (people move in)
		most = maxi(most, n)   # (0.91.1: one who leaves or dies leaves their clothes behind: made for them, not too many)
		var held := _fine_held(w, "eastmere")
		for slot in held:
			if int(held[slot]) > most + Tailoring.SPARE + 1:   # (0.99: a round can yield two, so the last made for someone with none may leave one over)
				return "day %d: %d better %s pieces for %d people (one each and a spare; %d now)" % [d, int(held[slot]), slot, most, n]
	# everyone dressed in the best they can be: no want left
	var on := _wearing(w, "eastmere")
	var pri: Dictionary = Priorities.of(w, defs, _who(w, "Wynn"))
	if pri.has("garments") and not pri.garments.orders.is_empty():
		var left := []
		for row in pri.garments.orders:
			left.append([w.entities[int(row[0])].name, row[1], row[2]])
		# what's left must be what nobody can make (the lined cloak's crafting 5)
		for row in pri.garments.orders:
			for o in Priorities.members(w, "eastmere"):
				if not Tailoring.job_for(w, defs, o, {"orders": [row]}).is_empty():
					return "forty days with plenty, and still a want someone could meet: %s (wearing %s)" % [left, on]
	print("  (forty days: %s; held %s)" % [on, _fine_held(w, "eastmere")])
	# and with everyone in the best of everything, no want at all
	var w2 := _world()
	_to_day(w2, _season_day("autumn") + 1)
	_eastmere(w2)
	for o in Priorities.members(w2, "eastmere"):
		for item in ["quilted_jerkin", "lined_cloak", "felt_boots", "wool_mittens"]:
			Inventory.add(o.inventory, item, 1)
			w2.ledger_change(item, 1)
	if Priorities.of(w2, defs, _who(w2, "Wynn")).has("garments"):
		return "everyone in the best of everything: nothing more to make (%s)" % [Priorities.of(w2, defs, _who(w2, "Wynn")).garments]
	return _problems(w)


func food_and_fuel_come_first() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	var e := _eastmere(w)
	var wynn = _who(w, "Wynn")
	if not Priorities.of(w, defs, wynn).has("garments"):
		return "fed and warm, Eastmere wants better clothes"
	# the larder bare
	for s in Places.stores(w, defs, e.home):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				_drop_all(w, s.storage, String(st.item))
	for o in Priorities.members(w, "eastmere"):
		for st in o.inventory.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				_drop_all(w, o.inventory, String(st.item))
	w.time += Clock.HOUR
	var pri: Dictionary = Priorities.of(w, defs, wynn)
	if not pri.has("food") or float(pri.food.u) < Tailoring.PRESS_U:
		return "a bare larder in autumn presses: %s" % [pri.get("food")]
	if pri.has("garments"):
		return "no tailoring while the larder is bare"
	# the hourly tier: nobody sits sewing
	Tiers.update(w, defs)
	for h in 6:
		for o in Priorities.members(w, "eastmere"):
			Tiers.step(w, defs, o)
			if String(o.ai.get("goal", "")) == Tailoring.GOAL:
				return "%s sewed with the larder bare" % o.name
		w.time += Clock.HOUR
	# the woodpile bare (the larder full again)
	var w2 := _world()
	_to_day(w2, _season_day("autumn") + 1)
	var e2 := _eastmere(w2)
	for s in Places.stores(w2, defs, e2.home):
		_drop_all(w2, s.storage, "firewood")
	for o in Priorities.members(w2, "eastmere"):
		_drop_all(w2, o.inventory, "firewood")
	var pri2: Dictionary = Priorities.of(w2, defs, _who(w2, "Wynn"))
	if not pri2.has("fuel") or float(pri2.fuel.u) < Tailoring.PRESS_U:
		return "no firewood in autumn presses: %s" % [pri2.get("fuel")]
	if pri2.has("garments"):
		return "no tailoring while the woodpile is bare"
	# a mild want of food: it is still worth more than sewing
	if Tailoring.score({"garments": {"u": 1.0}}) >= 0.3:
		return "gathering food (0.3 at least) beats tailoring"
	# the day step: the food round takes the hours first
	var w3 := _world()
	_to_day(w3, _season_day("autumn") + 1, 1)
	var e3 := _eastmere(w3)
	for s in Places.stores(w3, defs, e3.home):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				_drop_all(w3, s.storage, String(st.item))
	w3.skipping = true
	var since := w3.time
	Chronicle.run_days(w3, defs, 2)
	if not _made(w3, since, _garment_pids() + ["spin_wool", "weave_wool_cloth"]).is_empty():
		return "the day step sewed with the larder bare: %s" % [_made(w3, since, _garment_pids()).map(func(ev): return ev.data.process)]
	return _problems(w)


func the_seed_and_the_fodder_are_kept() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1, 1)
	var e := _eastmere(w)
	_stock(w, e.store, "flax_seed", 12)
	_stock(w, e.store, "hay", 40)
	var home: Rect2i = e.home
	var wynn = _who(w, "Wynn")
	var seed0 := Inventory.count(Places.stock(w, defs, home), "flax_seed")
	var hay0 := Inventory.count(Places.stock(w, defs, home), "hay")
	for i in 6:
		Tailoring.member_day(w, defs, wynn, home, 8.0, {}, {})
		w.time += Clock.HOUR
	if Inventory.count(Places.stock(w, defs, home), "flax_seed") + Inventory.count(wynn.inventory, "flax_seed") < seed0:
		return "tailoring took flax seed"
	if Inventory.count(Places.stock(w, defs, home), "hay") + Inventory.count(wynn.inventory, "hay") < hay0:
		return "tailoring took hay"
	if _made(w, 0, _garment_pids() + ["spin_wool", "weave_wool_cloth"]).is_empty():
		return "six of Wynn's days and nothing made"
	return _problems(w)


func the_hourly_tier_makes_them() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	_eastmere(w)
	Tiers.update(w, defs)
	var folk: Array = Priorities.members(w, "eastmere")
	if folk.any(func(o): return o.tier != 2):
		return "Eastmere should be in the hourly tier: %s" % [folk.map(func(o): return o.tier)]
	var since := w.time
	var chose := false
	for h in 72:
		for o in folk:
			if o.alive:
				Tiers.step(w, defs, o)
				chose = chose or String(o.ai.get("goal", "")) == Tailoring.GOAL
				for nd in ["food", "water", "rest"]:
					o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		w.time += Clock.HOUR
		var made := _made(w, since, _garment_pids())
		if not made.is_empty():
			var gave := w.events.filter(func(ev): return ev.kind == "made_for" and int(ev.t) >= since)
			for ev in gave:
				var o = w.entities[int(ev.who[1])]
				if not String(ev.data.item) in Needs.worn(defs, o).values():
					return "%s was given %s and doesn't wear it: %s" % [o.name, ev.data.item, Needs.worn(defs, o)]
			print("  (%d h: %s; to %s)" % [h + 1, made.map(func(ev): return ev.data.process), gave.map(func(ev): return w.entities[int(ev.who[1])].name)])
			return _problems(w)
	return "three days of hours away and no garment (chose it: %s): %s" % [chose, folk.map(func(o): return String(o.ai.get("goal", "")))]


func the_day_step_makes_them() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1, 1)
	var em := _eastmere(w)
	# 0.84 (folk): the morning's meals are an hour of someone's day, and Eastmere's food want stood
	# just past its store (the one sewing had half an hour left before): its winter's food put by,
	# so the day's spare hours are free for the clothes
	_stock(w, em.store, "dried_berries", 400)
	var cold = _coldest(w, "eastmere")
	var warmth := {}
	for o in Priorities.members(w, "eastmere"):
		warmth[int(o.id)] = _worn_warmth(o)
	w.skipping = true
	# 0.81: the first to be better dressed, by what they wear (someone who makes their own records
	# no `made_for`: only a garment made for another does, so the first `made_for` can be a later one)
	var first = null
	for d in 10:
		Chronicle.run_days(w, defs, 1)
		var warmer: Array = Priorities.members(w, "eastmere").filter(func(o): return warmth.has(int(o.id)) and _worn_warmth(o) > float(warmth[int(o.id)]))
		if first == null and not warmer.is_empty():
			warmer.sort_custom(func(x, y): return float(warmth[int(x.id)]) < float(warmth[int(y.id)]))
			first = warmer[0]
			if float(warmth[int(first.id)]) > _worn_warmth_was(warmth, cold):
				return "the first better dressed was %s, not the coldest %s" % [first.name, cold.name]
		if not _wearing(w, "eastmere").is_empty():
			print("  (day %d: %s; first %s)" % [d + 1, _wearing(w, "eastmere"), first.name if first != null else "-"])
			return _problems(w)
	return "ten days of the day step and nobody at Eastmere in better clothes"


func the_players_housemates_make_them_too() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	var home: Rect2i = Places.area(w, "homestead")
	var pc = w.pc_entity()
	var store = Places.store(w, defs, pc, home)
	for item in ["wool_cloth", "yarn"]:
		_stock(w, store, item, 10)
	_provide(w, store, "homestead")
	var pri: Dictionary = Priorities.of(w, defs, _who(w, "Hale"))
	if not pri.has("garments"):
		return "the player's household wants better clothes too: %s" % [pri.keys()]
	for row in pri.garments.orders:
		if int(row[0]) == int(w.pc):
			return "the player chooses their own: no order for them (%s)" % [row]
	if Tailoring.job(w, defs, pc, pri).size() > 0:
		return "the player isn't set to it"
	var since := w.time
	# (a week: 0.95's world draws a newcomer to the homestead whose loom plan comes first; the loom
	# is up on the fifth day and the garments follow)
	for h in 168:
		Sim.run(w, defs, Clock.HOUR)
		for o in Priorities.members(w, "homestead"):
			for nd in ["food", "water"]:
				o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		if not _made(w, since, _garment_pids()).is_empty():
			return _problems(w)
	return "a week at home and the housemates made nothing: %s" % [Priorities.members(w, "homestead").map(func(o): return String(o.ai.get("goal", "")))]


func one_on_the_way_saves_and_loads() -> String:
	var w := _world()
	_to_day(w, _season_day("autumn") + 1)
	_eastmere(w)
	var wynn = _who(w, "Wynn")
	var cold = _coldest(w, "eastmere")
	if cold == wynn:
		cold = _who(w, "Corbin")
	Inventory.add(wynn.inventory, "felt_boots", 1)
	w.ledger_change("felt_boots", 1)
	wynn.ai[Tailoring.PENDING] = ["felt_boots", int(cold.id), 0]
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	var wy2 = w2.entities[int(wynn.id)]
	if not Tailoring.has_pending(defs, wy2):
		return "the boots on their way are still on their way after a load: %s" % [wy2.ai.get(Tailoring.PENDING)]
	var j := Tailoring.job_for(w2, defs, wy2, {"orders": []})
	if not bool(j.get("deliver", false)) or int(j.for) != int(cold.id):
		return "Wynn's job is to hand them over: %s" % [j]
	Tailoring.act_away(w2, defs, wy2, j)
	if not "felt_boots" in Needs.worn(defs, w2.entities[int(cold.id)]).values():
		return "%s should wear the boots now: %s" % [cold.name, Needs.worn(defs, w2.entities[int(cold.id)])]
	if wy2.ai.has(Tailoring.PENDING):
		return "handed over: nothing left on the way"
	return _problems(w2)


func help_says_so() -> String:
	var text := Help.text("clothes", defs)
	if not "better clothes for their own" in text:
		return "Help (Clothes and gear) says villagers make the better clothes for their own"
	if not "coldest" in text:
		return "Help says the coldest come first"
	return ""


func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	Places.grow_areas(w, defs)
	var before := {}
	var places := []
	for pid in w.place_ids.keys():
		places.append(String(pid))
	places.sort()
	for pid in places:
		before[pid] = _wearing(w, pid)
	var since := w.time
	w.skipping = true
	var days := 0
	var gave := []
	for day in 10:
		Chronicle.run_days(w, defs, 1)
		days += 1
		gave = w.events.filter(func(ev): return ev.kind == "made_for" and int(ev.t) >= since)
		if gave.size() >= 3:
			break
	var made := _made(w, since, _garment_pids())
	var by := {}
	for ev in made:
		var home := Places.home_id(w, w.entities[int(ev.who[0])])
		by[home] = by.get(home, []) + [String(ev.data.process)]
	print("  (%d days of the day step from day %d: garments made %s; handed to %s)" % [days, Clock.day(since), by,
			gave.map(func(ev): return "%s by %s" % [w.entities[int(ev.who[1])].name, w.entities[int(ev.who[0])].name])])
	if made.is_empty():
		return "ten days in the player's world and no better garment made"
	# nowhere more of a slot than its people and a spare, where they made any of it
	for pid in places:
		var held := _fine_held(w, pid)
		var n: int = Priorities.members(w, pid).size()
		var made_slots := {}
		for ev in made:
			if Places.home_id(w, w.entities[int(ev.who[0])]) == pid:
				var item := String(defs.get_def("processes", String(ev.data.process)).outputs[0].item)
				made_slots[String(defs.get_def("items", item).slot)] = true
		for slot in made_slots:
			if int(held.get(slot, 0)) > n + Tailoring.SPARE:
				return "%s made more %s pieces than its people and a spare (%d for %d)" % [pid, slot, int(held[slot]), n]
	return ""
