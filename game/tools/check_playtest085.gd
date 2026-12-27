extends SceneTree
## 0.85 playtest notes, the simulation's part:
##  - hammers: a stone and an iron hammer speed building labour (x 1/0.85, x 1/0.7), taken up as any
##    tool; a household with a plan and no hammer wants one and makes it; a villager fetches it;
##  - the quarry: anyone working within WORKS_REACH of one standing on its stone gets its yield,
##    wherever it is and whoever's it is; further off, nothing;
##  - a reeve: the player heading their village sends one for another village's dues; paid, the
##    goods move store to store (the ledger unchanged); a second within the month is refused; only
##    a head may send one;
##  - coin: what a band pays the far places goes into the seller's purse; dues paid a far reeve in
##    coin go into that place's purse;
##  - a band settles: camped long enough, fed and on free ground, it founds a village where it
##    camped (Exodus's founding), disbanded, its people at home there; not before it has stayed, and
##    never the player's band.
## tests/test_playtest085.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_playtest085.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Story := preload("res://sim/systems/story.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Far := preload("res://sim/systems/far.gd")
const Strike := preload("res://sim/systems/strikeout.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Duel := preload("res://tools/duel_lib.gd")
const UTC := "2026-12-06T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["hammers_are_tools_in_tiers", "a_hammer_speeds_building", "a_building_household_makes_and_fetches_a_hammer",
			"the_quarry_works_for_anyone_near", "a_reeve_brings_dues", "only_a_head_sends_a_reeve_once_a_month",
			"band_coin_goes_to_the_far_purse", "dues_coin_goes_to_the_far_purse", "a_band_settles", "a_band_settles_only_once_it_has_stayed"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _villager(w: World, place: String):
	for e in Places.members(w, place):
		if e.id != w.pc and e.kind == "person" and e.alive:
			return e
	return null


## A plan of a hut laid at an open spot inside `place`'s area (or near `at`), materials all in.
func _plan(w: World, near: Vector2i, by: int) -> Dictionary:
	for r in range(2, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var at := near + Vector2i(dx, dy)
				if Building.place(w, defs, "hut", at, by) == "":
					var plan: Dictionary = w.plans[-1]
					return plan
	return {}


func _invariants(w: World) -> String:
	var errs: PackedStringArray = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + "; ".join(errs.slice(0, 3))


# --- hammers ----------------------------------------------------------------------------------------

func hammers_are_tools_in_tiers() -> String:
	var f: Dictionary = Tools.family_of(defs, "hammer")
	if f.is_empty() or f.get("order", []) != ["steel_hammer", "hammer", "stone_hammer"]:   # (1.2: steel, a step past iron)
		return "the hammers aren't a family, best first: %s" % [f.get("order", [])]
	if bool(f.get("needed", true)):
		return "a hammer is never needed, only quicker"
	if not Tools.takes_slot(defs, "stone_hammer"):
		return "a hammer goes in the tool slot"
	var made := {}
	for pid in defs.listed("processes"):
		for o in defs.get_def("processes", pid).get("outputs", []):
			if String(o.item) in ["hammer", "stone_hammer"]:
				made[String(o.item)] = String(defs.get_def("processes", pid).get("requires", {}).get("station", "hand"))
	if made.get("stone_hammer", "") != "hand" or made.get("hammer", "") != "forge":
		return "a stone hammer by hand and an iron one at a forge: %s" % [made]
	return ""


func a_hammer_speeds_building() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var plan := _plan(w, pc.pos, pc.id)
	if plan.is_empty():
		return "no room for a plan"
	var got := []
	for kit in [[], ["stone_hammer"], ["hammer"]]:
		for it in ["stone_hammer", "hammer"]:
			var n := Inventory.count(pc.inventory, it)
			if n > 0:
				Inventory.take(pc.inventory, it, n)
				w.ledger_change(it, -n)
		for it in kit:
			_give(w, pc.inventory, it, 1)
		var was := float(plan.labour)
		Building.add_labour(w, defs, pc, plan, 600)
		got.append(float(plan.labour) - was)
		if not kit.is_empty() and Tools.held(defs, pc) != String(kit[0]):
			return "building took up the %s: held %s" % [kit[0], Tools.held(defs, pc)]
	if absf(got[1] / got[0] - 1.0 / 0.85) > 0.02 or absf(got[2] / got[0] - 1.0 / 0.7) > 0.02:
		return "labour none/stone/iron %s: want x%.2f and x%.2f" % [got, 1.0 / 0.85, 1.0 / 0.7]
	return _invariants(w)


func a_building_household_makes_and_fetches_a_hammer() -> String:
	var w := _world()
	var place := "brackenford"
	var e = _villager(w, place)
	if e == null:
		return "nobody at %s" % place
	var area := Places.area(w, place)
	var people: Array = Places.members(w, place)
	for o in people:   # (no hammer anywhere yet)
		for it in ["hammer", "stone_hammer"]:
			if Inventory.count(o.inventory, it) > 0:
				return "a hammer already at %s" % place
	var plan := _plan(w, area.get_center(), e.id)
	if plan.is_empty() or not area.has_point(Vector2i(int(plan.pos[0]), int(plan.pos[1]))):
		return "no plan inside %s" % place
	var wants: Array = Tools.wants(w, defs, place, people)
	var hammers := String(Tools.family_of(defs, "hammer").id)   # (1.2: the family is headed by steel now)
	if not wants.any(func(x): return String(x.fam.id) == hammers and String(x.kind) == "missing"):
		return "a household with a plan and no hammer doesn't want one: %s" % [wants.map(func(x): return [x.fam.id, x.kind])]
	var said: String = Tools.want_words(defs, {"tool": "hammer", "kind": "missing"})   # (the chore board's line)
	if not said.contains("building"):
		return "the chore board's words: %s" % said
	var store = Places.store(w, defs, e, area)
	_give(w, store.storage, "stone", 2)
	_give(w, store.storage, "poles", 2)
	var job: String = Tools.job(w, defs, e, area, store, "quicker")
	var made := ""
	for o in defs.get_def("processes", job).get("outputs", []):
		made = String(o.item)
	if not made in ["hammer", "stone_hammer"] and not wants.any(func(x): return String(x.fam.id) != hammers and String(x.kind) == "missing"):
		return "its tool job isn't a hammer: %s" % job
	# fetched from the store for building
	_give(w, store.storage, "stone_hammer", 1)
	Tools.fetch(w, defs, e, Tools.BUILD_D)
	if Inventory.count(e.inventory, "stone_hammer") != 1 or Tools.held(defs, e) != "stone_hammer":
		return "the villager didn't take the household's hammer to build"
	return _invariants(w)


# --- the quarry -------------------------------------------------------------------------------------

func the_quarry_works_for_anyone_near() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "quarry_stone")
	if d.is_empty():
		return "no quarry_stone"
	# rock outside every village, a quarry standing on it
	var at := Vector2i(-1, -1)
	var held := []
	for p in w.map.places:
		held.append((p.area as Rect2i).grow(Places.OUTSKIRTS + 8))
	for y in range(2, int(w.map.height) - 4, 3):
		for x in range(2, int(w.map.width) - 4, 3):
			var p := Vector2i(x, y)
			if not w.map.has_tag(p, "rock") or held.any(func(h: Rect2i): return h.has_point(p)):
				continue
			var ok := true
			for dy in 2:
				for dx in 2:
					if w.structure_at(p + Vector2i(dx, dy)) != null:
						ok = false
			if ok:
				at = p
				break
		if at.x >= 0:
			break
	if at.x < 0:
		return "no rock in the wilds"
	w.add_structure(defs, "quarry", at, 0.0)
	pc.tier = 1
	pc.pos = at + Vector2i(3, 0)
	var near: float = Buildings.works_mult(w, defs, pc, d)
	pc.pos = at + Vector2i(Buildings.WORKS_REACH + 6, 0)
	var far: float = Buildings.works_mult(w, defs, pc, d)
	if absf(near - 1.5) > 0.001 or absf(far - 1.0) > 0.001:
		return "a quarry in the wilds: near x%.2f (want 1.5), far x%.2f (want 1.0)" % [near, far]
	# a villager of another home, working beside it, the same
	var e = _villager(w, "brackenford")
	e.tier = 1
	e.pos = at + Vector2i(0, 2)
	if absf(Buildings.works_mult(w, defs, e, d) - 1.5) > 0.001:
		return "another village's quarrier near it doesn't get its yield"
	return ""


# --- a reeve ----------------------------------------------------------------------------------------

func _reeve_world() -> World:
	var w := _world()
	w.time += (Pacts.DEMAND_GRACE_DAYS + 1) * Clock.DAY
	return w


func a_reeve_brings_dues() -> String:
	var w := _reeve_world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if not Pacts.player_heads(w, defs, home):
		return "the player doesn't head %s" % home
	var to := "brackenford"
	var st = Places.fullest_store(w, defs, Places.area(w, to))
	_give(w, st.storage, "coin", 30)
	_give(w, st.storage, "barley", 40)
	var why: String = Pacts.reeve_refusal(w, defs, pc, to)
	if why != "":
		return "refused: %s" % why
	var want: int = Pacts.dues_of(w, defs, to)
	var ledger: Dictionary = w.ledger.duplicate()
	var home_coin := Places.count_at(w, defs, Places.area(w, home), "coin")
	var got: Dictionary = Pacts._pay_dues(w, defs, to, home, want)
	if got.is_empty():
		return "nothing paid of dues %d" % want
	if w.ledger != ledger:
		return "the ledger moved: dues are a move"
	if Places.count_at(w, defs, Places.area(w, home), "coin") - home_coin != int(got.get("coin", 0)):
		return "the coin didn't come into the home's stores"
	# and the command, whatever the answer: an event either way, and the month's rest
	why = Pacts.send_reeve(w, defs, pc, to)
	if why != "":
		return "send: %s" % why
	if not w.events.any(func(x): return String(x.kind) in ["reeve_paid", "reeve_refused"]):
		return "no answer recorded"
	if w.ledger.get("coin", 0) != ledger.get("coin", 0):
		return "coin made or lost by the reeve"
	return _invariants(w)


func only_a_head_sends_a_reeve_once_a_month() -> String:
	var w := _reeve_world()
	var pc = w.pc_entity()
	var to := "brackenford"
	var st = Places.fullest_store(w, defs, Places.area(w, to))
	_give(w, st.storage, "coin", 30)
	var e = _villager(w, "eastmere")
	if Pacts.reeve_refusal(w, defs, e, to) == "" and Pacts.head_of(w, defs, "eastmere") != e:
		return "someone who isn't a head may send a reeve"
	if Pacts.send_reeve(w, defs, pc, to) != "":
		return "the first reeve refused: %s" % Pacts.reeve_refusal(w, defs, pc, to)
	if Pacts.reeve_refusal(w, defs, pc, to) == "":
		return "a second reeve within the month"
	w.time += Pacts.REEVE_REST + Clock.HOUR
	_give(w, st.storage, "coin", 30)
	if Pacts.reeve_refusal(w, defs, pc, to) != "":
		return "a month on, still refused: %s" % Pacts.reeve_refusal(w, defs, pc, to)
	return ""


# --- coin -------------------------------------------------------------------------------------------

func band_coin_goes_to_the_far_purse() -> String:
	var w := _world()
	var market: Dictionary = Bands._market(w, defs)
	if market.is_empty():
		return "no market"
	var item: String = market.keys()[0]
	var price: int = int(market[item])
	var e = _villager(w, "eastmere")
	_give(w, e.inventory, "coin", price * 2)
	var total := 0
	for p in w.far.places:
		total += Far.purse(defs, p)
	var coin_was := int(w.ledger.get("coin", 0))
	var spent: int = Bands._buy(w, defs, [e], "coin", item, 1, price, {})
	var total2 := 0
	for p in w.far.places:
		total2 += Far.purse(defs, p)
	if spent != price or coin_was - int(w.ledger.get("coin", 0)) != price:
		return "the band didn't pay %d" % price
	if total2 - total != price:
		return "the far purses rose %d, not %d" % [total2 - total, price]
	return _invariants(w)


func dues_coin_goes_to_the_far_purse() -> String:
	var w := _world()
	var fp: Dictionary = w.far.places[0]
	var was: int = Far.purse(defs, fp)
	fp["coin"] = mini(was, Far.PURSE_MOST - 20)
	was = int(fp.coin)
	Story._feed_far(w, defs, fp, {"coin": 7, "barley": 3})
	if int(fp.coin) != was + 7:
		return "purse %d -> %d, want +7" % [was, int(fp.coin)]
	return ""


# --- a band settles ---------------------------------------------------------------------------------

func _band(w: World, from: String, n: int):
	var at: Vector2i = Places.area(w, from).get_center()
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "Rover%d" % (w.new_id() % 1000), at, [], "defensive", "melee", {"strength": 12})
		e.ai["wandering"] = {"since": w.time, "from": from}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	for e in party:
		e.t2["fed"] = true
		_give(w, e.inventory, "dried_meat", 40)
	return g


func a_band_settles() -> String:
	var w := _world()
	Sim.run(w, defs, 60)
	var g = _band(w, "eastmere", 4)
	if g == null:
		return "no band"
	var people: Array = Groups.members(w, g)
	# out in the wilds: a camp where a village could stand
	var half := int(Exodus.cfg(defs).site.size) / 2
	var wild := Vector2i(-1, -1)
	for y in range(half + 2, int(w.map.height) - half - 2, 8):
		for x in range(half + 2, int(w.map.width) - half - 2, 8):
			var at := Vector2i(x, y)
			if w.map.walkable(at) and w.map.walkable(at + Vector2i(1, 0)) and w.structure_at(at) == null and w.structure_at(at + Vector2i(1, 0)) == null \
					and Strike.site_refusal(w, defs, Rect2i(at, Vector2i.ONE).grow(half)) == "":
				wild = at
				break
		if wild.x >= 0:
			break
	if wild.x < 0:
		return "no wild ground for a village"
	Groups.relocate(w, defs, g, wild)
	for e in people:
		e.pos = wild
	var st: Dictionary = Bands.state(g)
	st["c"] = [int(g.pos.x), int(g.pos.y), Clock.day(w.time) - Strike.BAND_CAMPED_DAYS - 1]
	var r: Dictionary = Strike.reckon_band(w, defs, g, people)
	var why: String = Strike.band_refusal(w, defs, g, people, r)
	if why != "":
		return "a fed band camped %d days at %s doesn't settle: %s (draw %d)" % [Strike.BAND_CAMPED_DAYS + 1, g.pos, why, int(r.draw)]
	var places := w.map.places.size()
	var pid: String = Strike.settle_band(w, defs, g, people, r)
	if pid == "" or w.map.places.size() != places + 1:
		return "no village founded"
	if g.alive:
		return "the band is still a band"
	for e in people:
		if Places.home_id(w, e) != pid:
			return "%s doesn't live at the new village" % e.name
	if not w.events.any(func(ev): return ev.kind == "band_settled"):
		return "no band_settled event"
	if not Exodus.founding(w, pid):
		return "their first hut isn't a plan (Exodus's founding)"
	Sim.run(w, defs, 6 * 60)
	return _invariants(w)


func a_band_settles_only_once_it_has_stayed() -> String:
	var w := _world()
	Sim.run(w, defs, 60)
	var g = _band(w, "eastmere", 4)
	if g == null:
		return "no band"
	var people: Array = Groups.members(w, g)
	# the first day only notes the camp
	if Strike.band_day(w, defs, g, people) != "":
		return "settled on its first day"
	if Strike.band_refusal(w, defs, g, people) != "not settled":
		return "a band just camped: %s" % Strike.band_refusal(w, defs, g, people)
	var st: Dictionary = Bands.state(g)
	st["c"] = [int(g.pos.x), int(g.pos.y), Clock.day(w.time) - Strike.BAND_CAMPED_DAYS - 1]
	for e in people:   # hungry: no
		var n := Inventory.count(e.inventory, "dried_meat")
		Inventory.take(e.inventory, "dried_meat", n)
		w.ledger_change("dried_meat", -n)
	var why: String = Strike.band_refusal(w, defs, g, people)
	if why != "hungry":
		return "a hungry band: %s" % why
	return ""
