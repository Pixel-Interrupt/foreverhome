extends SceneTree
## 1.6 (enough_then_craft, own_needs_first, small_homes_fed_first, food_target_smooth, hands_by_gap, no_empty_errands,
## winter_food_by_trade, links_happen; the designer: "I'm expecting behaviour to be moving beyond
## gathering roots and more to crafting and refining"; "if someone is really unhappy they should focus
## on their own needs first"): systems/longing.gd, systems/hands.gd, and what they lean on. Each on a
## new made world with a smiths' village. tests/test_longing160.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_longing160.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const SettingOut := preload("res://sim/systems/setting_out.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Selling := preload("res://sim/systems/selling.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Hands := preload("res://sim/systems/hands.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Share := preload("res://sim/systems/share.gd")
const Work := preload("res://sim/systems/work.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const CampBand := preload("res://sim/systems/camp_band.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const DayLog := preload("res://view/day_log.gd")
const MapView := preload("res://view/map_view.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-28T00:00:00Z"
const HEART := ["purpose", "esteem", "comfort", "belonging", "safety"]

const SCENARIOS := [
	"the_pull_runs_evenly_and_stays_in_its_place", "a_fed_smith_goes_to_the_forge", "the_content_only_fill_a_spare_hour", "the_lazy_get_up_for_what_they_want",
	"the_unhappy_go_before_the_water", "hunger_comes_before_the_forge", "nobody_makes_a_hundred_axes", "the_shelves_are_for_food_first",
	"the_work_eases_what_sent_them", "a_new_dish_for_someone_tired_of_the_old", "no_dish_of_the_hens_winter_grain", "no_offering_of_the_hens_winter_grain", "the_hourly_tier_makes_it_too",
	"the_day_step_gives_spare_hours_to_the_forge", "hours_saved_for_the_craft_are_worked", "the_unhappy_keep_back_a_share_of_the_day", "the_player_is_never_moved",
	"a_small_home_is_fed_before_it_follows_its_wants",
	"the_winter_store_climbs_evenly", "in_spring_they_gather_before_they_light_the_place", "as_many_gather_as_the_gap_calls_for", "a_small_home_has_no_hands_to_spare", "one_alone_in_a_break_still_gathers", "the_player_gathers_too_in_skipped_days", "the_day_goes_to_what_is_shortest", "nobody_is_sent_where_there_is_none",
	"short_in_winter_they_go_and_trade", "the_report_counts_who_went_after_what", "it_goes_on_the_same_after_a_reload",
]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in SCENARIOS:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

## The world as a save has it, less the clock's own stamp (two saves a second apart differ there).
func _saved(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


## A smiths' village, fed, with iron and wood in store, everybody content, at ten in the morning:
## [world, its id, its smith (who longs to master smithing), the nearest market].
func _smiths(days_food := 60.0) -> Array:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	var ms: Array = Rounds.markets(w, defs)
	var at := ""
	var other := ""
	for m in ms:
		if Smithing.forge_at(w, defs, Places.area(w, String(m.id))) == null or Places.members(w, String(m.id)).size() < 3:
			continue
		var bd := INF
		for o in ms:
			var d: float = (o.mid as Vector2).distance_to(m.mid)
			if o.id != m.id and d < bd and d <= Rounds.REACH:
				bd = d
				at = String(m.id)
				other = String(o.id)
		if at != "":
			break
	if at == "":
		return [w, "", null, ""]
	w.time += 10 * Clock.HOUR - w.time % Clock.DAY + (0 if w.time % Clock.DAY <= 10 * Clock.HOUR else Clock.DAY)
	var smith = null
	for e in Places.members(w, at):
		_content(e)
		e.ai.erase("aim")
		e.skills["smithing"] = 0.0
		if e.id != w.pc and smith == null:
			smith = e
	smith.skills["smithing"] = 15.0
	smith.ai["aim"] = {"id": _aim(), "skill": "smithing", "since": w.time}
	_storehouse(w, at)
	_storehouse(w, at)
	for id in defs.ids("items"):   # (no tool or weapon wanted at home: `make_tool` would come first)
		if "tool" in defs.get_def("items", id).get("tags", []):
			_put(w, at, String(id), 2)
	_put(w, at, "iron", 12)
	_put(w, at, "poles", 20)
	_put(w, at, "charcoal", 20)
	_put(w, at, "firewood", 120)
	_feed(w, at, days_food)
	Priorities.forget(w)
	return [w, at, smith, other]


func _aim() -> String:
	for id in defs.ids("goals"):
		if String(defs.get_def("goals", id).kind) == "skill_level":
			return String(id)
	return ""


## Newcomers to `pid` until `n` live there.
func _grow(w: World, pid: String, n: int) -> void:
	while Places.members(w, pid).size() < n:
		_content(Chronicle._new_adult(w, defs, "Newcomer", w.time - 30 * Clock.year_seconds(defs.config.calendar), pid))


func _content(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0
	e.moodlets = []
	e.ai.erase("bench")


func _feed(w: World, pid: String, days: float) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, pid, "dried_berries", int(days * Raids.per_day_food(defs) / nut) * Places.members(w, pid).size())
	Priorities.forget(w)


## A storehouse on open ground in `pid` (shelves for all these scenarios lay in).
func _storehouse(w: World, pid: String) -> void:
	var area := Places.area(w, pid)
	for y in range(area.position.y, area.end.y - 3):
		for x in range(area.position.x, area.end.x - 3):
			if Building.placement_problem(w, defs, "storehouse", Vector2i(x, y)) == "":
				w.add_structure(defs, "storehouse", Vector2i(x, y))
				return


func _put(w: World, pid: String, item: String, n: int) -> void:
	if n <= 0:
		return
	var area := Places.area(w, pid)
	var st = Places.store_for(w, defs, Places.members(w, pid)[0], area, item)
	if st == null:
		st = Raids.store_in(w, area)
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


## The best thing `e` would do of all the think offers, and what it scored each.
func _think(w: World, e) -> AI.Think:
	var t: AI.Think = AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	return t


func _option(t: AI.Think, name: String) -> Dictionary:
	var best := {}
	for o in t.options:
		if String(o.name) == name and (best.is_empty() or float(o.score) > float(best.score)):
			best = o
	return best


func _winter(w: World) -> void:
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != "winter":
		w.time += Clock.DAY
	w.time += Clock.DAY
	Priorities.forget(w)


func _day_of(w: World, e, home: Rect2i, supply := {}):
	var folk: Array = Places.members(w, Places.home_id(w, e))
	return Chronicle.day_of(e, home, Raids.store_in(w, home), Places.fires_in_use(w, defs, home), supply, {}, null, {"foods": [], "members": folk, "target": 0.0})


func _ledger(w: World) -> String:
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


# --- the pull -----------------------------------------------------------------------------------

## Just above idling when nearly content, under every chore when badly short; low spirits lift it
## over water, wood, and building, never over a need or a hearth going out; nothing jumps.
func the_pull_runs_evenly_and_stays_in_its_place() -> String:
	if Longing.strength(0.01, 0.0, 1.0) <= AI.FOCUS_SCORE or Longing.strength(1.0, 0.0, 1.0) >= 0.21:
		return "calm, it runs from %.3f to %.3f" % [Longing.strength(0.01, 0.0, 1.0), Longing.strength(1.0, 0.0, 1.0)]
	if Longing.strength(1.0, 1.0, 1.0) <= 0.32 or Longing.strength(1.0, 1.0, 1.0) >= 0.33:
		return "unhappy, it reaches %.3f" % Longing.strength(1.0, 1.0, 1.0)
	var last := [-1.0, -1.0, -1.0]
	for i in 101:
		var x := i / 100.0
		var now := [Longing.strength(x, 0.5, 1.0), Longing.strength(0.5, x, 1.0), Longing.strength(0.5, 0.5, x)]
		for k in 3:
			if i > 0 and (now[k] <= last[k] or now[k] - last[k] > 0.004):
				return "a jump or a step back at %.2f: %.4f to %.4f" % [x, last[k], now[k]]
		last = now
	return ""


## The case that started it: fed, and the smith's purpose low: to the forge.
func a_fed_smith_goes_to_the_forge() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	if e == null:
		return "no smiths' village"
	e.needs["purpose"] = 20.0
	var t := _think(w, e)
	var before := []
	for i in 12:   # (the household's own wants met one by one: each put aside, and the think asked again)
		if String(t.best.name) == "longing" or float(t.best.score) < 0.2:
			break
		before.append(String(t.best.name))
		var bench: Dictionary = e.ai.get("bench", {})
		bench[String(t.best.name)] = w.time + Clock.DAY
		e.ai["bench"] = bench
		t = _think(w, e)
	var o: Dictionary = t.best
	print("    %s's smith, after %s: %s" % [r[1], before, o])
	if String(o.name) != "longing":
		return "with nothing else wanted at home, the smith chose %s" % o
	if o.is_empty() or String(o.need) != "purpose" or String(o.src) != "goal_craft":
		return "no pull to the smith's own craft"
	if String(defs.get_def("processes", String(o.job.p)).get("skill", "")) != "smithing":
		return "the craft is %s" % o.job.p
	# done to the end, by the AI itself, with the player come to live there: made, and on the shelf
	Skip.begin(w, defs)
	Skip.finish(w, defs, 1, r[1])
	var home: Rect2i = Places.area(w, r[1])
	var t0: int = w.time
	var made := 0
	var shelved := false
	for h in 60:
		if e.needs["purpose"] > 20.0:
			e.needs["purpose"] = 20.0
		var bench: Dictionary = e.ai.get("bench", {})
		for g in before + ["seek_teacher", "stock_water", "stock_firewood", "gather_food", "supply_plan", "build", "arm", "preserve", "make_tool"]:
			bench[g] = w.time + Clock.DAY
		e.ai["bench"] = bench
		Sim.run(w, defs, Clock.HOUR)
		for i in range(w.events.size() - 1, -1, -1):
			var ev: Dictionary = w.events[i]
			if int(ev.t) <= t0:
				break
			if String(ev.kind) == "made" and int(ev.who[0]) == e.id and String(defs.get_def("processes", String(ev.data.get("process", ""))).get("skill", "")) == "smithing":
				made += 1
		t0 = w.time
		if made > 0 and Longing.to_shelve(e).is_empty():
			shelved = true
			break
	print("    %d rounds at the forge; put away: %s; tier %d" % [made, shelved, e.tier])
	if made == 0:
		return "in sixty hours nothing was forged"
	if not shelved:
		return "what was forged stayed in the pack: %s" % [Longing.to_shelve(e)]
	return _ledger(w)


## Content in everything, a spare hour goes to their craft, at the pull's least: any chore comes first,
## home's food running low still counts, and low spirits for other reasons don't send them.
func the_content_only_fill_a_spare_hour() -> String:
	var r := _smiths()
	var w: World = r[0]
	var o := _option(_think(w, r[2]), "longing")
	if not o.is_empty() and absf(float(o.score) - Longing.LOW) > 0.001:
		return "content, and still pulled: %s" % o
	Social.add_moodlet(w, r[2], -60.0, 48.0, "a black mood")
	var p := Longing.option(w, defs, r[2], true, func(_s): return false)
	if p.is_empty() or absf(float(p.score) - Longing.LOW) > 0.001:
		return "a spare hour's craft pulls at %s" % p.get("score", 0.0)
	return "" if Longing.first_share(w, defs, r[2]) == 0.0 else "wanting nothing, they keep back a share of the day"


## 1.7 (village_idles_in_plenty): a lazy smith short of a purpose gets up for the forge, just sooner than they'd idle;
## nearer content they laze as before; and the chores they'd have done still come before it.
func the_lazy_get_up_for_what_they_want() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.ai["traits"] = ["lazy", "caring"]
	e.ai.erase("asked")
	var free := func(_s): return false
	var idle: float = AI.idle_pull(w, defs, e)
	if idle <= Longing.strength(1.0, 0.0, 1.0):
		return "the lazy idle at %.3f: nothing to get up over" % idle
	e.needs["purpose"] = 100.0 - 50.0 * Longing.LIFT_FROM
	var near := float(Longing.option(w, defs, e, true, free).get("score", 0.0))
	e.needs["purpose"] = 20.0
	Longing.forget(w)
	var short := float(Longing.option(w, defs, e, true, free).get("score", 0.0))
	print("    idling %.3f; near content %.3f, short of a purpose %.3f" % [idle, near, short])
	if near >= idle:
		return "near content, they no longer laze"
	if short <= idle or short > idle + 0.01:
		return "short of a purpose, it pulls at %.3f against idling at %.3f" % [short, idle]
	return "" if Longing.option(w, defs, e, true, func(s): return s <= idle + 0.02).is_empty() else "it comes before a chore they'd have got up for"


## Water wanted at home: the content fetch it, the unhappy smith goes to the forge.
func the_unhappy_go_before_the_water() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 0.0
	var free := func(_s): return false
	var calm := float(Longing.option(w, defs, e, true, free).get("score", 0.0))
	Social.add_moodlet(w, e, -60.0, 48.0, "a black mood")
	var o := Longing.option(w, defs, e, true, func(s): return s <= 0.27)   # (water wanted at home, already weighed)
	var low := float(o.get("score", 0.0))
	print("    calm %.3f, unhappy %.3f, mood %.0f" % [calm, low, Needs.mood(defs, e)])
	if calm <= 0.0 or calm >= 0.27:
		return "calm, the pull should be under fetching water (0.27): %.3f" % calm
	return "" if low > 0.31 and low < 0.35 else "unhappy, it should come before water and wood and after any need: %.3f" % low


## A hungry person eats, and a household out of food gathers, before anybody forges for joy.
func hunger_comes_before_the_forge() -> String:
	var r := _smiths(0.5)
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 0.0
	Social.add_moodlet(w, e, -60.0, 48.0, "a black mood")
	var o := _option(_think(w, e), "longing")
	var starved := Longing.strength(1.0, 1.0, Longing.fed(w, defs, r[1]))
	if starved > Longing.LOW + 0.03 or float(o.get("score", 0.0)) > starved + 1e-6:
		return "with half a day's food at home the pull is %.3f" % starved
	_feed(w, r[1], 60.0)
	e.needs["food"] = 15.0
	var t := _think(w, e)
	return "" if String(t.best.name) == "satisfy" else "starving, the smith chose %s" % t.best


## What nobody wants more of isn't made: with STOCK_MOST waiting at home, another thing or nothing.
func nobody_makes_a_hundred_axes() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var c: Dictionary = Longing._look(w, defs, e, r[1], true, null)
	var a: Dictionary = Selling.own_work(w, defs, e, c, ["smithing"], false)
	if a.is_empty():
		return "nothing to make"
	var item := String(defs.get_def("processes", String(a.p)).outputs[0].item)
	var worth := [float(a.w)]
	for n in [6, 90]:
		_put(w, r[1], item, n)
		Priorities.forget(w)
		c = Longing._look(w, defs, e, r[1], true, null)
		var b: Dictionary = Selling.own_work(w, defs, e, c, ["smithing"], false)
		worth.append(float(b.get("w", 0.0)) if String(b.get("p", "")) == String(a.p) else 0.0)
	print("    a round of %s is worth %s with none, 6, and 96 waiting" % [a.p, worth])
	return "" if worth[0] > worth[1] and worth[2] == 0.0 else "worth didn't fall: %s" % [worth]


## Found by the census: small villages filled their few shelves with a thing of every kind and had nowhere
## to put the day's fish. What is made takes no shelf food needs.
func the_shelves_are_for_food_first() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var home: Rect2i = Places.area(w, r[1])
	var c: Dictionary = Longing._look(w, defs, e, r[1], true, null)
	var a: Dictionary = Selling.own_work(w, defs, e, c, ["smithing"], false)
	if a.is_empty():
		var out := []
		for s in Places.stores(w, defs, home):
			out.append([s.type, s.storage.size(), int(defs.get_def("structures", s.type).storage.slots), Places.general(defs, s)])
		return "nothing to make with the shelves clear: %s" % [out]
	var item := String(defs.get_def("processes", String(a.p)).outputs[0].item)
	var shelf0: float = Selling.shelf(w, defs, home, r[1], item)
	for s in Places.stores(w, defs, home):   # all but one slot in ten taken, by a pebble of every kind
		var slots: int = int(defs.get_def("structures", s.type).storage.slots)
		for id in defs.ids("items"):
			if s.storage.size() >= int(slots * 0.9):
				break
			if Inventory.count(s.storage, id) == 0 and id != item and Places.accepts(defs, s, id):
				Inventory.add(s.storage, id, 1)
				w.ledger_change(id, 1)
	Priorities.forget(w)
	var shelf1: float = Selling.shelf(w, defs, home, r[1], item)
	c = Longing._look(w, defs, e, r[1], true, null)
	var b: Dictionary = Selling.own_work(w, defs, e, c, ["smithing"], false)
	print("    %s keeps %.2f of its worth with the shelves as they were, %.2f with a tenth free; then %s" % [item, shelf0, shelf1, b])
	if shelf0 <= 0.0 or shelf1 > 0.0:
		return "the shelf is worth %.2f clear and %.2f full" % [shelf0, shelf1]
	return "" if b.is_empty() or String(b.p) != String(a.p) else "still at %s with no shelf for it" % b.p


## The work itself lifts what Purpose and Esteem settle towards, and it fades when they stop.
func the_work_eases_what_sent_them() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var pc: Dictionary = defs.get_def("needs", "purpose").change
	var ec: Dictionary = defs.get_def("needs", "esteem").change
	var p0: float = Purpose.target(w, defs, e, pc)
	var e0: float = Standing.esteem(w, e, ec).target
	for i in 4:
		Work.grow_skill(defs, e, "smithing", 2.0)
		Longing.made(w, defs, e, String(Selling.crafts(defs)[0]), 2.0)
	var p1: float = Purpose.target(w, defs, e, pc)
	var e1: float = Standing.esteem(w, e, ec).target
	for d in 12:
		Longing.fade(e)
	var p2: float = Purpose.target(w, defs, e, pc)
	print("    purpose settles towards %.1f, then %.1f, then %.1f; esteem %.1f, then %.1f" % [p0, p1, p2, e0, e1])
	if p1 < p0 + 5.0 or e1 < e0 + 3.0:
		return "eight hours at the forge did little"
	return "" if p2 < p0 + 2.0 else "it never fades"


func a_new_dish_for_someone_tired_of_the_old() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["comfort"] = 25.0
	e.ai["ate"] = {}
	for item in ["barley", "turnip", "roots", "meat", "berries", "mushroom", "raw_meat"]:
		if defs.has("items", item):
			_put(w, r[1], item, 10)
	Priorities.forget(w)
	var c: Dictionary = Longing._look(w, defs, e, r[1], true, null)
	var way: Dictionary = Longing._new_dish(w, defs, e, c)
	print("    %d dishes in the data; for a change: %s" % [Longing.dishes(defs).size(), way])
	if way.is_empty():
		return "no dish thought of"
	e.ai["ate"] = {String(defs.get_def("processes", String(way.p)).outputs[0].item): Clock.day(w.time)}
	var again: Dictionary = Longing._new_dish(w, defs, e, c)
	return "" if String(again.get("p", "")) != String(way.p) else "%s again, the day they ate it" % way.p


## Found by the census: porridge for a change was made of the hens' winter barley, and by the first spring on
## seed 7 all 24 hens had starved (6 of 24 in 1.5).
func no_dish_of_the_hens_winter_grain() -> String:
	var r := _smiths()
	var w: World = r[0]
	var pid: String = r[1]
	var e = r[2]
	var home: Rect2i = Places.area(w, pid)
	w.time = (defs.config.calendar.seasons.find("winter") * int(defs.config.calendar.season_days) - 1) * Clock.DAY + 10 * Clock.HOUR
	for a in w.entities.values():
		if a.kind == "animal" and String(a.animal) == "hen":
			a.owner = int(w.place_ids[pid])
			a.pos = Places.free_beside(w, home, home.get_center())
	_put(w, pid, "water", 10)
	_put(w, pid, "barley", 30)
	Priorities.forget(w)
	w.time += Clock.HOUR
	var keep := int(Livestock.herd_keep(w, defs, pid).get("barley", 0))
	var had := Places.count_at(w, defs, home, "barley")
	var seen := int(Longing._look(w, defs, e, pid, true, null).have.get("barley", 0))
	Selling.make(w, defs, _day_of(w, e, home), "cook_porridge", 12.0)
	var left := Places.count_at(w, defs, home, "barley") + Inventory.count(e.inventory, "barley")
	print("    %d barley, %d kept for the hens: %d to cook with, %d left after a day's cooking" % [had, keep, seen, left])
	if keep <= 0:
		return "nothing kept for the hens: the scenario proves nothing"
	if seen > maxi(0, had - keep):
		return "%d of %d barley to cook with, and %d is the hens'" % [seen, had, keep]
	return "" if left >= mini(had, keep) else "%d barley left of the hens' %d" % [left, keep]


## Offerings took whatever food came first in the stores, the hens' winter barley with it (59 of it and 15 oats in
## one autumn), and the god of the fields asks for barley by name.
func no_offering_of_the_hens_winter_grain() -> String:
	var r := _smiths(0.0)
	var w: World = r[0]
	var pid: String = r[1]
	var home: Rect2i = Places.area(w, pid)
	w.time = (defs.config.calendar.seasons.find("winter") * int(defs.config.calendar.season_days) - 1) * Clock.DAY + 10 * Clock.HOUR
	for a in w.entities.values():
		if a.kind == "animal" and String(a.animal) == "hen":
			a.owner = int(w.place_ids[pid])
			a.pos = Places.free_beside(w, home, home.get_center())
	_put(w, pid, "barley", 30)
	Priorities.forget(w)
	w.time += Clock.HOUR
	var keep := mini(30, int(Livestock.herd_keep(w, defs, pid).get("barley", 0)))
	if keep <= 0:
		return "nothing kept for the hens: the scenario proves nothing"
	var likes := ""   # a god who asks for barley, and one who takes any food for want of better
	var other := ""
	for g in Gods.cfg(defs).list:
		if "barley" in Gods.god(defs, String(g.id)).get("offerings", []):
			likes = String(g.id)
		elif other == "":
			other = String(g.id)
	var made := 0
	for i in 40:
		made += int(Gods._offer_from_stores(w, defs, Gods._place(w, defs, pid), likes if i % 2 == 0 else other))
	var left := Places.count_at(w, defs, home, "barley")
	_put(w, pid, "raw_fish", 1)
	var fish: bool = Gods._offer_from_stores(w, defs, Gods._place(w, defs, pid), other)
	print("    30 barley, %d the hens': %d offerings to two gods leave %d; with a fish in store, another: %s" % [keep, made, left, fish])
	if left < keep:
		return "%d barley left of the hens' %d" % [left, keep]
	return "" if fish else "nothing offered with a fish to spare"


## Away from the player, an hour at a time, into the stores.
func the_hourly_tier_makes_it_too() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 5.0
	e.tier = 2
	var got: Dictionary = Longing.option(w, defs, e, true, func(_s): return false)
	if got.is_empty() or String(got.name) != "longing":
		return "no pull: %s" % got
	var item := String(defs.get_def("processes", String(got.job.p)).outputs[0].item)
	var home: Rect2i = Places.area(w, r[1])
	var had := Places.count_at(w, defs, home, item)
	e.ai["goal"] = "longing"
	for h in 30:
		got = Longing.option(w, defs, e, true, func(_s): return false)
		if not got.is_empty() and String(got.name) == "longing" and not bool(got.job.gather):
			Longing.act_away(w, defs, e, got)
		w.time += Clock.HOUR
	print("    %s: %d in store, was %d" % [item, Places.count_at(w, defs, home, item), had])
	if Places.count_at(w, defs, home, item) <= had:
		return "thirty hours away and nothing on the shelf"
	return _ledger(w)


# --- the day step ---------------------------------------------------------------------------------

func the_day_step_gives_spare_hours_to_the_forge() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var home: Rect2i = Places.area(w, r[1])
	var d = _day_of(w, e, home)
	e.needs["purpose"] = 20.0
	AI.why_on = true
	AI.why_far = {}
	var used: float = Longing.member_day(w, defs, d, 6.0)
	var far: Dictionary = AI.why_far.get(r[1], {})
	AI.why_on = false
	print("    %.1f of 6 hours: %s" % [used, far])
	if used < 1.0 or not far.has("own:purpose:goal_craft"):
		return "a day with nothing to do, and the smith didn't smith"
	return _ledger(w)


## (Speed.) With a craft in hand they sit down to it every third day, with the hours of the days between: as many
## hours as were spent on it are worked.
func hours_saved_for_the_craft_are_worked() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var home: Rect2i = Places.area(w, r[1])
	while (Clock.day(w.time) + e.id) % Longing.OWN_DAYS != 0:
		w.time += Clock.DAY
	Longing.member_day(w, defs, _day_of(w, e, home), 3.0)
	if String(e.ai.get("longing", {}).get("at", "")) == "":
		return "nothing in hand after a day at the forge"
	var worked := []
	var spent := 0.0
	var left := float(e.ai.longing.get("b", 0)) / 100.0
	for i in Longing.OWN_DAYS:
		w.time += Clock.DAY
		e.needs["purpose"] = 20.0
		var before := int(e.ai.longing.get("p", 0)) + int(e.ai.longing.get("e", 0))
		spent += Longing.member_day(w, defs, _day_of(w, e, home), 3.0)
		worked.append(int(e.ai.longing.get("p", 0)) + int(e.ai.longing.get("e", 0)) > before)
	left = spent + left - float(e.ai.longing.get("b", 0)) / 100.0
	print("    %.1f hours spent in three days, %.1f of them worked; worked on: %s" % [spent, left, worked])
	if worked != [false, false, true]:
		return "worked on %s" % [worked]
	return "" if spent >= 8.0 and left >= 5.0 else "hours were lost: %.1f spent, %.1f worked" % [spent, left]


## Really unhappy, a share of the day is theirs before the chores, and the housemates see it.
func the_unhappy_keep_back_a_share_of_the_day() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 0.0
	var calm := Longing.first_share(w, defs, e)
	Social.add_moodlet(w, e, -60.0, 48.0, "a black mood")
	var low := Longing.first_share(w, defs, e)
	if calm != 0.0 or low < 0.3 or low > 0.5:
		return "of the day, %.2f calm and %.2f unhappy" % [calm, low]
	Share.muted = false
	Share.credit(w, defs, e, 8.0)
	var full := int(e.ai.share.t)
	Share.uncredit(e, 3.0)
	if int(e.ai.share.t) != full - 300:
		return "three hours of their own still count as work for the household"
	e.ai["goal"] = "longing"
	e.ai["longing"] = {"p": 0, "e": 0, "u": 60}
	if absf(Longing.counts(e) - 0.4) > 0.001:
		return "live, hours taken ahead of the chores count for %.2f" % Longing.counts(e)
	return ""


func the_player_is_never_moved() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 0.0
	w.pc = e.id
	Priorities.forget(w)
	if not Longing.option(w, defs, e, true, func(_s): return false).is_empty() or Longing.first_share(w, defs, e) > 0.0:
		return "the player's character is moved"
	return "" if Longing.member_day(w, defs, _day_of(w, e, Places.area(w, r[1])), 8.0) == 0.0 else "in the day step, the player's character is moved"


## The designer, 2026-12-30, of homes of three or fewer: "make small homes safer first". What their stores
## must hold before they follow their wants is what the season asks for: the bubble's think, the hours of the hourly
## tier, and the day step alike. Four or more are as they were, and the player counts as one of a home.
func a_small_home_is_fed_before_it_follows_its_wants() -> String:
	var autumn: int = int(defs.config.calendar.season_days) * 3 - 2   # (days on, to the last of autumn)
	var r := _smiths()
	var w: World = r[0]
	var nobody: int = w.pc
	_grow(w, r[1], 5)
	var rows := [   # [people, one of them the player, days of food, days on, whether they follow their wants]
		[5, false, 4.0, 0, true], [5, false, 60.0, 0, true], [4, true, 4.0, 0, true],
		[3, false, 4.0, 0, false], [3, false, 60.0, 0, true], [2, true, 4.0, 0, false], [2, true, 60.0, 0, true],
		[2, false, 4.0, 0, false], [2, false, 10.0, 0, true], [2, false, 10.0, autumn, false], [2, false, 60.0, autumn, true]]
	var start: int = w.time
	for row in rows:
		_shrink(w, r[1], r[2], row[0])
		w.pc = nobody
		if row[1]:
			w.pc = Places.members(w, r[1]).filter(func(o): return o != r[2])[0].id
		w.time = start + int(row[3]) * Clock.DAY
		var got := _follows(w, r[1], r[2], row[2])
		print("    %d at home%s, %.0f days of food, %d days on: bubble %s, hourly %s, day step %s" % [row[0], " with the player" if row[1] else "", row[2], row[3], got[0], got[1], got[2]])
		if got != [row[4], row[4], row[4]]:
			return "%s: they should%s follow their wants in every tier: %s" % [row, "" if row[4] else " not", got]
	# at just what the season asks for they go on as they were, after a reload too
	w.pc = nobody
	w.time = start
	var seen := []
	for days in [4.0, 6.1, 7.0, 6.1, 5.7, 5.0, 6.1]:
		_feed(w, r[1], days)
		var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		w2._defs = defs
		seen.append(Longing.stocked(w, defs, r[1]))
		if Longing.stocked(w2, defs, r[1]) != seen[-1]:
			return "with %.1f days of food, another answer after a reload" % days
	print("    six days asked for; with 4, 6.1, 7, 6.1, 5.7, 5, and 6.1 in store: %s" % [seen])
	return "" if seen == [false, false, true, true, true, false, false] else "back and forth: %s" % [seen]


## All but `n` of `pid`'s people gone to live elsewhere, `keep` among those who stay.
func _shrink(w: World, pid: String, keep, n: int) -> void:
	var folk: Array = Places.members(w, pid).filter(func(o): return o != keep)
	while folk.size() > n - 1:
		for b in Social.bonds_of(w, folk[-1].id, "home"):
			Social.end(w, b, "moved")
		folk.pop_back()


## Whether `e` of `pid`, content but for their Purpose, follows their wants with `days` of food at home:
## [in the bubble, in the hourly tier, in the day step].
func _follows(w: World, pid: String, e, days: float) -> Array:
	var out := []
	for tier in [0, 2, 3]:
		for o in Places.members(w, pid):
			_content(o)
			for k in ["news", "goal", "longing", Longing.LARDER_OK]:
				o.ai.erase(k)
		_content_but(e)
		_feed(w, pid, days)
		e.tier = tier
		if tier == 3:
			var spare: bool = Longing.member_day(w, defs, _day_of(w, e, Places.area(w, pid)), 6.0) > 0.0
			Social.add_moodlet(w, e, -60.0, 48.0, "a black mood")
			var first: bool = Longing.first_share(w, defs, e) > 0.0
			out.append(spare if spare == first else "spare hours %s, first share %s" % [spare, first])
			break
		var at_it := false
		for i in 12:   # (the household's own wants put aside as they come up)
			var goal := ""
			if tier == 0:
				goal = String(_think(w, e).best.name)
			else:
				var h := Tiers.hour_of(e)
				while not Tiers.hour_step(w, defs, h):
					pass
				goal = String(e.ai.get("goal", ""))
			if goal == "longing":
				at_it = true
				break
			var bench: Dictionary = e.ai.get("bench", {})
			bench[goal] = w.time + Clock.DAY
			e.ai["bench"] = bench
			_content_but(e)
			_feed(w, pid, days)
		out.append(at_it)
	return out


## Every need met but Purpose, the bench kept.
func _content_but(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0
	e.needs["purpose"] = 10.0


# --- food that lets go of people --------------------------------------------------------------------

func the_winter_store_climbs_evenly() -> String:
	var cal: Dictionary = defs.config.calendar
	var days: int = int(cal.season_days)
	var last := -1.0
	var climb := 0.0
	for d in days * 4:
		var t: int = d * Clock.DAY
		var s: float = Priorities.winter_share(t, cal)
		var season := Clock.season(t, cal)
		if season == "winter":
			last = -1.0
			continue
		if last >= 0.0:
			if s <= last or s - last > 1.5 / (days * 3.0):
				return "from %.3f to %.3f on day %d" % [last, s, d]
			climb = maxf(climb, s)
		last = s
	return "" if climb > 0.98 else "by winter only %.2f of it is wanted" % climb


## The even climb starts from a standing few days, of food and of fires, not from nothing. (Found over 24 worlds and two
## years: with two days' fires asked for in early spring, homes with three counted themselves comfortable, and put up
## torches, a log a night each, in their first days.) The village trading for either asks for as much; a lean year
## foretold is more to have by winter, not more to stand on in spring; and winter ends where spring begins.
func in_spring_they_gather_before_they_light_the_place() -> String:
	var cal: Dictionary = defs.config.calendar
	var before := []
	for d in int(cal.season_days) * 4 + 1:   # (evenly, with no jump at any turn of the year, the last day of winter into spring too)
		var share: float = Priorities.winter_share(d * Clock.DAY, cal)
		var now := [Priorities.climb(share, float(cal.season_days), Priorities.STANDING_DAYS), Priorities.fire_days(share, cal)]
		for i in 2:
			if now[i] < Priorities.STANDING_DAYS - 0.001 or now[i] > float(cal.season_days) + Priorities.FUEL_DAYS + 0.001:
				return "%.1f days of %s asked for on day %d" % [now[i], ["food", "fires"][i], d]
			if not before.is_empty() and absf(now[i] - before[i]) > 1.0:
				return "from %.1f to %.1f days of %s on day %d" % [before[i], now[i], ["food", "fires"][i], d]
		before = now
	var early: float = Priorities.winter_share(0, cal)
	if Priorities.climb(early, 2.0 * float(cal.season_days), Priorities.STANDING_DAYS) > Priorities.STANDING_DAYS + 1.0:
		return "twice as much wanted by winter, and %.1f days on the first day of spring" % Priorities.climb(early, 2.0 * float(cal.season_days), Priorities.STANDING_DAYS)
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var home := Places.area(w, r[1])
	for s in w.structures.duplicate():   # (nothing lit yet)
		if bool(defs.get_def("structures", s.type).get("lamp", false)) and home.has_point(s.pos):
			w.structures.erase(s)
	w.index_structures(defs)
	if Clock.season(w.time, cal) != "spring":
		return "it isn't spring"
	var burn := Priorities.burn_per_day(w, defs, home)
	var got := {}
	for days in [[30.0, 30.0], [4.0, 30.0], [30.0, 3.5]]:   # (of food, of fires)
		_feed(w, r[1], days[0])
		for st in Places.stores(w, defs, home):
			w.ledger_change("firewood", -Inventory.take(st.storage, "firewood", 9999).qty)
			w.ledger_change("charcoal", -Inventory.take(st.storage, "charcoal", 9999).qty)
		_put(w, r[1], "firewood", maxi(0, roundi(burn * days[1] - Priorities.held_in_hearths(w, defs, home))))
		Priorities.forget(w)
		var out: Dictionary = Priorities.of(w, defs, e)
		got[days] = [out.has("food"), out.has("fuel"), out.has("lights")]
	print("    [wants food, wants fuel, wants lights] by [days of food, days of fires] in store: %s" % got)
	if Rounds.food_target(w, defs, r[1]) < Priorities.STANDING_DAYS:
		return "they'd trade for food only under %.1f days of it" % Rounds.food_target(w, defs, r[1])
	return "" if got.values() == [[false, false, true], [true, false, false], [false, true, false]] else "%s" % got


func as_many_gather_as_the_gap_calls_for() -> String:
	var r := _smiths(30.0)
	var w: World = r[0]
	var pid: String = r[1]
	_grow(w, pid, 8)
	var folk: Array = Places.members(w, pid).filter(func(e): return e.id != w.pc)
	var eats: float = float(Priorities._per_day(defs, "nutrition")) * folk.size()
	if folk.all(func(e): return Hands.rate(w, defs, e, pid) <= 0.0):
		return "nothing to gather in spring"
	for e in folk:
		e.skills["foraging"] = 30.0
	folk[-1].skills["foraging"] = 40.0
	folk[-1].skills["hunting"] = 40.0
	Priorities.forget(w)
	var none := Hands.called(w, defs, pid, eats * 40.0, eats * 40.0)
	var few := Hands.called(w, defs, pid, eats * 40.0, eats * 45.0)
	var all := Hands.called(w, defs, pid, eats * 1.0, eats * 45.0)
	print("    of %d: %d with the store full, %d with a small gap, %d with a day's food left; the best brings %.0f an hour" % [folk.size(), none.size(), few.size(), all.size(), Hands.rate(w, defs, folk[-1], pid)])
	if not none.is_empty():
		return "called with nothing wanted"
	if few.is_empty() or few.size() >= all.size():
		return "a small gap calls %d and a big one %d" % [few.size(), all.size()]
	for id in few:
		for e in folk:
			if not few.has(e.id) and Hands.rate(w, defs, e, pid) > Hands.rate(w, defs, w.entities[id], pid):
				return "%s is better at it than %s and was left at home" % [e.name, w.entities[id].name]
	# the weak bring in less, so more of them go for the same gap; and never for less than the days they'd run short in
	var fit := 0
	var weak := 0
	for n in [3.0, 6.0, 10.0, 20.0, 30.0, 40.0]:
		fit += Hands.called(w, defs, pid, eats * n, eats * 45.0).size()
	for e in folk:
		e.needs["food"] = 3.0
		e.needs["water"] = 3.0
	Priorities.forget(w)
	for n in [3.0, 6.0, 10.0, 20.0, 30.0, 40.0]:
		weak += Hands.called(w, defs, pid, eats * n, eats * 45.0).size()
	print("    over six gaps, %d days' gathering of the fit and %d of the starved" % [fit, weak])
	if weak <= fit:
		return "the starved are reckoned as strong as the fit: %d and %d" % [weak, fit]
	return ""


## A small home has nobody to make up for one who falls ill. The best gatherer isn't counted on, so a home of
## one or two sends all it has while there is anything to put by, and one of many keeps most at their work.
func a_small_home_has_no_hands_to_spare() -> String:
	var r := _smiths(30.0)
	var w: World = r[0]
	var pid: String = r[1]
	_grow(w, pid, 8)
	var folk: Array = Places.members(w, pid).filter(func(e): return e.id != w.pc)
	for e in folk:
		e.skills["foraging"] = 40.0
	var eats: float = Priorities._per_day(defs, "nutrition")
	var goes := {}
	while not folk.is_empty():
		Priorities.forget(w)
		var n: int = folk.size()
		goes[n] = Hands.called(w, defs, pid, eats * n * 44.0, eats * n * 45.0).size()
		for b in Social.bonds_of(w, folk[-1].id, "home"):
			Social.end(w, b, "moved")
		folk.pop_back()
	print("    a day's food short of the winter's store, of so many so many gather: %s" % goes)
	for n in goes:
		if n <= 2 and int(goes[n]) < n:
			return "%d of a home of %d gather" % [goes[n], n]
		if n >= 5 and int(goes[n]) * 2 > n:
			return "%d of a home of %d gather for a day's food" % [goes[n], n]
	return "" if goes.has(2) and goes.keys().max() >= 5 else "the village is too small to tell: %s" % goes


## Found by the census: someone alone, hungry enough to break, wasn't called on, and starved with food in reach.
func one_alone_in_a_break_still_gathers() -> String:
	var r := _smiths(0.0)
	var w: World = r[0]
	var pid: String = r[1]
	var folk: Array = Places.members(w, pid).filter(func(e): return e.id != w.pc)
	var eats: float = float(Priorities._per_day(defs, "nutrition")) * folk.size()
	for e in folk:
		e.in_break = true
	Priorities.forget(w)
	var hungry := Hands.called(w, defs, pid, 0.0, eats * 45.0)
	folk[0].in_break = false
	Priorities.forget(w)
	var small := Hands.called(w, defs, pid, eats * 44.9, eats * 45.0)
	print("    all in a break and nothing to eat: %d of %d go; one well and a small gap: %s of them" % [hungry.size(), folk.size(), small.size()])
	if hungry.size() != folk.size():
		return "%d of %d in a break go for food with none at home" % [hungry.size(), folk.size()]
	return "" if small.has(folk[0].id) else "the one who is well isn't counted on first: %s" % small


## Found by the census: in every world with this rule the player's village went hungry three times as often. The rule
## leaves the player out while they are played, and skipped days asked the same rule: they never gathered at all. Alone
## at home with nothing to eat, they do; and while they are played nobody counts on them.
func the_player_gathers_too_in_skipped_days() -> String:
	var r := _smiths(0.0)
	var w: World = r[0]
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	for e in Places.members(w, home).duplicate():
		if e.id != w.pc:
			CampBand._leave_home(w, defs, e, home)
	_feed(w, home, 1.0)
	Skip.begin(w, defs)
	var eats: float = float(Priorities._per_day(defs, "nutrition"))
	if Places.members(w, home).size() != 1:
		return "%d at home with the player" % (Places.members(w, home).size() - 1)
	if Hands.called(w, defs, home, 0.0, eats * 45.0).has(w.pc):
		return "played, they are counted on to gather"
	var had := Places.food_at(w, defs, Places.area(w, home))
	for d in 4:
		Chronicle.day(w, defs)
	var has := Places.food_at(w, defs, Places.area(w, home))
	print("    alone with a day's food (%.0f), four skipped days later: %.0f, %.1f days of it" % [had, has, has / eats])
	return "" if has > had else "alone with a day's food, and after four skipped days %.0f of the %.0f" % [has, had]


## Found in the worst world of the census: someone alone, with no food and no wood, chopped eight hours a day for two
## months and never went for food, for the day's order is wood, building, and then food. The hours go by how short each
## thing is: with neither they do some of both, with wood in they go for food before they build, and with a full larder
## nothing is changed (all day at the wood, when there is none).
func the_day_goes_to_what_is_shortest() -> String:
	var got := {}
	for k in [[0.0, 0], [0.0, 200], [30.0, 0], [30.0, 200]]:   # (days of food, logs)
		var r := _smiths()
		var w: World = r[0]
		var e = r[2]
		for o in Places.members(w, r[1]).duplicate():
			if o.id != e.id:
				CampBand._leave_home(w, defs, o, r[1])
		var home := Places.area(w, r[1])
		_feed(w, r[1], k[0])
		for st in Places.stores(w, defs, home):
			for item in ["firewood", "charcoal"]:
				w.ledger_change(item, -Inventory.take(st.storage, item, 9999).qty)
		for s in w.structures:
			if s.has("fuel") and home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				s.fuel = 0.0
		_put(w, r[1], "firewood", int(k[1]))
		Priorities.forget(w)
		Skip.begin(w, defs)
		AI.why_on = true
		AI.why_far = {}
		Chronicle.day(w, defs)
		AI.why_on = false
		var did: Dictionary = AI.why_far.get(r[1], {})
		got[k] = [snappedf(float(did.get("fuel", 0.0)), 0.1), snappedf(float(did.get("food", 0.0)), 0.1), snappedf(float(did.get("plan", 0.0)), 0.1)]
	print("    [hours at wood, at food, at building] by [days of food, logs]: %s" % got)
	var none: Array = got[[0.0, 0]]
	if none[0] < 1.0 or none[1] < 1.0:
		return "with neither food nor wood: %.1f hours at the wood and %.1f at food" % [none[0], none[1]]
	var wood: Array = got[[0.0, 200]]
	if wood[1] < 1.0 or wood[2] > wood[1]:
		return "with wood in and no food: %.1f hours at food and %.1f at building" % [wood[1], wood[2]]
	if got[[30.0, 0]][0] < 5.0:
		return "with a month's food and no wood: %.1f hours at the wood" % got[[30.0, 0]][0]
	return "" if got[[30.0, 200]][2] >= 1.0 else "with plenty of both nobody builds, and there is no telling"


## The empty errands: in winter with nothing in season, a household wanting food sends nobody to look
## for it, whether it is the want itself or somebody idle asked to do their share.
func nobody_is_sent_where_there_is_none() -> String:
	var r := _smiths(7.0)
	var w: World = r[0]
	var e = r[2]
	_winter(w)
	if Hands.to_be_had(w, defs, e):
		return "there is food to gather in winter (%.1f an hour)" % Hands.rate(w, defs, e)
	e.ai["share"] = {"w": 0, "t": 0, "asked_until": w.time + 5 * Clock.DAY}
	var t := _think(w, e)
	if not t.pri.has("food"):
		return "with a week's food in winter the household wants none"
	var o := _option(t, "gather_food")
	return "" if o.is_empty() else "sent to gather with nothing to be had: %s" % o


## The same household trades for it: out the first morning it may, warmly dressed, and says so.
func short_in_winter_they_go_and_trade() -> String:
	var r := _smiths(7.0)
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[3]
	_winter(w)
	_put(w, a, "steel_axe", 6)
	_put(w, a, "coin", 60)
	_put(w, a, "hide_cloak", 3)
	_put(w, b, "dried_berries", 3000)
	w.time += Clock.DAY
	Priorities.forget(w)
	var m := {}
	for x in Rounds.markets(w, defs):
		if String(x.id) == a:
			m = x
	if m.is_empty() or Rounds.reason(m) != "buy" or not Rounds.none_to_gather(m):
		return "a week of winter's food and no wish to buy: %s" % m
	var bad := 0
	for i in 6:   # (six mornings, each from the same state: a chance of 0.3 a day would fail most)
		var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		w2._defs = defs
		w2.time += i * Clock.DAY
		w2.entities[int(w2.place_ids[a])].ai.erase("round_at")
		var morning: int = w2.time
		for h in range(23, 0, -1):   # (ordinary_day_trade: each village weighs the morning's trip at an hour of its own, the day before)
			w2.time = morning - h * Clock.HOUR
			SettingOut.hour(w2, defs)
		w2.time = morning
		Rounds._day(w2, defs, false)
		var out = null
		for e in w2.living_people():
			if e.ai.has("round") and String(e.ai.round.from) == a:
				out = e
		var sent: bool = out != null or w2.events.any(func(ev): return String(ev.kind) == "round_set" and String(ev.data.get("from", "")) == a and int(ev.t) == w2.time)
		if not sent:
			bad += 1
		elif i == 0 and out != null:
			var said := MapView.round_words(w2, out)
			print("    \"%s\"; wearing %s" % [said, Needs.worn(defs, out)])
			if not said.begins_with("Off to trade for food at "):
				return "on the road for food, they say \"%s\"" % said
			if not Needs.worn(defs, out).has("cloak"):
				return "out into the winter without the cloak in the stores"
	return "" if bad == 0 else "%d mornings of 6 nobody went" % bad


# --- the proof --------------------------------------------------------------------------------------

func the_report_counts_who_went_after_what() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	e.needs["purpose"] = 20.0
	var dl := DayLog.new()
	AI.why_on = true
	AI.why = {}
	dl.reset()
	var before := _saved(w)
	AI.why[e.id] = ["longing", "o:purpose:goal_craft", w.time, ""]
	e.ai["goal"] = "longing"
	before = _saved(w)
	e.tier = 2
	before = _saved(w)
	dl._seeks(w, defs)
	dl.seek_line(w, defs, 1, 1)   # (a day's levels to hold the next against)
	if _saved(w) != before:
		return "the report changed the world"
	e.needs["purpose"] = 30.0
	dl._seeks(w, defs)
	var l: Dictionary = dl.seek_line(w, defs, 2, 1)
	AI.far_served(w, e, "own:purpose:best_trade", 2.0)
	e.needs["purpose"] = 25.0
	dl._levels = {e.id: [{"purpose": 30.0}]}
	dl._seeks(w, defs)
	var l2: Dictionary = dl.seek_line(w, defs, 3, 1)
	AI.why_on = false
	AI.why = {}
	print("    %s, %s; then %s, %s" % [l.sk, l.sw, l2.sk, l2.sw])
	if l.sk.get("purpose", []) != [1, 1, 1] or int(l.sw.get("purpose.goal_craft", 0)) != 1:
		return "one was short, went, and was eased; it says %s" % [l.sk]
	return "" if l2.sk.get("purpose", []) == [1, 1, 0] and int(l2.sw.get("purpose.best_trade", 0)) == 1 else "the day step's work isn't counted, or counts as easing: %s %s" % [l2.sk, l2.sw]


func it_goes_on_the_same_after_a_reload() -> String:
	var w := World.new()   # (the map in the data: a made world's paths are laid otherwise after a reload, in 1.5 too)
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	Sim.run(w, defs, 4 * Clock.HOUR)
	var n := 0
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			e.needs["purpose"] = 15.0
			e.ai["longing"] = {"p": 240, "e": 100, "at": "forge_knife", "u": 40, "out": ["knife"]}
			n += 1
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	for h in 8:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
		var diff := _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "")
		if diff != "":
			return "a saved world went on differently after %d hours: %s" % [h + 1, diff]
	var at_it := 0
	for e in w.living_people():
		at_it += 1 if e.ai.get("longing", {}).has("at") and String(e.ai.longing.at) != "forge_knife" else 0
	print("    %d people wanting, %d took something up for themselves" % [n, at_it])
	return ""


func _diff(a, b, at: String) -> String:
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s.%s only in the first" % [at, k]
			var d := _diff(a[k], b[k], "%s.%s" % [at, k])
			if d != "":
				return d
		return "" if a.size() == b.size() else "%s has more in the second" % at
	if a is Array and b is Array:
		for i in mini(a.size(), b.size()):
			var d := _diff(a[i], b[i], "%s[%d]" % [at, i])
			if d != "":
				return d
		return "" if a.size() == b.size() else "%s: %d and %d" % [at, a.size(), b.size()]
	return "" if a == b else "%s: %s and %s" % [at, str(a).left(120), str(b).left(120)]
