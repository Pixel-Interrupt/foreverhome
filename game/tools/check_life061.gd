extends SceneTree
## 0.61: households (CLAUDE.md "0.61: households"). Three of the player's decisions:
##  1. "Put away where it belongs" reaches only the stores near you (Buildings.PUT_AWAY_REACH):
##     what belongs further off stays in the pack and the words say where it belongs; a hut
##     beside you takes what belongs in the hut by your bed.
##  2. Villagers stitch pelts (systems/home_crafts.gd, stitch_pelts' `villagers_keep`): four
##     pelts in the stores and fewer than four hides, in the bubble, the hourly tier and the day
##     step, through the ledger; never the player's hands, never past the keep.
##  3. A pen's room holds for its own kind: young are born, chicks hatch and strays are claimed
##     only while the kind's own pen has room (Pens.room_left), not another kind's.
## tests/test_life061.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_life061.gd -- [--playtest /abs/world12.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Pens := preload("res://sim/systems/pens.gd")
const Args := preload("res://tools/args.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const UTC := "2026-11-28T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var names := ["put_away_reaches_only_stores_near_you", "a_hut_beside_you_takes_the_huts_share", "nothing_near_says_where_it_belongs",
			"pelts_wanted_only_short_of_hides", "villagers_stitch_in_the_bubble", "the_hourly_tier_stitches", "the_day_step_stitches",
			"a_full_pen_breeds_no_more_beside_a_roomy_one", "chicks_only_as_many_as_the_pen_has_room", "no_stray_is_claimed_into_a_full_pen",
			"playtest_pens"]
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
			w.entities[id].ai["offered_at"] = w.time   # (no offers)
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


## The player's pack emptied (the kit through the ledger): only what a scenario gives.
func _empty_pack(w: World, e) -> void:
	for st in e.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory = []


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A free spot at home at least `apart` tiles from `from` (or anywhere, -1), and `type` built there.
func _build(w: World, type: String, from := Vector2i(-1, -1), apart := -1) -> Dictionary:
	var home: Rect2i = Places.area(w, "homestead")
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			if apart >= 0 and maxi(absi(x - from.x), absi(y - from.y)) < apart:
				continue
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _made(w: World, pid: String, since: int) -> int:
	var n := 0
	for ev in w.events:
		if ev.kind == "made" and int(ev.t) >= since and String(ev.data.get("process", "")) == pid:
			n += 1
	return n


## Eastmere's stores with pelts and no hides, its larder and woodpile full (nothing pressing).
func _eastmere_with_pelts(w: World, pelts: int) -> Dictionary:
	var home: Rect2i = Places.area(w, "eastmere")
	_clear(w, home, "hide")
	_clear(w, home, "rabbit_pelt")
	var wynn = _who(w, "Wynn")
	var store = Places.store(w, defs, wynn, home)
	_give(w, store.storage, "rabbit_pelt", pelts)
	_give(w, store.storage, "dried_berries", 400)
	_give(w, store.storage, "firewood", 80)
	_give(w, store.storage, "water", 20)
	# 0.68: a household keeps a hide purse made (gear068: `villagers_keep` 1 on sew_hide_purse), cut
	# from a hide; one put by already, so the hides counted here are the pelts' alone
	_give(w, store.storage, "hide_purse", 1)
	return {"home": home, "wynn": wynn, "store": store}


func _count_home(w: World, home: Rect2i, item: String, folk: Array) -> int:
	var n := Inventory.count(Places.stock(w, defs, home), item)
	for o in folk:
		n += Inventory.count(o.inventory, item)
	return n


# --- 1. Put away, near stores only ----------------------------------------------------------------

func put_away_reaches_only_stores_near_you() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "homestead")
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var hp := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	var forge := _build(w, "forge", hp, 10)
	if forge.is_empty():
		return "room for a forge ten tiles from the hut"
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	if Buildings.in_reach(defs, forge, pc.pos):
		return "the forge should be out of reach from the hut (%d tiles)" % Buildings.tiles_to(defs, forge, pc.pos)
	_give(w, pc.inventory, "iron_ore", 6)
	_give(w, pc.inventory, "water", 3)
	var why := Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	if why != "":
		return "at the hut with water to put away: %s" % why
	if Inventory.count(pc.inventory, "water") != 0 or Inventory.count(hut.storage, "water") < 3:
		return "the water into the hut beside you"
	if Inventory.count(forge.storage, "iron_ore") != 0 or Inventory.count(pc.inventory, "iron_ore") != 6:
		return "the ore stays in the pack: the forge is %d tiles off (it holds %d)" % [Buildings.tiles_to(defs, forge, pc.pos), Inventory.count(forge.storage, "iron_ore")]
	var plan := Buildings.put_away_plan(w, defs, pc)
	if plan.size() != 1 or plan[0].to != null or plan[0].belongs != forge:
		return "the plan says the ore belongs in the forge, out of reach: %s" % [plan]
	# beside the forge (within reach), it goes in
	pc.pos = Places.beside(w, defs, forge, pc.pos)
	why = Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	if why != "" or Inventory.count(forge.storage, "iron_ore") != 6:
		return "beside the forge the ore goes in (%s)" % why
	return _problems(w)


func a_hut_beside_you_takes_the_huts_share() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "homestead")
	var pc := w.pc_entity()
	var bed_hut = Places.store(w, defs, pc, home)
	var hp := Vector2i(int(bed_hut.pos[0]), int(bed_hut.pos[1]))
	var hut2 := _build(w, "hut", hp, 10)
	if hut2.is_empty():
		return "room for a second hut"
	pc.pos = Places.beside(w, defs, hut2, Vector2i(int(hut2.pos[0]), int(hut2.pos[1])))
	if Buildings.in_reach(defs, bed_hut, pc.pos):
		return "the bed's hut should be out of reach"
	_empty_pack(w, pc)
	_give(w, pc.inventory, "berries", 5)
	var had := Inventory.count(hut2.storage, "berries")
	var want = Places.store_for(w, defs, pc, home, "berries")
	if want != bed_hut:
		return "berries belong in the hut by the bed first (%s)" % [want]
	var why := Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	if why != "" or Inventory.count(hut2.storage, "berries") != had + 5:
		return "the hut beside you takes them (%s; %s)" % [why, hut2.storage]
	return _problems(w)


func nothing_near_says_where_it_belongs() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "homestead")
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var forge := _build(w, "forge", Vector2i(int(hut.pos[0]), int(hut.pos[1])), 10)
	if forge.is_empty():
		return "room for a forge"
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	_empty_pack(w, pc)
	_give(w, pc.inventory, "iron_ore", 4)
	var why := Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	print("  " + why)
	if why == "" or not "forge" in why or not "tiles" in why or not "iron ore" in why:
		return "a refusal that says the ore belongs in the forge and how far: '%s'" % why
	if Inventory.count(pc.inventory, "iron_ore") != 4:
		return "nothing moved"
	return _problems(w)


# --- 2. Villagers stitch pelts --------------------------------------------------------------------

func pelts_wanted_only_short_of_hides() -> String:
	var w := _world()
	var e := _eastmere_with_pelts(w, 8)
	var pri: Dictionary = Priorities.of(w, defs, e.wynn)
	if not pri.has("home_craft") or String(pri.home_craft.pid) != "stitch_pelts":
		return "eight pelts and no hides: a want to stitch them (%s)" % [pri.get("home_craft")]
	if HomeCrafts.job(w, defs, e.wynn, pri).is_empty():
		return "Wynn has the job"
	if not HomeCrafts.job(w, defs, w.pc_entity(), pri).is_empty():
		return "never the player's hands"
	_give(w, e.store.storage, "hide", 4)
	w.time += Clock.HOUR   # (Priorities is kept an hour)
	if String(Priorities.of(w, defs, e.wynn).get("home_craft", {}).get("pid", "")) == "stitch_pelts":
		return "four hides put by: no want to stitch (%s)" % [Priorities.of(w, defs, e.wynn).get("home_craft")]
	var w2 := _world()
	_eastmere_with_pelts(w2, 3)
	if Priorities.of(w2, defs, _who(w2, "Wynn")).has("home_craft"):
		return "three pelts aren't a hide"
	return ""


func villagers_stitch_in_the_bubble() -> String:
	var w := _world()
	var e := _eastmere_with_pelts(w, 8)
	var pc := w.pc_entity()
	pc.pos = Vector2i(318, 126)
	Tiers.update(w, defs)
	var folk: Array = Places.members(w, "eastmere")
	var t0 := w.time
	var start := _count_home(w, e.home, "rabbit_pelt", folk)
	for h in 48:
		Sim.run(w, defs, Clock.HOUR)
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		for o in folk:
			if o.alive:
				for nd in ["food", "water"]:
					o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		if _made(w, "stitch_pelts", t0) >= 1 and Inventory.count(Places.stock(w, defs, e.home), "hide") >= 1:
			break
	var rounds := _made(w, "stitch_pelts", t0)
	var used := start - _count_home(w, e.home, "rabbit_pelt", folk)
	print("  rounds %d, pelts used %d, hides at home %d (carried %d)" % [rounds, used, Inventory.count(Places.stock(w, defs, e.home), "hide"), _count_home(w, e.home, "hide", folk) - Inventory.count(Places.stock(w, defs, e.home), "hide")])
	if rounds < 1:
		var goals := folk.map(func(o): return "%s %s" % [o.name, o.ai.get("goal", "")])
		return "two days in the bubble and nobody stitched: %s; want %s" % [goals, Priorities.of(w, defs, e.wynn).get("home_craft")]
	if used > 4 * rounds or used < 3 * rounds:   # (0.70: a round may save a pelt by the stitcher's skill, Quality.spend_inputs: the world's draws decide)
		return "four pelts a round: %d for %d" % [used, rounds]
	if Inventory.count(Places.stock(w, defs, e.home), "hide") < 1:
		return "the hide goes into a store at home"
	return _problems(w)


func the_hourly_tier_stitches() -> String:
	var w := _world()
	var e := _eastmere_with_pelts(w, 12)
	Tiers.update(w, defs)
	var wynn = e.wynn
	if wynn.tier < 2:
		return "Wynn should be away (tier %d)" % wynn.tier
	var j := HomeCrafts.job(w, defs, wynn, Priorities.of(w, defs, wynn))
	if j.is_empty():
		return "Wynn has a job away"
	var t0 := w.time
	for h in 2:
		HomeCrafts.act_away(w, defs, wynn, j)
		w.time += Clock.HOUR
	if _made(w, "stitch_pelts", t0) != 1 or Inventory.count(e.store.storage, "rabbit_pelt") != 8:
		return "two hours away stitch a round (an hour and a half) from the store (pelts left %d)" % Inventory.count(e.store.storage, "rabbit_pelt")
	if Inventory.count(wynn.inventory, "hide") > 0:
		return "the hide goes into the store"
	# and the hourly step chooses it itself (an option with no arm would be an idle hour)
	var goals := []
	var chose := false
	for h in 48:
		Tiers.step(w, defs, wynn)
		goals.append(String(wynn.ai.get("goal", "")))
		if goals[-1] == HomeCrafts.GOAL:
			chose = true
			break
		w.time += Clock.HOUR
	if not chose:
		return "the hourly tier never chose it: %s (want %s)" % [goals, Priorities.of(w, defs, wynn).get("home_craft")]
	return _problems(w)


func the_day_step_stitches() -> String:
	var w := _world()
	var e := _eastmere_with_pelts(w, 12)
	_give(w, e.store.storage, "hide", 2)
	_give(w, e.store.storage, "leather", 2)   # 0.86: leather put by, so nobody tans a hide (tan_hide's villagers_keep): the stitching is what this holds to
	var folk: Array = Places.members(w, "eastmere")
	var t0 := w.time
	w.skipping = true
	# 0.80.1: no far trader in these three days. The day step's trader is a chance a day, and one
	# that calls at Eastmere buys half of what it has of a thing it values (Far._deal_at). Since
	# 0.78 (Culture War: traders x Culture.trader_mult, and every draw after moved) one comes here
	# on day 3 and takes two of the four hides: a deal, not a stitching fault. The stitching is
	# what this holds to.
	var tchance = defs.config.far.trader.chance_per_day
	defs.config.far.trader.chance_per_day = 0.0
	for d in 3:
		Chronicle.run_days(w, defs, 1)
	defs.config.far.trader.chance_per_day = tchance
	var rounds := _made(w, "stitch_pelts", t0)
	var hides := _count_home(w, e.home, "hide", folk)
	print("  rounds %d, pelts left %d, hides %d" % [rounds, _count_home(w, e.home, "rabbit_pelt", folk), hides])
	if rounds < 1:
		return "three days of the day step and no stitching"
	# 0.92: pelts may come in meanwhile (a snared rabbit, a round home with one, one saved by the craft):
	# counted from the log, the stitching must have used four a round of the rest
	var came := 0
	for ev in w.events:
		if int(ev.t) < t0:
			continue
		if String(ev.kind) == "made" and ev.data.get("made", {}) is Dictionary:
			came += int(ev.data.made.get("rabbit_pelt", 0))
			if String(ev.data.get("saved", "")) == "rabbit_pelt":
				came += 1   # (0.31: a craft now and then saves an input)
		elif String(ev.kind) in ["round_back", "trip_over"] and ev.data.get("items", {}) is Dictionary:
			came += int(ev.data.items.get("rabbit_pelt", 0))
	var left := _count_home(w, e.home, "rabbit_pelt", folk)
	if left < 12 - 4 * rounds or left > 12 - 4 * rounds + came:
		return "four pelts a round (%d rounds, %d left, %d came in)" % [rounds, left, came]
	# (1.6: what somebody made of a hide meanwhile, a belt, was one of the four)
	var went := 0
	for ev in w.events:
		if int(ev.t) >= t0 and String(ev.kind) == "made" and defs.has("processes", String(ev.data.get("process", ""))):
			for i in defs.get_def("processes", String(ev.data.process)).get("inputs", []):
				went += int(i.qty) if String(i.item) == "hide" else 0
	if hides > 4 or (hides + went < 4 and _count_home(w, e.home, "rabbit_pelt", folk) >= 4):
		return "stitched up to four hides, no further (and not short of four with four pelts left)"
	return _problems(w)


# --- 3. Room in a pen, for its own kind -----------------------------------------------------------

## Brackenford with its pen filled with goats to its room, a second pen apart standing empty.
func _two_pens(w: World) -> Dictionary:
	var place := "brackenford"
	var home: Rect2i = Places.area(w, place)
	var p := Pens.plan(w, defs, place)
	if p.groups.is_empty():
		return {}
	var g: Dictionary = p.groups[0]
	var pen: Dictionary = g.structs[0]
	var room := int(g.room)
	var used := int(g.used)
	while used < room:
		Livestock.keep(w, defs, "goat", place, Livestock.pen_tile(w, defs, pen, Vector2i(int(pen.pos[0]), int(pen.pos[1]))), 2)
		used += Pens.room_of(defs, "goat")
	Pens.forget(w, place)
	var at := Pens.site(w, defs, home, Pens.plan(w, defs, place), 0, false)
	if at.x < 0:
		return {}
	var other := w.add_structure(defs, "pen", at)
	Pens.forget(w, place)
	return {"place": place, "pen": pen, "other": other}


func a_full_pen_breeds_no_more_beside_a_roomy_one() -> String:
	var w := _world()
	var t := _two_pens(w)
	if t.is_empty():
		return "Brackenford's pen and room for another"
	var p := Pens.plan(w, defs, t.place)
	var gi = p.assign.get("goat")
	if gi == null or p.of.get(int(t.pen.id)) != gi:
		return "the goats keep to their pen: %s" % [p.assign]
	var left := Pens.room_left(w, defs, t.place, "goat")
	var br := Pens.breed_room(w, defs, t.place, "goat")
	print("  goats' pen %s of %s; room left for a goat %d, breed room %.2f; a new kind's room %d" % [p.groups[gi].used, p.groups[gi].room, left, br, Pens.room_left(w, defs, t.place, "sheep")])
	if br > 0.0:
		return "the goats' own pen is full: no kids however empty the other pen (breed room %.2f)" % br
	if Pens.room_left(w, defs, t.place, "sheep") < 16:   # (1.5: a pen on plain grass gives 16)
		return "a kind not kept there yet has the empty pen's room"
	# a kid of a kind with room is set down in its kind's pen
	var spot := Livestock.herd_spot(w, defs, t.place, Vector2i(int(t.other.pos[0]), int(t.other.pos[1])), "goat")
	if Livestock.pen_at(w, defs, spot) == t.other:
		return "a goat's young goes to the goats' pen, not the nearest"
	return _problems(w)


func chicks_only_as_many_as_the_pen_has_room() -> String:
	var hb: Dictionary = defs.get_def("animals", "hen").livestock.hatches.duplicate()
	hb["max_flock"] = 40   # (the flock's own limit out of the way: the pen's room is what's held)
	hb["clutch"] = 8
	var worst := 0
	var room_hens := 0
	var flock_room := 0
	for trial in 4:
		var w := _world(7 + trial)
		var place := "brackenford"
		var hens := Livestock.owned(w, place).filter(func(a): return String(a.animal) == "hen" and not Livestock.young(w, a))
		var p := Pens.plan(w, defs, place)
		if hens.is_empty() or p.groups.is_empty() or p.assign.get("hen") == null:
			return "Brackenford's hens and pen"
		var hen = hens[0]
		var pen: Dictionary = p.groups[p.assign.hen].structs[0]
		var pp := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
		while Pens.room_left(w, defs, place, "hen") >= 6:   # (goats in the hens' pen: room left for two to five hens)
			Livestock.keep(w, defs, "goat", place, Livestock.pen_tile(w, defs, pen, pp), 2)
			Pens.forget(w, place)
		room_hens = Pens.room_left(w, defs, place, "hen") / Pens.room_of(defs, "hen")
		flock_room = int(hb.max_flock) - Livestock.owned(w, place).filter(func(a): return String(a.animal) == "hen").size()
		var at := Places.free_beside(w, Rect2i(pp, Vector2i(3, 3)), pp)
		var nest := w.add_structure(defs, String(hb.nest), at)
		_give(w, nest.storage, String(hb.item), int(hb.clutch))
		var before := Livestock.owned(w, place).filter(func(a): return String(a.animal) == "hen").size()
		Livestock._hatch(w, defs, nest, hen, "hen", hb)
		var chicks := Livestock.owned(w, place).filter(func(a): return String(a.animal) == "hen").size() - before
		worst = maxi(worst, chicks)
		var pr := _problems(w)
		if pr != "":
			return pr
	print("  room in the pen for %d hens (the flock's own limit %d); most chicks from a clutch of %d: %d" % [room_hens, flock_room, int(hb.clutch), worst])
	if room_hens < 2 or room_hens > 5 or flock_room <= room_hens:
		return "the scenario: two to five hens' room in the pen, more under the flock's limit (%d, %d)" % [room_hens, flock_room]
	if worst > room_hens:
		return "no more chicks than the pen has room for (%d > %d)" % [worst, room_hens]
	return ""


func no_stray_is_claimed_into_a_full_pen() -> String:
	var w := _world()
	for m in Places.members(w, "brackenford"):   # (Brackenford emptied: its goats nobody's)
		Lazy.l("res://sim/systems/needs.gd").die(w, defs, m)
	var east := "eastmere"
	var home: Rect2i = Places.area(w, east)
	var p := Pens.plan(w, defs, east)
	if p.groups.is_empty():
		return "Eastmere's pen"
	var pen: Dictionary = p.groups[0].structs[0]
	var pp := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
	while Pens.room_left(w, defs, east, "sheep") > 0:   # (its sheep pen full to its hurdles)
		Livestock.keep(w, defs, "sheep", east, Livestock.pen_tile(w, defs, pen, pp), 2)
		Pens.forget(w, east)
	for m in Places.members(w, east):
		m.skills["animal_handling"] = 30.0
		m.tier = 2
	var goat = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")[0]
	var near := Vector2i(home.position.x - 10, home.get_center().y)
	goat.pos = Places.free_beside(w, Rect2i(near, Vector2i.ONE), near)
	goat.tier = 2
	goat.needs["food"] = 5.0   # (hungry: as easy to lure as it gets)
	if not Livestock.keeperless(w, defs, goat):
		return "the goat is nobody's"
	print("  Eastmere: room left for a goat %d" % Pens.room_left(w, defs, east, "goat"))
	for d in 40:
		Livestock.claim_strays(w, defs, false)
		if String(Livestock.place_of(w, goat)) == east:
			return "a goat claimed into Eastmere's full pen (day %d)" % d
	# with room (a second pen), it is taken in
	var at := Pens.site(w, defs, home, Pens.plan(w, defs, east), 0, false)
	if at.x < 0:
		return "room for a second pen at Eastmere"
	w.add_structure(defs, "pen", at)
	Pens.forget(w, east)
	for d in 60:
		Livestock.claim_strays(w, defs, false)
		if String(Livestock.place_of(w, goat)) == east:
			if Livestock.pen_at(w, defs, goat.pos) == null or Livestock.pen_at(w, defs, goat.pos) == pen:
				return "into the pen with room, not the sheep's (%s)" % goat.pos
			return _problems(w)
	return "with a pen to spare Eastmere takes the goat in"


func playtest_pens() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	w._defs = defs
	var over := []
	for pl in w.map.places:
		var p := Pens.plan(w, defs, String(pl.id))
		for g in p.groups:
			print("  %s: pens %s, room %s, used %s, %s" % [pl.id, g.pens, g.room, g.used, g.kinds])
			if float(g.used) > float(g.room) + 1e-6:
				over.append("%s %s" % [pl.id, g.pens])
		for k in p.assign:
			var g: Dictionary = p.groups[p.assign[k]]
			var want := clampf(maxf(0.0, float(g.room) - float(g.used)) / maxf(Pens.room_of(defs, k), 1e-6), 0.0, 1.0) if Pens.room_of(defs, k) > 0.0 else 1.0
			if absf(Pens.breed_room(w, defs, String(pl.id), k) - want) > 1e-6:
				return "%s's %s breed by their own pen's room" % [pl.id, k]
	if not over.is_empty():
		print("  over their room: %s" % [over])
	return ""
