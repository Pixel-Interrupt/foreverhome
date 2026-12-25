extends SceneTree
## 0.43, village life (the player's playtest notes): Bree's take-and-return loop (and a general
## guard against any), sleep cycles (rest falls faster at night), Keep only for food starting
## to go off, no fields dug in deep winter, and eating from the store you stand at before the
## pack. tests/test_life043.py runs it.
##   godot --headless --path game --script res://tools/check_life043.gd [-- --export /abs/x.json]
## With --export (the player's day-112 world), Bree's loop is also played out from her own pack.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	for name in [
			# 1. Bree's loop
			"a_craft_input_is_fetched_whole_or_not_at_all", "what_is_fetched_for_a_craft_stays_in_the_pack",
			"a_goal_that_takes_and_returns_is_set_aside", "needs_and_the_fire_are_never_set_aside",
			"a_laden_villager_arms_without_a_loop",
			# 2. Sleep cycles
			"rest_falls_faster_at_night_and_slower_by_day", "nobody_collapses_much_sooner",
			"the_day_step_falls_as_a_night_slept_through", "villagers_go_to_sleep_at_night",
			# 3. Keep
			"keep_is_not_cast_on_fresh_or_dried_food", "keep_is_cast_on_food_going_off",
			"keep_is_not_cast_for_less_than_its_price", "keep_is_not_cast_in_the_frost",
			"the_caster_keeps_the_store_going_off",
			# 4. Fields
			"no_field_is_dug_in_deep_winter", "a_field_is_dug_just_before_sowing",
			# 5. Eating from the store
			"eat_from_the_store_before_the_pack", "drink_from_the_store_before_the_pack",
			"away_from_a_store_the_pack_is_used", "a_villager_at_the_store_eats_from_it"]:
		_report(name, call(name))
	var args := Args.parse()
	if args.has("export"):
		_report("brees_loop_from_the_export", _brees_loop(String(args.export)))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _report(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	_season(w, 2)
	return w


## Season index (0 spring .. 3 winter), day of the season (1..), hour.
func _season(w: World, index: int, day_in := 3, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in - 1) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _store(w: World):
	return Places.store(w, defs, _who(w, "Hale"), _home(w))


func _add(w: World, stacks: Array, item: String, qty: int, spoil := 0.0) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)
	if spoil > 0.0:
		for st in stacks:
			if st.item == item:
				st["spoil"] = spoil


func _drop(w: World, stacks: Array, pred: Callable) -> void:
	for st in stacks.duplicate():
		if pred.call(st):
			w.ledger_change(st.item, -Inventory.take(stacks, st.item, 9999).qty)


func _empty_food(w: World) -> void:
	for s in Places.stores(w, defs, _home(w)):
		_drop(w, s.storage, func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## Someone at the home store, nimble (a sling is their way), a spear in hand (unless not
## `armed`) and no sling, carrying `extra` ({item: qty}), their pack laden with coin (never put
## away; 0.50: hay was, until a gathering's yield in a laden pack went home like fuel) to `room`
## whole kilos short of its limit (room for that many thatch).
func _laden(w: World, name: String, room: int, armed := true, extra := {}):
	var e = _who(w, name)
	var store = _store(w)
	e.pos = AI._beside(w, defs, store, e.pos)
	e.attributes["dexterity"] = 14
	e.attributes["strength"] = 9
	_drop(w, e.inventory, func(st):
		var p: Dictionary = defs.get_def("items", st.item).get("properties", {})
		return defs.get_def("items", st.item).has("weapon") or st.item in ["thatch", "hay"] or float(p.get("nutrition", 0.0)) > 0.0 or float(p.get("fuel", 0.0)) > 0.0)
	if armed:
		_add(w, e.inventory, "spear", 1)
	for item in extra:
		_add(w, e.inventory, String(item), int(extra[item]))
	var n := int(floor(Inventory.carry_limit(defs, e) - Inventory.weight(defs, e.inventory) + 1e-6)) - room
	var coin_kg: float = float(defs.get_def("items", "coin").weight)
	_add(w, e.inventory, "coin", int(floor(n / coin_kg + 1e-6)) - 1)   # (a coin short of it: whole kilos, no rounding over)
	_drop(w, store.storage, func(st): return st.item in ["thatch", "sling", "bow"])
	_add(w, store.storage, "thatch", 6)
	for nid in e.needs:
		e.needs[nid] = 100.0
	return e


# --- 1. Bree's loop ---------------------------------------------------------------------

## The player's world, day 100: Bree's pack had room for one thatch of a sling's two; she took
## the one, a heavy pack with a material in it was put away, and round again (42 times).
func a_craft_input_is_fetched_whole_or_not_at_all() -> String:
	var w := _world()
	var t = _laden(w, "Tamsin", 1)
	if Inventory.room_for(defs, t, "thatch") != 1:
		return "set-up: room for one thatch, got %d" % Inventory.room_for(defs, t, "thatch")
	if String(Arms.want(defs, t, _store(w).storage).get("pid", "")) != "make_sling":
		return "set-up: she wants a sling: %s" % [Arms.want(defs, t, _store(w).storage)]
	t.ai["goal"] = "arm"
	AI._arm(w, defs, t)
	if Inventory.count(t.inventory, "thatch") != 0:
		return "one thatch of two is no use: none taken, got %d" % Inventory.count(t.inventory, "thatch")
	if not AI.benched(w, t, "arm"):
		return "nothing to put away to make room: arming is set aside a while"
	if AI.choose(w, defs, t).name == "arm":
		return "a goal set aside isn't chosen"
	w.time += AI.BENCH_SECONDS
	if AI.benched(w, t, "arm"):
		return "set aside for a while, not for good"
	return _problems(w)


func what_is_fetched_for_a_craft_stays_in_the_pack() -> String:
	var w := _world()
	var t = _laden(w, "Tamsin", 6)
	t.ai["goal"] = "arm"
	AI._arm(w, defs, t)
	if Inventory.count(t.inventory, "thatch") != 2:
		return "both thatch for the sling: %d" % Inventory.count(t.inventory, "thatch")
	if not AI._heavy(defs, t):
		return "set-up: a heavy pack with a material in it"
	if AI._to_put_away(w, defs, t).any(func(x): return String(x[0]) == "thatch"):
		return "what was fetched for the craft isn't put away: %s" % [AI._to_put_away(w, defs, t)]
	if AI._can_put_away(w, defs, t, _home(w)):
		return "so there's nothing to put away: %s" % [AI._to_put_away(w, defs, t)]
	w.time += AI.FETCH_HOLD
	if not AI._to_put_away(w, defs, t).any(func(x): return String(x[0]) == "thatch"):
		return "held for a while, not for good"
	# A full pack with something that belongs in the store: room is made, then all of it taken.
	var w2 := _world()
	var u = _laden(w2, "Tamsin", 1, true, {"firewood": 6})
	u.ai["goal"] = "arm"
	AI._arm(w2, defs, u)
	if Inventory.count(u.inventory, "firewood") >= 6 or Inventory.count(u.inventory, "thatch") > 0:
		return "the firewood goes in first, nothing taken yet: firewood %d thatch %d" % [Inventory.count(u.inventory, "firewood"), Inventory.count(u.inventory, "thatch")]
	AI._arm(w2, defs, u)
	if Inventory.count(u.inventory, "thatch") != 2:
		return "then both thatch: %d" % Inventory.count(u.inventory, "thatch")
	return _problems(w2)


## The general guard: any goal that takes something and puts it straight back, twice running.
func a_goal_that_takes_and_returns_is_set_aside() -> String:
	var w := _world()
	var h = _who(w, "Hale")
	var store = _store(w)
	h.pos = AI._beside(w, defs, store, h.pos)
	_add(w, store.storage, "poles", 4)
	for i in AI.CHURN_LIMIT:
		h.ai["goal"] = "supply_plan"
		AI._do(w, defs, h, {"type": "take", "item": "poles", "qty": 2})
		w.time += 600
		h.ai["goal"] = "put_away"
		if i < AI.CHURN_LIMIT - 1 and AI.benched(w, h, "supply_plan"):
			return "once is not a loop"
		AI._do(w, defs, h, {"type": "store", "item": "poles", "qty": 2})
		w.time += 600
	if not AI.benched(w, h, "supply_plan"):
		return "taken and put back %d times: set aside (%s)" % [AI.CHURN_LIMIT, h.ai.get("bench", {})]
	# Something used in between (a craft made, a fire fed) isn't a churn.
	var w2 := _world()
	var g = _who(w2, "Hale")
	g.pos = AI._beside(w2, defs, _store(w2), g.pos)
	_add(w2, _store(w2).storage, "poles", 6)
	for i in 3:
		g.ai["goal"] = "smith"
		AI._do(w2, defs, g, {"type": "take", "item": "poles", "qty": 2})
		w2.ledger_change("poles", -Inventory.take(g.inventory, "poles", 1).qty)
		g.ai["goal"] = "put_away"
		AI._do(w2, defs, g, {"type": "store", "item": "poles", "qty": 1})
	if AI.benched(w2, g, "smith"):
		return "a take partly used is no churn"
	# Round-trips a save.
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world
	if not AI.benched(again, again.entities[h.id], "supply_plan"):
		return "the bench survives a reload"
	return _problems(w)


func needs_and_the_fire_are_never_set_aside() -> String:
	var w := _world()
	var h = _who(w, "Hale")
	for g in ["satisfy", "sleep", "warm", "tend_fire", "raid"]:
		AI._bench(w, h, g)
		if AI.benched(w, h, g):
			return "%s is never set aside" % g
	return ""


## The whole thing in the running world: laden (with firewood that belongs in the store),
## unarmed, nimble, autumn: arming comes first. On 0.42 she took the one thatch that would
## fit and stood there. Within the day she has a sling and never took thatch to put it back.
func a_laden_villager_arms_without_a_loop() -> String:
	var w := _world()
	var t = _laden(w, "Tamsin", 1, false, {"firewood": 6, "hide_cloak": 1})   # (her winter clothes aren't what this is about)
	var pairs := _churn_count(w, t, 12 * 60, "thatch")
	if pairs > 0:
		return "thatch taken and put back %d times" % pairs
	if Inventory.count(t.inventory, "sling") == 0:
		return "she made her sling within twelve hours (goal now %s, thatch %d, bench %s)" % [t.ai.get("goal", ""), Inventory.count(t.inventory, "thatch"), t.ai.get("bench", {})]
	return _problems(w)


## Runs `minutes` a minute at a time; counts `item` taken by `e` and put back whole.
func _churn_count(w: World, e, minutes: int, item: String) -> int:
	var took := -1
	var pairs := 0
	for m in minutes:
		var k0: int = w.events.size()
		Sim.run(w, defs, 60)
		for j in range(k0, w.events.size()):
			var ev: Dictionary = w.events[j]
			if ev.who.is_empty() or int(ev.who[0]) != e.id or String(ev.data.get("item", "")) != item:
				continue
			if ev.kind == "took":
				took = int(ev.data.qty)
			elif ev.kind == "stored" and took > 0 and int(ev.data.qty) >= took:
				pairs += 1
				took = -1
	return pairs


## The player's day-112 world: Bree's pack as it was on day 100 (a spear, no sling yet, laden to
## a thatch short of her limit), two days played out. 0.42 as built: 15 taken, 14 put back.
func _brees_loop(path: String) -> String:
	var r := Store.read_world_file(path, defs)
	if r.world == null:
		return "the export loads: %s" % r.error
	var w = r.world
	var b = w.entities.get(16)
	if b == null or b.name != "Bree":
		return "Bree is entity 16"
	_drop(w, b.inventory, func(st): return st.item in ["sling", "spear"])
	_add(w, b.inventory, "spear", 1)
	var n := int(floor(Inventory.carry_limit(defs, b) - Inventory.weight(defs, b.inventory))) - 1
	_add(w, b.inventory, "hay", n)
	if Inventory.room_for(defs, b, "thatch") != 1:
		return "set-up: room for one thatch"
	var pairs := _churn_count(w, b, 48 * 60, "thatch")
	print("  export: Bree took and put back thatch %d times in 48 h; sling %d; bench %s" % [pairs, Inventory.count(b.inventory, "sling"), b.ai.get("bench", {})])
	return "" if pairs == 0 else "taken and put back %d times" % pairs


# --- 2. Sleep cycles ----------------------------------------------------------------------

func _rest() -> Dictionary:
	return defs.get_def("needs", "rest").change


func rest_falls_faster_at_night_and_slower_by_day() -> String:
	var c := _rest()
	if not c.has("night"):
		return "the rest need has a night in its data"
	var night := float(c.night.mult)
	var day := float(c.get("day_mult", 1.0))
	if night <= 1.0 or day > 1.0:
		return "faster at night, no faster by day: %s, %s" % [night, day]
	var mid := (int(c.night.from) + 2) % 24
	if absf(Needs.awake_mult(c, mid * Clock.HOUR + 60, 60) - night) > 1e-9:
		return "a minute in the night: x%s" % Needs.awake_mult(c, mid * Clock.HOUR + 60, 60)
	if absf(Needs.awake_mult(c, 12 * Clock.HOUR + 60, 60) - day) > 1e-9:
		return "a minute at noon: x%s" % Needs.awake_mult(c, 12 * Clock.HOUR + 60, 60)
	# An hour away (tier 2) that straddles the night's end is half of each.
	var edge := int(c.night.until) * Clock.HOUR + 30 * 60
	if absf(Needs.awake_mult(c, edge, Clock.HOUR) - (night + day) / 2.0) > 1e-9:
		return "an hour across the night's end: x%s" % Needs.awake_mult(c, edge, Clock.HOUR)
	# Live: the player awake, an hour at night against an hour at noon.
	var w := _world()
	var pc := w.pc_entity()
	_season(w, 1, 3, mid)
	pc.needs["rest"] = 90.0
	Sim.run(w, defs, Clock.HOUR)
	var at_night: float = 90.0 - float(pc.needs.rest)
	_season(w, 1, 4, 12)
	pc.needs["rest"] = 90.0
	Sim.run(w, defs, Clock.HOUR)
	var at_noon: float = 90.0 - float(pc.needs.rest)
	if at_night <= at_noon * 1.3:
		return "an hour up at night tires more than one at noon: %.2f vs %.2f" % [at_night, at_noon]
	return ""


## The balance: a whole day and night awake still leaves you short of collapse by a margin,
## and a usual day (up at the night's end, to bed two hours into it) tires no more than before.
func nobody_collapses_much_sooner() -> String:
	var c := _rest()
	var per_h := 100.0 / float(c.empty_after_hours)
	var day_up := 0.0
	for h in 24:
		day_up += per_h * Needs.hour_mult(c, h)
	if day_up > per_h * 24.0 * 1.1:
		return "a full day awake costs at most a tenth more rest than before: %.1f vs %.1f" % [day_up, per_h * 24.0]
	var usual := 0.0
	for i in 16:
		usual += per_h * Needs.hour_mult(c, (int(c.night.until) + i) % 24)
	if usual > per_h * 16.0:
		return "a usual waking day tires no more than before: %.1f vs %.1f" % [usual, per_h * 16.0]
	# Hours from rested to collapse, up from dawn: at least 90% of empty_after_hours.
	var level := 100.0
	var hours := 0
	while level > 0.0 and hours < 200:
		level -= per_h * Needs.hour_mult(c, (int(c.night.until) + hours) % 24)
		hours += 1
	if hours < int(0.9 * float(c.empty_after_hours)):
		return "collapse comes after %d hours up (was %d)" % [hours, int(c.empty_after_hours)]
	return ""


func the_day_step_falls_as_a_night_slept_through() -> String:
	var c := _rest()
	var live := 0.0
	for i in 16:
		live += Needs.hour_mult(c, (int(c.night.until) + i) % 24)
	if absf(Needs.awake_day_mult(c, 16.0 / 24.0) - live / 16.0) > 1e-9:
		return "the day step's waking day is the live one from the night's end: %s vs %s" % [Needs.awake_day_mult(c, 16.0 / 24.0), live / 16.0]
	# And the day step itself still ends a day rested (eight hours asleep cover sixteen up).
	var w := _world()
	var h = _who(w, "Hale")
	h.needs["rest"] = 80.0
	w.skipping = true
	Needs.tick(w, defs, h, 24 * Clock.HOUR, 8.0 / 24.0)
	w.skipping = false
	return "" if float(h.needs.rest) >= 99.0 else "a day step's night restores: rest %.1f" % float(h.needs.rest)


## Six days in the bubble at the homestead: the villagers' sleeps start in the evening or the
## night (NIGHT_SHARE of them at least, from an hour before dark to the night's end).
const NIGHT_SHARE := 0.8

func villagers_go_to_sleep_at_night() -> String:
	var w := _world()
	_season(w, 1, 2, 6)
	var pc := w.pc_entity()
	var k0 := w.events.size()
	for i in 6 * 24:
		Sim.run(w, defs, Clock.HOUR)
		for n in pc.needs:
			pc.needs[n] = 100.0
	var at_night := 0
	var all := 0
	var hours := []
	hours.resize(24)
	hours.fill(0)
	var c := _rest()
	for j in range(k0, w.events.size()):
		var ev: Dictionary = w.events[j]
		if ev.kind != "fell_asleep" or ev.who.is_empty() or int(ev.who[0]) == w.pc:
			continue
		var hr := Clock.hour(int(ev.t))
		hours[hr] += 1
		all += 1
		var dark: Array = Clock.daylight_hours(int(ev.t), defs.config.calendar)
		if hr >= int(dark[1]) - 1 or hr < int(c.night.until):
			at_night += 1
	print("  sleeps begun by hour (6 summer days, the homestead): %s" % [hours])
	if all < 6:
		return "set-up: some sleeps (%d)" % all
	if float(at_night) < NIGHT_SHARE * float(all):
		return "%d of %d sleeps began in the evening or at night" % [at_night, all]
	return _problems(w)


# --- 3. Keep ------------------------------------------------------------------------------

## The homestead with a caster (Hale), its food emptied, the season's middle.
func _keep_world(season := 1):
	var w := _world()
	_season(w, season, 5, 12)
	var h = _who(w, "Hale")
	Magic.learn(w, defs, h, Priorities.KEEP)
	_empty_food(w)
	for s in Places.stores(w, defs, _home(w)):
		s.erase("keep_until")
	return w


func _keep_want(w: World) -> Dictionary:
	Priorities._cache.clear()
	return Priorities.of(w, defs, _who(w, "Hale")).get("keep", {})


func keep_is_not_cast_on_fresh_or_dried_food() -> String:
	var w = _keep_world()
	_add(w, _store(w).storage, "turnip", 80)
	_add(w, _store(w).storage, "dried_berries", 200)
	_add(w, _store(w).storage, "dried_meat", 40)
	if not _keep_want(w).is_empty():
		return "fresh turnips and dried food: don't bother (%s)" % [_keep_want(w)]
	# Dried food that is long in the store is still dried food.
	_empty_food(w)
	_add(w, _store(w).storage, "dried_berries", 200, 1400.0)
	return "" if _keep_want(w).is_empty() else "dried food is never kept: %s" % [_keep_want(w)]


func keep_is_cast_on_food_going_off() -> String:
	var w = _keep_world()
	var fresh := float(defs.get_def("items", "turnip").spoilage.fresh_for_hours)
	_add(w, _store(w).storage, "turnip", 80, fresh - 10.0)
	var k := _keep_want(w)
	if k.is_empty():
		return "eighty turnips going off: keep them"
	if int(k.get("store", -1)) != int(_store(w).id):
		return "the store they're in: %s" % [k]
	if float(k.saves) <= Priorities.keep_food_price(defs):
		return "what it saves is more than its price: %s" % [k]
	return ""


func keep_is_not_cast_for_less_than_its_price() -> String:
	var w = _keep_world()
	var fresh := float(defs.get_def("items", "turnip").spoilage.fresh_for_hours)
	# Five turnips nearly gone: the household eats them before they turn. Not worth 25 food.
	_add(w, _store(w).storage, "turnip", 5, fresh - 10.0)
	if not _keep_want(w).is_empty():
		return "five turnips going off are eaten first: %s" % [_keep_want(w)]
	return ""


func keep_is_not_cast_in_the_frost() -> String:
	var w = _keep_world(3)
	_season(w, 3, 8, 12)
	var fresh := float(defs.get_def("items", "turnip").spoilage.fresh_for_hours)
	_add(w, _store(w).storage, "turnip", 80, fresh - 10.0)
	return "" if _keep_want(w).is_empty() else "nothing spoils in midwinter's frost: no Keep (%s)" % [_keep_want(w)]


func the_caster_keeps_the_store_going_off() -> String:
	var w = _keep_world()
	var h = _who(w, "Hale")
	var stores: Array = Places.stores(w, defs, _home(w))
	var target = stores[-1]
	var fresh := float(defs.get_def("items", "berries").spoilage.fresh_for_hours)
	_add(w, target.storage, "berries", 80, fresh - 12.0)
	for i in 12 * 6:
		Sim.run(w, defs, 600)
		h.needs["water"] = 100.0
		h.needs["food"] = 100.0
		if int(target.get("keep_until", 0)) > w.time:
			return _problems(w)
	return "within half a day the store with the berries going off is kept (goal %s)" % h.ai.get("goal", "")


# --- 4. Fields ----------------------------------------------------------------------------

func _seeded(w: World) -> void:
	for s in w.structures.duplicate():
		if s.type == Priorities.FIELD and _home(w).has_point(Vector2i(s.pos[0], s.pos[1])):
			w.structures.erase(s)
	w.plans.clear()
	_add(w, _store(w).storage, "barley_seed", 20)


func no_field_is_dug_in_deep_winter() -> String:
	var w := _world()
	_seeded(w)
	for day in [1, 6, 11]:
		_season(w, 3, day, 10)
		Priorities._cache.clear()
		if Priorities.of(w, defs, _who(w, "Hale")).has("fields"):
			return "winter day %d: nothing can be sown for days, no field" % day
	_season(w, 2, 8, 10)
	Priorities._cache.clear()
	if Priorities.of(w, defs, _who(w, "Hale")).has("fields"):
		return "autumn: nothing is sown before spring"
	return ""


func a_field_is_dug_just_before_sowing() -> String:
	var w := _world()
	_seeded(w)
	var last := int(defs.config.calendar.season_days)
	_season(w, 3, last - Priorities.FIELD_LEAD_DAYS + 1, 10)
	Priorities._cache.clear()
	if not Priorities.of(w, defs, _who(w, "Hale")).has("fields"):
		return "the last %d days of winter: dig for the spring sowing" % Priorities.FIELD_LEAD_DAYS
	_season(w, 0, 5, 10)
	Priorities._cache.clear()
	if not Priorities.of(w, defs, _who(w, "Hale")).has("fields"):
		return "spring, seed and no field: dig one"
	return ""


# --- 5. Eat and drink from the store first ------------------------------------------------

func _at_store(w: World):
	var pc := w.pc_entity()
	var store = _store(w)
	pc.pos = AI._beside(w, defs, store, pc.pos)
	_drop(w, pc.inventory, func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0 or float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) > 0.0)
	_empty_food(w)
	_drop(w, store.storage, func(st): return st.item == "water")
	return store


func eat_from_the_store_before_the_pack() -> String:
	var w := _world()
	var store = _at_store(w)
	var pc := w.pc_entity()
	# 0.50.3 (playtest: "make sure 'eat' prioritises the closest to rotten food in both pack and
	# store"): what will spoil soonest goes first wherever it is (check_playtest0503); between
	# things that keep as long, the store you stand at still goes before the pack.
	_add(w, pc.inventory, "roots", 10)
	_add(w, store.storage, "roots", 10)
	pc.needs["food"] = 70.0
	var err := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if err != "":
		return "eat: %s" % err
	if Inventory.count(pc.inventory, "roots") != 10:
		return "the pack is left: roots %d" % Inventory.count(pc.inventory, "roots")
	if Inventory.count(store.storage, "roots") >= 10:
		return "the store's roots are eaten"
	var ev: Dictionary = w.events[-1]
	if not ev.data.has("from_store") or not ev.data.from_store.has("roots"):
		return "the words say from the store: %s" % [ev.data]
	return _problems(w)


func drink_from_the_store_before_the_pack() -> String:
	var w := _world()
	var store = _at_store(w)
	var pc := w.pc_entity()
	pc.pos = _dry(w, store)
	if pc.pos.x < 0:
		return "set-up: a dry tile beside the store"
	_add(w, pc.inventory, "water", 4)
	_add(w, store.storage, "water", 4)
	pc.needs["water"] = 60.0
	var err := Commands.apply(w, defs, {"type": "satisfy", "need": "water"})
	if err != "":
		return "drink: %s" % err
	if Inventory.count(pc.inventory, "water") != 4 or Inventory.count(store.storage, "water") >= 4:
		return "the store's water first: pack %d store %d" % [Inventory.count(pc.inventory, "water"), Inventory.count(store.storage, "water")]
	return _problems(w)


## A tile touching the store with no water on or beside it (the ground is drunk from first).
func _dry(w: World, store) -> Vector2i:
	for dy in range(-3, 6):
		for dx in range(-3, 6):
			var p := Vector2i(int(store.pos[0]) + dx, int(store.pos[1]) + dy)
			if not w.map.walkable(p) or not load("res://sim/systems/fire.gd").touches(defs, store, p):
				continue
			var wet := false
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var q := p + Vector2i(ox, oy)
					if w.map.in_bounds(q) and float(defs.get_def("terrain", w.map.terrain_at(q)).get("properties", {}).get("hydration", 0.0)) > 0.0:
						wet = true
					var s = w.structure_at(q) if w.map.in_bounds(q) else null
					if s != null and float(defs.get_def("structures", s.type).get("properties", {}).get("hydration", 0.0)) > 0.0:
						wet = true
			if not wet:
				return p
	return Vector2i(-1, -1)


func away_from_a_store_the_pack_is_used() -> String:
	var w := _world()
	var store = _at_store(w)
	var pc := w.pc_entity()
	pc.pos = Vector2i(int(store.pos[0]) + 12, int(store.pos[1]) + 12)
	while not w.map.walkable(pc.pos):
		pc.pos += Vector2i(1, 0)
	_add(w, pc.inventory, "berries", 10)
	_add(w, store.storage, "roots", 10)
	pc.needs["food"] = 70.0
	Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if Inventory.count(pc.inventory, "berries") >= 10:
		return "away from the store, the pack"
	return "" if Inventory.count(store.storage, "roots") == 10 else "the store untouched from afar"


func a_villager_at_the_store_eats_from_it() -> String:
	var w := _world()
	var store = _at_store(w)
	var h = _who(w, "Hale")
	h.pos = AI._beside(w, defs, store, h.pos)
	_drop(w, h.inventory, func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0)
	_add(w, h.inventory, "roots", 6)
	_add(w, store.storage, "roots", 30)   # (0.50.3: as fresh as his: the soonest to spoil goes first, then the store)
	h.needs["food"] = 60.0
	AI._satisfy(w, defs, h, "food")
	if Inventory.count(h.inventory, "roots") != 6:
		return "Hale eats from the store he stands at, not his pack: roots %d" % Inventory.count(h.inventory, "roots")
	if Inventory.count(store.storage, "roots") >= 30:
		return "the store's roots"
	return _problems(w)
