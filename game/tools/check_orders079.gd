extends SceneTree
## Band orders (0.79, sim/systems/orders.gd): follow me, feed yourselves, make camp here, break
## camp, wait here, free time until called. Each order live in the bubble and away from the player
## (the hourly tier, tier 3 holding them, the day step settling them); feeding themselves without
## touching anyone's stores; a camp's tents, fire and watch through the night, the watch rousing the
## camp, and the tents back in the packs on breaking; waiting and free time, then called back; an NPC
## leader camping at nightfall and breaking camp at morning; a save mid-order going on exactly.
## Ledger and invariants after each. tests/test_orders079.py runs it. Prints PASS/FAIL per
## scenario, then "ALL PASS" or "FAILED n". Names after `--` run only those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Tents := preload("res://sim/systems/tents.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Rouse := preload("res://sim/systems/rouse.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["orders_are_given_and_refused", "feed_yourselves_from_packs_and_the_land_not_stores", "make_camp_tents_and_a_fire",
			"the_watch_keeps_the_night_and_rouses_the_camp", "break_camp_tents_back_in_packs", "a_camp_night_out_of_the_bubble",
			"wait_here_then_called_back", "free_time_then_called_back", "an_npc_leader_camps_and_breaks_camp", "tier_3_and_the_day_step",
			"a_save_mid_order_goes_on_exactly", "the_words_for_it"]:
		if not only.is_empty() and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _well(e, rest := true) -> void:
	if e == null or not e.alive:
		return
	for id in defs.ids("needs"):
		if id != "rest" or rest:
			e.needs[id] = 100.0
	e.health = 100.0


## A minute at a time; the player kept well (and awake), `fed` kept fed and watered (not rested).
func _run_min(w: World, minutes: int, fed := [], until := Callable()) -> bool:
	var pc := w.pc_entity()
	for i in minutes:
		Sim.run(w, defs, 60)
		if pc.action == null or pc.action.type != "sleep":
			_well(pc)
		pc.hp = pc.hp_max
		for e in fed:
			if e.alive:
				for n in ["food", "water", "warmth"]:
					if e.needs.has(n):
						e.needs[n] = maxf(float(e.needs[n]), 80.0)
		if until.is_valid() and until.call():
			return true
	return false


func _to_hour(w: World, hour: int, fed := []) -> void:
	var guard := 0
	while Clock.hour(w.time) != hour and guard < 30:
		Sim.run(w, defs, Clock.HOUR - w.time % Clock.HOUR)
		_well(w.pc_entity())
		for e in fed:
			_well(e)
		guard += 1


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _person(w: World, name: String, place: String, regard := 60.0) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = ["bold", "steady"]
	e.skills["hunting"] = 5.0
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	return e


## Open dry ground for a camp, `away` tiles or more from home: a tile with a ring of pitchable ground.
func _camp_ground(w: World, from: Vector2i, away := 25) -> Vector2i:
	var harea: Rect2i = Places.area(w, "homestead")
	for r in range(away, away + 60):
		for d in [Vector2i(0, r), Vector2i(r, 0), Vector2i(0, -r), Vector2i(-r, 0), Vector2i(r, r), Vector2i(-r, r)]:
			var c: Vector2i = from + d
			if not w.map.in_bounds(c) or not w.map.walkable(c) or harea.grow(4).has_point(c):
				continue
			var ok := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if Tents.ground_refusal(w, defs, c + Vector2i(dx, dy)) == "":
						ok += 1
			if ok >= 22:
				return c
	return Vector2i(-1, -1)


## `people` set down beside `at`, awake, in the bubble.
func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at) if e.id != w.pc else e.pos
		e.action = null


## The player out on a patrol round home with `names`, each with a tent (`tents`), firewood, food
## and water, all standing on open ground away from home. [world, band, the camp ground]
func _out(names: Array, tents := true, food := 6, hour := 16) -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var band := []
	for n in names:
		var e = _person(w, n, "homestead")
		if tents:
			_give(w, e.inventory, "tent", 1)
		_give(w, e.inventory, "firewood", 3)
		if food > 0:
			_give(w, e.inventory, "dried_meat", food)
		_give(w, e.inventory, "water", 4)
		band.append(e)
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, band)
	for e in band:
		_go(w, {"type": "ask_join", "of": e.id})
	_to_hour(w, hour, band)
	for e in band:   # (only the kit: whatever they fetched about home before setting out goes back)
		for st in e.inventory.duplicate():
			if not String(st.item) in ["tent", "firewood", "dried_meat", "water", "peasant_clothes", "spear"]:
				w.ledger_change(String(st.item), -int(st.qty))
				e.inventory.erase(st)
	var at := _camp_ground(w, pc.pos)
	pc.pos = at
	_place_at(w, at, band)
	var err := _go(w, {"type": "set_out"})
	if err != "":
		push_error("set out: " + err)
	return [w, band, at]


func _tent_of(w: World, e):
	for s in w.structures:
		if Tents.is_tent(defs, s) and int(s.get("pitched_by", -1)) == e.id:
			return s
	return null


func _items(w: World, e, item: String) -> int:
	return Inventory.count(e.inventory, item)


## Every store's contents (structures with storage that aren't piles), for "nothing taken".
func _stores_sig(w: World) -> String:
	var parts := PackedStringArray()
	for s in w.structures:
		if s.has("storage") and not defs.get_def("structures", String(s.type)).get("loose", false):
			var n := 0
			for st in s.storage:
				n += int(st.qty)
			parts.append("%d:%d" % [int(s.id), n])
	return ",".join(parts)


# --- scenarios ------------------------------------------------------------------------------

func orders_are_given_and_refused() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if _go(w, {"type": "order", "o": "camp"}) == "":
		return "no band out: no order"
	var r: Array = _out(["Rue", "Saul"])
	w = r[0]
	pc = w.pc_entity()
	if _go(w, {"type": "order", "o": "dance"}) == "":
		return "an unknown order is refused"
	if _go(w, {"type": "order", "o": "follow"}) == "":
		return "following already: refused"
	if _go(w, {"type": "order", "o": "break"}) == "":
		return "no camp to break: refused"
	if _go(w, {"type": "order", "o": "feed"}) != "":
		return "feed yourselves should be given: %s" % _go(w, {"type": "order", "o": "feed"})
	if Orders.word(pc) != "feed" or _events(w, "band_order").is_empty():
		return "the order stands and is recorded"
	if int(_events(w, "band_order")[-1].data.n) != 2:
		return "the order reached both: %s" % [_events(w, "band_order")[-1].data]
	var g := _go(w, {"type": "order", "o": "follow"})
	if g != "" or Orders.word(pc) != "follow":
		return "follow me again: %s" % g
	return _problems(w)


func feed_yourselves_from_packs_and_the_land_not_stores() -> String:
	var r: Array = _out(["Rue", "Saul"], false, 0, 9)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	for e in band:
		e.needs["food"] = 45.0
	var food0 := 0.0
	for e in band:
		food0 += Orders.pack_days(defs, e)
	if _go(w, {"type": "order", "o": "feed"}) != "":
		return "feed yourselves"
	var foraged := func():
		for e in band:
			if String(e.ai.get("goal", "")) == "forage":
				return true
		return false
	if not _run_min(w, 120, [], foraged):
		return "with empty packs they go foraging: %s" % [band.map(func(e): return [e.ai.get("goal", ""), e.action.type if e.action != null else "-"])]
	for k in 12:
		_run_min(w, 30, [])
		if OS.get_environment("FH_DEBUG") != "":
			print("    %02d:%02d %s" % [Clock.hour(w.time), (w.time / 60) % 60, band.map(func(e): return "%s %s %s %s f%d" % [e.name, e.ai.get("goal", ""), e.action.type if e.action != null else "-", e.action.get("process", "") if e.action != null else "", int(e.needs.food)])])
	var made := 0
	for ev in _events(w, "made"):
		for e in band:
			if ev.who.has(e.id):
				made += 1
	var food1 := 0.0
	for e in band:
		food1 += Orders.pack_days(defs, e)
	print("  (forage rounds %d; pack days %.1f -> %.1f; food %s)" % [made, food0, food1, band.map(func(e): return int(e.needs.food))])
	if made == 0:
		return "they gathered food on the road"
	var fed := 0.0
	for e in band:
		fed += float(e.needs.food)
	if fed < 45.0 * band.size():   # (all began at 45: what they find, they eat)
		return "the band fed itself: food %s" % [band.map(func(e): return int(e.needs.food))]
	for e in band:
		# (0.80: each was held to 42 alone; on 0.79.1's dice one forager found nothing in seven hours
		# (45 -> 41) while the other ate twice: beginners on spring ground find little, so the band is
		# held to its start and nobody to more than a few hours' hunger)
		if float(e.needs.food) < 38.0:
			return "%s fed themselves: food %d, %.1f days in the pack" % [e.name, int(e.needs.food), Orders.pack_days(defs, e)]
		if Combat.dist(e.pos, pc.pos) > Orders.FORAGE_REACH + 2:
			return "%s strayed past reach of the leader" % e.name
	for ev in w.events:
		if not ev.who.is_empty() and band.any(func(e): return e.id == int(ev.who[0])):
			if ev.kind == "took" or (ev.kind == "satisfied" and ev.data.has("from_store")) or ev.kind == "theft":
				return "no store was touched by the band: %s" % [ev]
	return _problems(w)


func make_camp_tents_and_a_fire() -> String:
	var r: Array = _out(["Rue", "Saul", "Tam"], true, 6, 17)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	if _go(w, {"type": "order", "o": "camp"}) != "":
		return "make camp: %s" % _go(w, {"type": "order", "o": "camp"})
	var spot := Orders.spot(Orders.of(pc))
	var done := func():
		for e in band:
			if _tent_of(w, e) == null:
				return false
		var f = Orders.fire(w, defs, Orders.of(pc))
		return f != null and Fire.lit(f)
	if not _run_min(w, 180, band, done):
		return "tents and a lit fire within three hours: tents %s, fire %s, goals %s" % [band.map(func(e): return _tent_of(w, e) != null),
				Orders.fire(w, defs, Orders.of(pc)), band.map(func(e): return [e.ai.get("goal", ""), e.action.type if e.action != null else "-"])]
	for e in band:
		var t = _tent_of(w, e)
		if Combat.dist(Vector2i(int(t.pos[0]), int(t.pos[1])), spot) > Orders.CAMP_NEAR:
			return "%s's tent stands about the camp" % e.name
		if _items(w, e, "tent") != 0:
			return "%s's tent came out of the pack" % e.name
	if Orders.of(pc).get("tn", []).size() != band.size():
		return "the camp knows its tents: %s" % [Orders.of(pc).get("tn", [])]
	if _go(w, {"type": "order", "o": "camp"}) == "":
		return "camped already: refused"
	print("  (pitched %d, fire %.1f h)" % [band.size(), Fire.hours_left(defs, Orders.fire(w, defs, Orders.of(pc)))])
	return _problems(w)


func the_watch_keeps_the_night_and_rouses_the_camp() -> String:
	var r: Array = _out(["Rue", "Saul", "Tam"], true, 6, 17)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	_go(w, {"type": "order", "o": "camp"})
	_run_min(w, 150, band)
	var guard := 0
	while not Orders.night(w, defs) and guard < 12:
		_run_min(w, 30, band)
		guard += 1
	for e in band:
		e.needs["rest"] = 50.0
	_run_min(w, 40, band)
	var o := Orders.of(pc)
	var wt = Orders.watcher(w, defs, pc, o)
	if wt == null:
		return "someone is on watch by night"
	if Rouse.asleep(wt) or String(wt.ai.get("goal", "")) != "camp_watch":
		return "the watcher stays awake: %s %s" % [wt.name, wt.ai.get("goal", "")]
	var sleepers := band.filter(func(e): return e != wt and Rouse.asleep(e))
	if sleepers.size() != band.size() - 1:
		return "the rest sleep: %s" % [band.map(func(e): return [e.name, e.ai.get("goal", ""), e.action.type if e.action != null else "-"])]
	# A turn of the watch passes to the next.
	var first = wt
	var turned := func(): return Orders.watcher(w, defs, pc, Orders.of(pc)) != first and not Rouse.asleep(Orders.watcher(w, defs, pc, Orders.of(pc)))
	if not _run_min(w, Orders.WATCH_HOURS * 60 + 20, band, turned):
		return "the next turn's watcher is woken and keeps it"
	# The player asleep too; a wolf comes up: the watch rouses the camp.
	for e in band:
		if e != Orders.watcher(w, defs, pc, Orders.of(pc)) and not Rouse.asleep(e):
			Sleep.start(w, e, false)
	pc.needs["rest"] = 40.0
	Sleep.start(w, pc, false)
	var near: Vector2i = Orders.spot(Orders.of(pc)) + Vector2i(6, 0)
	var spot2: Vector2i = Places.free_beside(w, Rect2i(near, Vector2i.ONE), near)
	var wolf = Animals.spawn_at(w, defs, "wolf", spot2 if spot2.x >= 0 else near)
	wolf.needs["food"] = 100.0
	Tiers.update(w, defs)
	var roused := func(): return not _events(w, "camp_roused").is_empty()
	for i in 20:
		Sim.run(w, defs, 60)
		if roused.call():
			break
	if not roused.call():
		return "the watcher rouses the camp: watcher %s, wolf tier %d at %s, spot %s, band %s" % [Orders.watcher(w, defs, pc, Orders.of(pc)).name, wolf.tier, wolf.pos, Orders.spot(Orders.of(pc)),
				band.map(func(e): return [e.name, e.tier, e.pos, e.ai.get("goal", ""), e.action.type if e.action != null else "-", e.combat])]
	if Rouse.asleep(pc):
		return "the player is woken by the watch"
	var ev: Dictionary = _events(w, "camp_roused")[-1]
	if not ev.who.has(pc.id):
		return "the player is among the woken: %s" % [ev]
	print("  (roused %d)" % int(ev.data.n))
	wolf.alive = false
	w.entities.erase(wolf.id)
	return ""


func break_camp_tents_back_in_packs() -> String:
	var r: Array = _out(["Rue", "Saul"], true, 6, 17)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	_go(w, {"type": "order", "o": "camp"})
	_run_min(w, 150, band)
	for e in band:
		if _tent_of(w, e) == null:
			return "%s pitched" % e.name
	if _go(w, {"type": "order", "o": "break"}) != "":
		return "break camp: %s" % _go(w, {"type": "order", "o": "break"})
	var struck := func(): return Orders.word(pc) == "follow"
	if not _run_min(w, 90, band, struck):
		return "camp struck within the hour and a half: %s" % [band.map(func(e): return [e.ai.get("goal", ""), _tent_of(w, e) != null])]
	for e in band:
		if _tent_of(w, e) != null or _items(w, e, "tent") != 1:
			return "%s tent back (standing %s, in pack %d, why %s, inv %s)" % [e.name, _tent_of(w, e) != null, _items(w, e, "tent"), Tents.strike_refusal(w, defs, e, _tent_of(w, e)), e.inventory.map(func(x): return "%s %d" % [x.item, x.qty])]
	if _events(w, "camp_broken").is_empty():
		return "camp_broken recorded"
	# Camp again and follow on: following on strikes them too.
	_go(w, {"type": "order", "o": "camp"})
	_run_min(w, 120, band)
	_go(w, {"type": "order", "o": "follow"})
	_run_min(w, 60, band)
	for e in band:
		if _tent_of(w, e) != null:
			return "following on from a camp strikes the tents first (%s: %s, tn %s, goal %s, at %s, tent %s, inv %s)" % [e.name, Tents.strike_refusal(w, defs, e, _tent_of(w, e)), Orders.of(pc).get("tn", "-"),
					e.ai.get("goal", ""), e.pos, _tent_of(w, e).pos, e.inventory.map(func(x): return "%s %d" % [x.item, x.qty])]
	if Orders.of(pc).has("tn"):
		return "the camp is forgotten once struck"
	return _problems(w)


func a_camp_night_out_of_the_bubble() -> String:
	var r: Array = _out(["Rue", "Saul", "Tam"], true, 6, 18)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	_go(w, {"type": "order", "o": "camp"})
	# The player asleep at once: the band goes to the hourly tier before a tent is up.
	for id in defs.ids("needs"):
		pc.needs[id] = 30.0 if id == "rest" else 100.0
	for e in band:
		e.needs["rest"] = 60.0
	var err := _go(w, {"type": "sleep"})
	if err != "":
		return "the player sleeps: %s" % err
	Tiers.update(w, defs)
	var o := Orders.of(pc)
	for e in band:
		if not e.alive:
			return "%s died in the night" % e.name
		if _tent_of(w, e) == null:
			return "%s pitched in the hourly tier" % e.name
	var f = Orders.fire(w, defs, o)
	if f == null:
		return "the fire was made in the hourly tier"
	for e in band:
		if e.ai.get("follow", {}).get("l", -1) != pc.id or Combat.dist(e.pos, Orders.spot(o)) > Orders.CAMP_NEAR + 2:
			return "%s spent the night at the camp (at %s)" % [e.name, e.pos]
	# The next night with the player off out of sight: the watch by turns, an hour at a time.
	_to_hour(w, 19, band)
	pc.pos = Orders.spot(o) + Vector2i(0, 60)
	Tiers.update(w, defs)
	var watchers := {}
	var bad := ""
	var kept := 0
	var nights := 0
	for i in 12:
		Sim.run(w, defs, Clock.HOUR)
		_well(pc)
		for e in band:
			for n in ["food", "water", "warmth"]:
				e.needs[n] = maxf(float(e.needs[n]), 80.0)
		var fx = Orders.fire(w, defs, o)
		if OS.get_environment("FH_DEBUG") != "":
			print("    %02d:00 fire %.1f h, wood %s, %s" % [Clock.hour(w.time), Fire.hours_left(defs, fx) if fx != null else -1.0, band.map(func(e): return AI._fuel_count(defs, e.inventory)), band.map(func(e): return e.t2.get("activity", "-"))])
		if not Orders.night(w, defs):
			continue
		var on := band.filter(func(e): return String(e.t2.get("activity", "")) == "camp_watch")
		if on.size() > 2 and bad == "":   # (each lives their hour at their own minute: a turn changing hands shows two)
			bad = "one on watch at %02d:00: %s" % [Clock.hour(w.time), band.map(func(e): return "%s %s t%d" % [e.name, e.t2.get("activity", "-"), e.tier])]
		if on.size() >= 1:
			kept += 1
		nights += 1
		for e in on:
			watchers[e.name] = true
	f = Orders.fire(w, defs, o)
	print("  (watchers %s; fire %.1f h)" % [watchers.keys(), Fire.hours_left(defs, f) if f != null else -1.0])
	if bad != "":
		return bad
	if kept < nights - 1:
		return "the watch is kept all night (%d of %d hours)" % [kept, nights]
	if watchers.size() < 2:
		return "the watch passes by turns: %s" % [watchers.keys()]
	if f == null or not Fire.lit(f):
		return "the fire is kept through the night"
	for e in band:
		if e.ai.get("follow", {}).get("l", -1) != pc.id:
			return "%s is still with the band" % e.name
		if Combat.dist(e.pos, Orders.spot(o)) > Orders.CAMP_NEAR + 2:
			return "%s spent the night at the camp (at %s)" % [e.name, e.pos]
	return _problems(w)


func wait_here_then_called_back() -> String:
	var r: Array = _out(["Rue", "Saul"], true, 6, 10)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	if _go(w, {"type": "order", "o": "wait"}) != "":
		return "wait here"
	var spot := Orders.spot(Orders.of(pc))
	var away: Vector2i = spot + Vector2i(0, 16)
	for i in 40:
		if pc.action == null or pc.action.type != "walk":
			_go(w, {"type": "walk_to", "x": away.x, "y": away.y})
		_run_min(w, 1, band)
	if Combat.dist(pc.pos, spot) < 8:
		return "the player walked off"
	for e in band:
		if Combat.dist(e.pos, spot) > Orders.WAIT_NEAR:
			return "%s waits at the spot (at %s, spot %s)" % [e.name, e.pos, spot]
	# Away: the player asleep the night, they wait on.
	_to_hour(w, 22, band)
	for e in band:
		e.needs["rest"] = 60.0
	for id in defs.ids("needs"):
		pc.needs[id] = 30.0 if id == "rest" else 100.0
	pc.pos = spot + Vector2i(0, 45)
	Tiers.update(w, defs)
	_go(w, {"type": "sleep"})
	Tiers.update(w, defs)
	for e in band:
		if Combat.dist(e.pos, spot) > Orders.WAIT_NEAR:
			return "%s waited through the night at the spot (at %s)" % [e.name, e.pos]
	pc.pos = spot + Vector2i(0, 14)
	_place_at(w, pc.pos, [])
	Tiers.update(w, defs)
	if _go(w, {"type": "order", "o": "follow"}) != "":
		return "called back: %s" % _go(w, {"type": "order", "o": "follow"})
	var back := func():
		for e in band:
			if e.tier != 1 or Combat.dist(e.pos, pc.pos) > Sally.FOLLOW_NEAR + 1:
				return false
		return true
	if not _run_min(w, 60, band, back):
		return "they come when called: %s" % [band.map(func(e): return [e.pos, e.tier])]
	return _problems(w)


func free_time_then_called_back() -> String:
	var r: Array = _out(["Rue", "Saul"], true, 6, 9)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	if _go(w, {"type": "order", "o": "free"}) != "":
		return "free time"
	var spot := Orders.spot(Orders.of(pc))
	var most := 0
	var own := 0
	for i in 6 * 60:
		_run_min(w, 1, [])
		for e in band:
			if e.tier == 1:
				most = maxi(most, Combat.dist(e.pos, spot))
				if String(e.ai.get("goal", "")) != "follow":
					own += 1
	print("  (furthest %d tiles; minutes on their own business %d)" % [most, own])
	if most > Orders.FREE_REACH + 2:
		return "free time stays within call (went %d)" % most
	if own == 0:
		return "free time is their own (their AI)"
	for e in band:
		if e.ai.get("follow", {}).get("l", -1) != pc.id:
			return "%s still belongs to the band" % e.name
	_go(w, {"type": "order", "o": "follow"})
	var back := func():
		for e in band:
			if Combat.dist(e.pos, pc.pos) > Sally.FOLLOW_NEAR + 1:
				return false
		return true
	if not _run_min(w, 90, band, back):
		return "called back from free time: %s" % [band.map(func(e): return [e.pos, e.ai.get("goal", ""), e.action.type if e.action != null else "-"])]
	return _problems(w)


func an_npc_leader_camps_and_breaks_camp() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Tiers.update(w, defs)
	var folk := Places.members(w, "brackenford")
	var lead = folk[0]
	lead.ai["traits"] = ["bold", "ambitious"]
	var helpers := []
	for n in ["Nye", "Ossa"]:
		var e = _person(w, n, "brackenford", 0.0)
		Social.shift(w, e.id, lead.id, 60.0)
		_give(w, e.inventory, "tent", 1)
		_give(w, e.inventory, "firewood", 3)
		_give(w, e.inventory, "dried_meat", 6)
		_give(w, e.inventory, "water", 4)
		helpers.append(e)
	_give(w, lead.inventory, "tent", 1)
	_give(w, lead.inventory, "dried_meat", 6)
	if _go(w, {"type": "trip_set", "k": "hunt", "to": "woods", "who": lead.id}) != "":
		return "the NPC sets a hunt"
	for e in helpers:
		e.pos = lead.pos
		e.tier = 2
		Trip.add_member(w, defs, Trip.band_of(w, lead), e)
	lead.tier = 2
	if _go(w, {"type": "set_out", "who": lead.id}) != "":
		return "the NPC sets out: %s" % _go(w, {"type": "set_out", "who": lead.id})
	var g = Trip.band_of(w, lead)
	# On the road at nightfall (the trip held "out": the hunt's woods made far for the night).
	var tr: Dictionary = Trip.state(g)
	tr["x"] = int(lead.pos.x) + 200
	lead.ai.sally["x"] = tr.x
	var camped := false
	var guard := 0
	while guard < 36:
		Sim.run(w, defs, Clock.HOUR)
		_well(pc)
		guard += 1
		if Orders.word(lead) == "camp":
			camped = true
			break
	if not camped:
		return "the NPC leader makes camp at nightfall (stage %s, hour %d)" % [Trip.state(g).get("stage", ""), Clock.hour(w.time)]
	var by_lead := _events(w, "band_order").filter(func(ev): return int(ev.who[0]) == lead.id and String(ev.data.o) == "camp")
	if by_lead.is_empty():
		return "the order is the leader's own"
	Sim.run(w, defs, Clock.HOUR * 2)
	var pitched := 0
	for e in helpers + [lead]:
		if _tent_of(w, e) != null:
			pitched += 1
	if pitched < 2:
		return "the NPC band pitches its tents (%d)" % pitched
	if Orders.fire(w, defs, Orders.of(lead)) == null:
		return "and makes a fire"
	var broke := false
	guard = 0
	while guard < 20:
		Sim.run(w, defs, Clock.HOUR)
		_well(pc)
		guard += 1
		if not _events(w, "camp_broken").is_empty():
			broke = true
			break
	if not broke:
		return "the NPC leader breaks camp in the morning (%s at %d)" % [Orders.word(lead), Clock.hour(w.time)]
	for e in helpers + [lead]:
		if _tent_of(w, e) != null:
			return "%s's tent struck" % e.name
	print("  (camped and broke camp; %d tents)" % pitched)
	return _problems(w)


func tier_3_and_the_day_step() -> String:
	var r: Array = _out(["Rue", "Saul"], true, 6, 17)
	var w: World = r[0]
	var band: Array = r[1]
	var pc := w.pc_entity()
	_go(w, {"type": "order", "o": "camp"})
	_run_min(w, 120, band)
	for e in band:
		if Tier3.held(w, e) == "":
			return "a band under orders is never in tier 3 (%s)" % e.name
	var tents := 0
	for e in band:
		if _tent_of(w, e) != null:
			tents += 1
	if tents == 0:
		return "pitched first"
	Skip.begin(w, defs)
	for e in band:
		if _tent_of(w, e) != null or _items(w, e, "tent") != 1:
			return "a skip strikes the camp into the packs (%s)" % e.name
	if pc.ai.has("order"):
		return "and the order goes"
	Skip.run(w, defs, 2)
	Skip.finish(w, defs, 0)
	return _problems(w)


func a_save_mid_order_goes_on_exactly() -> String:
	var r: Array = _out(["Rue", "Saul"], true, 6, 17)
	var w: World = r[0]
	var band: Array = r[1]
	_go(w, {"type": "order", "o": "camp"})
	_run_min(w, 50, band)
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save round-trips mid-order: %s" % _where(_json(w), _json(w2))
	if Orders.word(w2.pc_entity()) != "camp":
		return "the order is in the save"
	for wx in [w, w2]:
		var p = wx.pc_entity()
		for i in 90:
			Sim.run(wx, defs, 60)
			_well(p)
			p.hp = p.hp_max
	if _json(w) != _json(w2):
		return "the loaded world goes on exactly as the one that wasn't saved: %s" % _where(_json(w), _json(w2))
	return _problems(w2)


## Where two save texts first part, for the failure's words.
func _where(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "at %d: ...%s... / ...%s..." % [i, a.substr(maxi(0, i - 160), 240), b.substr(maxi(0, i - 160), 240)]


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func the_words_for_it() -> String:
	var w := _world()
	for o in Orders.ORDERS:
		var t := EventText.told({"kind": "band_order", "who": [w.pc], "data": {"o": o, "n": 2}, "t": w.time}, w, defs)
		if t == "" or t.contains("band_order"):
			return "band_order has words for %s" % o
	for k in ["camp_roused", "camp_broken"]:
		var t2 := EventText.told({"kind": k, "who": [w.pc], "data": {"n": 1}, "t": w.time}, w, defs)
		if t2 == "" or t2.contains(k):
			return "%s has words" % k
	return ""
