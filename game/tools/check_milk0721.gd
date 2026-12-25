extends SceneTree
## 0.72.1: milk laid by in time, and a lone raw meat cooked (systems/preserve.gd). The playtest's
## day-339 save had 512 milk rotted in a year: a milker carried the morning's milk off in the
## pack, the day step laid by six rounds a member after a day's building, a home without a
## rack never churned. Here a household with more milk than it drinks makes cheese (or butter)
## and loses little to rot, in the bubble, the hourly tier and the day step, while keeping
## what it will drink. tests/test_milk0721.py runs it.
##   godot --headless --path game --script res://tools/check_milk0721.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["butter_is_a_laying_by_recipe", "the_household_keeps_what_it_will_drink", "milk_going_off_comes_first",
			"milk_going_off_in_a_pack_goes_home", "the_bubble_lays_the_milk_by", "the_hourly_tier_lays_it_by",
			"the_day_step_lays_it_by", "no_rack_churns_butter", "a_lone_raw_meat_is_cooked"]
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

func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## A fresh world on the third day of summer at `hour`, the homestead with a rack unless
## `rack` is false (and every rack at home taken away then); every recipe known.
## [world, hale, home, store].
func _home(rack := true, hour := 6) -> Array:
	var w := World.new()
	w.found(defs, 7, UTC, true)
	w._defs = defs
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)
	var summer: int = int(defs.config.calendar.seasons.find("summer")) * int(defs.config.calendar.season_days)
	w.time = (summer + 2) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": int(w.time / Clock.DAY), "offset": 0.0}
	var hale = _who(w, "Hale")
	var home := Places.home_area(w, hale)
	var store = Places.store(w, defs, hale, home)
	for s in Places.in_area(w, home).duplicate():
		if "drying" in defs.get_def("structures", s.type).get("station_tags", []) or "smoking" in defs.get_def("structures", s.type).get("station_tags", []):
			w.structures.erase(s)
	w.index_structures(defs)
	if rack:
		var put = null
		for y in range(home.position.y, home.end.y - 1):
			for x in range(home.position.x, home.end.x - 2):
				if put == null and Building.placement_problem(w, defs, "drying_rack", Vector2i(x, y)) == "" and absi(x - int(store.pos[0])) > 3:
					put = w.add_structure(defs, "drying_rack", Vector2i(x, y))
		w.index_structures(defs)
	# Nothing else perishable to lay by, and the larder, woodpile and water full: the milk is the day.
	for s in Places.stores(w, defs, home):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", st.item).get("spoilage", {}).get("fresh_for_hours", 1e9)) <= Preserve.SPOILS_WITHIN:
				w.ledger_change(st.item, -Inventory.take(s.storage, st.item, 9999).qty)
	_stock(w, store, "dried_berries", 400)
	_stock(w, store, "firewood", 80)
	_stock(w, store, "water", 40)
	return [w, hale, home, store]


## A stone house laid out at home with all its materials there: hours of building the whole
## household would rather be at (0.29 + Claims.LONG_PULL, above laying by's 0.33), as in the
## playtest's save, where the milkers went off to the day's other work with the morning's milk.
func _long_plan(w: World, home: Rect2i):
	for y in range(home.position.y, home.end.y - 3):
		for x in range(home.position.x, home.end.x - 3):
			if Building.place(w, defs, "stone_house", Vector2i(x, y)) == "":
				var pl = w.plans[-1]
				pl.delivered = Building.inputs_of(defs, pl)
				for it in pl.delivered:
					w.ledger_change(String(it), int(pl.delivered[it]))
				return pl
	return null


func _stock(w: World, s, item: String, n: int, spoil := 0.0) -> void:
	Inventory.add(s.storage, item, n, spoil)
	w.ledger_change(item, n)


func _give(w: World, e, item: String, n: int, spoil := 0.0) -> void:
	Inventory.add(e.inventory, item, n, spoil)
	w.ledger_change(item, n)


func _rotted(w: World, item: String, since: int) -> int:
	var n := 0
	for ev in w.events:
		if int(ev.t) >= since and ev.kind == "rotted" and String(ev.data.get("item", "")) == item:
			n += int(ev.data.get("qty", 0))
	return n


func _made(w: World, pid: String, since: int) -> int:
	var n := 0
	for ev in w.events:
		if int(ev.t) >= since and ev.kind == "made" and String(ev.data.get("process", "")) == pid:
			n += 1
	return n


## What of `item` there is at home and in the household's packs.
func _held(w: World, home: Rect2i, item: String) -> int:
	var n: int = Places.count_at(w, defs, home, item)
	for e in Places.members(w, "homestead"):
		n += Inventory.count(e.inventory, item)
	return n


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- the checks -------------------------------------------------------------------------------

func butter_is_a_laying_by_recipe() -> String:
	var by := {}
	for r in Preserve.recipes(defs):
		by[String(r.pid)] = r
	if not by.has("churn_butter") or String(by.churn_butter.station) != Preserve.ANYWHERE:
		return "churning butter is laying by with no station: %s" % [by.keys()]
	if not by.has("make_cheese") or String(by.make_cheese.station) != Preserve.STATION:
		return "cheese is made on the rack"
	for pid in by:
		var out := String(by[pid].out)
		if String(by[pid].station) == Preserve.ANYWHERE and float(defs.get_def("items", out).get("properties", {}).get("nutrition", 0.0)) <= 0.0:
			return "%s: a recipe with no station lays food by, not %s" % [pid, out]
	return ""


func the_household_keeps_what_it_will_drink() -> String:
	var t := _home()
	var w: World = t[0]
	var hale = t[1]
	var n: int = Places.members(w, "homestead").size()
	var r24 := Preserve.reserve(w, defs, hale, "milk", 24.0)
	var r12 := Preserve.reserve(w, defs, hale, "milk", 12.0)
	if r24 <= 0 or r12 <= 0 or r12 > r24 or r24 < n:
		return "a household of %d keeps milk to drink, more for longer: %d over 24 h, %d over 12 h" % [n, r24, r12]
	if Preserve.reserve(w, defs, hale, "raw_fish", 24.0) != 0 or Preserve.reserve(w, defs, hale, "raw_meat", 24.0) != 0:
		return "food is laid by as before: only a drink is kept back"
	_stock(w, t[3], "milk", r24)
	var j := Preserve.job(w, defs, hale, t[2], t[3])
	if not j.is_empty():
		return "no more milk than they'll drink: nothing to lay by (%s)" % [j]
	_stock(w, t[3], "milk", 12)
	j = Preserve.job(w, defs, hale, t[2], t[3])
	if String(j.get("pid", "")) != "make_cheese" or int(j.get("rounds", 0)) != 3:
		return "twelve more than they'll drink is three cheeses: %s" % [j]
	return _problems(w)


func milk_going_off_comes_first() -> String:
	var t := _home()
	var w: World = t[0]
	var hale = t[1]
	_stock(w, t[3], "raw_fish", 40)   # fresh fish: more rounds, and before 0.72.1 the first job
	var fresh := Preserve.job(w, defs, hale, t[2], t[3])
	if String(fresh.get("pid", "")) != "dry_fish" or float(fresh.press) > 0.0:
		return "fresh fish and no milk: the fish, nothing pressing (%s)" % [fresh]
	_stock(w, t[3], "milk", 60, 16.0)   # eight hours from turning
	var j := Preserve.job(w, defs, hale, t[2], t[3])
	if String(j.get("pid", "")) != "make_cheese" or float(j.press) < 0.5:
		return "milk about to turn comes before the fish, pressing: %s" % [j]
	if not Preserve.pressing_today(j):
		return "and the day step lays it by first"
	hale.needs = hale.needs.duplicate()
	for nid in defs.ids("needs"):
		hale.needs[nid] = 100.0
	var g: Dictionary = AI.choose(w, defs, hale)
	if String(g.name) != "preserve" or float(g.score) <= Preserve.PRESS_SCORE + 0.33 - 0.05:
		return "Hale, with nothing pressing of his own, sees to the milk first: %s" % [g]
	return _problems(w)


func milk_going_off_in_a_pack_goes_home() -> String:
	var t := _home()
	var w: World = t[0]
	var tamsin = _who(w, "Tamsin")
	_give(w, tamsin, "milk", 20, 2.0)
	if AI._going_off(w, defs, tamsin) > 0.0:
		return "milk just milked isn't going off yet"
	Inventory.take(tamsin.inventory, "milk", 20)
	_give(w, tamsin, "milk", 20, 14.0)
	var g: float = AI._going_off(w, defs, tamsin)
	if g < 0.4:
		return "milk past half its life is going off: %.2f" % g
	Inventory.take(tamsin.inventory, "milk", 20)
	w.ledger_change("milk", -40)
	_give(w, tamsin, "dried_berries", 20)
	if AI._going_off(w, defs, tamsin) != 0.0:
		return "food that keeps never goes off in a pack"
	return _problems(w)


## The playtest's homestead: a milker with the morning's milk in the pack, more in the store,
## more than they'll drink. A day and a half live in the bubble.
func the_bubble_lays_the_milk_by() -> String:
	var t := _home()
	var w: World = t[0]
	var home: Rect2i = t[2]
	var since: int = w.time
	if _long_plan(w, home) == null:
		return "a stone house to build at home"
	_stock(w, t[3], "milk", 40, 4.0)
	_give(w, _who(w, "Tamsin"), "milk", 20, 0.0)
	var had := 60
	for h in 36:
		Sim.run(w, defs, Clock.HOUR)
	var rotted := _rotted(w, "milk", since)
	var cheese := _made(w, "make_cheese", since) + _made(w, "churn_butter", since)
	print("  bubble: %d milk, %d rotted, %d rounds of cheese or butter, %d left" % [had, rotted, cheese, _held(w, home, "milk")])
	if cheese < 4:
		return "more milk than they drink should be laid by: %d rounds made, %d rotted" % [cheese, rotted]
	if rotted > had / 6:
		return "little lost to rot: %d of %d rotted (%d rounds made)" % [rotted, had, cheese]
	return _problems(w)


## The homestead away from the player (tier 2: an hour at a time).
func the_hourly_tier_lays_it_by() -> String:
	var t := _home()
	var w: World = t[0]
	var home: Rect2i = t[2]
	var pc = w.pc_entity()
	var away := Places.area(w, "brackenford")
	pc.pos = away.get_center()
	pc.bed = null
	Sim.run(w, defs, Clock.HOUR)
	if _who(w, "Hale").tier != 2:
		return "the homestead should be in the hourly tier with the player at Brackenford (tier %d)" % _who(w, "Hale").tier
	var since: int = w.time
	if _long_plan(w, home) == null:
		return "a stone house to build at home"
	_stock(w, t[3], "milk", 60, 4.0)
	for h in 30:
		Sim.run(w, defs, Clock.HOUR)
	var rotted := _rotted(w, "milk", since)
	var made := _made(w, "make_cheese", since) + _made(w, "churn_butter", since)
	print("  hourly: 60 milk, %d rotted, %d rounds, %d left" % [rotted, made, _held(w, home, "milk")])
	if made < 4 or rotted > 10:
		return "away, the milk is laid by too: %d rounds, %d rotted" % [made, rotted]
	return _problems(w)


## The day step (and tier 3, which lives a far village's day on it): the day's milk laid by
## before the day's other work, whatever that takes. The milk comes of the herd's day at the
## start of a household's day (Livestock.day), and the next day's turn spoils it first thing:
## what isn't drunk or laid by that day is lost. So: the homestead's day with eighty fresh milk
## in the store, then the next day; and the whole map's herds over four days of a skip.
func the_day_step_lays_it_by() -> String:
	var t := _home()
	var w: World = t[0]
	var home: Rect2i = t[2]
	var since: int = w.time
	if _long_plan(w, home) == null:
		return "a stone house to build at home"
	_stock(w, t[3], "milk", 80, 0.0)
	w.skipping = true
	var place: Dictionary = {}
	for pl in w.map.places:
		if String(pl.id) == "homestead":
			place = pl
	Chronicle._settlement_day(w, defs, place)
	var made := _made(w, "make_cheese", since) + _made(w, "churn_butter", since)
	var left := _held(w, home, "milk")
	Chronicle.run_days(w, defs, 1)
	var rotted := _rotted(w, "milk", since)
	print("  day step, the homestead: 80 milk, %d rounds, %d left at the day's end, %d rotted" % [made, left, rotted])
	if made < 12 or rotted > 12:
		return "the day step lays the day's spare milk by: %d rounds, %d rotted" % [made, rotted]
	var w2 := World.new()
	w2.found(defs, 11, UTC, true)
	w2._defs = defs
	var summer: int = int(defs.config.calendar.seasons.find("summer")) * int(defs.config.calendar.season_days)
	w2.time = (summer + 2) * Clock.DAY + 6 * Clock.HOUR
	w2.weather = {"day": int(w2.time / Clock.DAY), "offset": 0.0}
	w2.skipping = true
	var since2: int = w2.time
	Chronicle.run_days(w2, defs, 4)
	var milked := 0
	for ev in w2.events:
		if int(ev.t) >= since2 and ev.kind == "made" and ev.data.get("made", {}).has("milk"):
			milked += int(ev.data.made.milk)
	var rot2 := _rotted(w2, "milk", since2)
	var laid := _made(w2, "make_cheese", since2) + _made(w2, "churn_butter", since2)
	print("  day step, the map: %d milked in four days, %d rounds laid by, %d rotted" % [milked, laid, rot2])
	if milked > 0 and rot2 > milked / 6:
		return "the map's milk is drunk or laid by in the day step: %d of %d rotted (%d rounds)" % [rot2, milked, laid]
	return _problems(w)


## A home without a rack churns its milk into butter, live and in the day step.
func no_rack_churns_butter() -> String:
	var t := _home(false)
	var w: World = t[0]
	var hale = t[1]
	var home: Rect2i = t[2]
	_stock(w, t[3], "milk", 40, 4.0)
	var j := Preserve.job(w, defs, hale, home, t[3])
	if String(j.get("pid", "")) != "churn_butter":
		return "with no rack the milk is churned: %s" % [j]
	var since: int = w.time
	for h in 24:
		Sim.run(w, defs, Clock.HOUR)
	var butter := _made(w, "churn_butter", since)
	print("  no rack: 40 milk, %d churned, %d rotted" % [butter, _rotted(w, "milk", since)])
	if butter < 2:
		return "someone at home churns butter: %d rounds, %d rotted" % [butter, _rotted(w, "milk", since)]
	var t2 := _home(false)
	var w2: World = t2[0]
	_stock(w2, t2[3], "milk", 40, 0.0)   # (the day's milk, as Livestock.day leaves it: see the_day_step_lays_it_by)
	w2.skipping = true
	var since2: int = w2.time
	for pl in w2.map.places:
		if String(pl.id) == "homestead":
			Chronicle._settlement_day(w2, defs, pl)
	if _made(w2, "churn_butter", since2) < 2:
		return "and in the day step: %d churned" % _made(w2, "churn_butter", since2)
	return _problems(w)


## "Needs 2 raw meat (have 1)." no more: one raw meat or one fish is cooked, by the player and
## by a villager laying by.
func a_lone_raw_meat_is_cooked() -> String:
	for pid in ["cook_meat", "cook_fish"]:
		var d: Dictionary = defs.get_def("processes", pid)
		if int(d.inputs[0].qty) != 1:
			return "%s takes one at a time" % pid
	var t := _home()
	var w: World = t[0]
	var hale = t[1]
	var fire = null
	for s in Places.in_area(w, t[2]):
		if defs.get_def("structures", s.type).has("burns") and not bool(defs.get_def("structures", s.type).get("lamp", false)):
			s["fuel"] = 20.0
			fire = s
	if fire == null:
		return "a fire at home"
	var pc = w.pc_entity()
	pc.pos = Places.beside(w, defs, fire, pc.pos)
	for it in ["raw_meat", "raw_fish", "cooked_meat", "cooked_fish"]:
		var n := Inventory.count(pc.inventory, it)
		if n > 0:
			w.ledger_change(it, -Inventory.take(pc.inventory, it, n).qty)
	_give(w, pc, "raw_meat", 1)
	pc.skills["cooking"] = 12.0
	var why: String = Work.check(w, defs, pc, "cook_meat").why
	if why != "":
		return "one raw meat at a lit fire is cooked: %s" % why
	Work._complete(w, defs, pc, "cook_meat", null)
	if Inventory.count(pc.inventory, "raw_meat") != 0 or Inventory.count(pc.inventory, "cooked_meat") != 1:
		return "one raw meat -> one cooked: %s" % [pc.inventory]
	_stock(w, t[3], "raw_meat", 1)
	var j := Preserve.job(w, defs, hale, t[2], t[3])
	if String(j.get("pid", "")) != "cook_meat" or int(j.rounds) != 1:
		return "a villager cooks the store's one raw meat: %s" % [j]
	if Preserve.dry(w, defs, hale, t[3], j, 1) != 1 or Places.count_at(w, defs, t[2], "raw_meat") != 0:
		return "and it is cooked, store to store"
	return _problems(w)
