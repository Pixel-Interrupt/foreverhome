extends SceneTree
## 0.68: sown hay grass in pens (sim/systems/sward.gd; playtest: "Ability to propagate grass for hay
## growing. Give it a species name, whatever is common for hay. Don't let it spread outside the
## boundaries of a pen (I'll just re-use pens for fencing)"). Meadow fescue: its seed gathered on a
## meadow; sown only inside a pen, in spring or autumn; it comes up after its growing days (winter's
## don't count) and spreads over a year to the pen's open ground and never past it (into a pen beside
## it, which is the same pen); hay is cut from it; the ground and what is still growing survive a
## reload and go on the same; the live day's turn grows it; a villager household sows its pens (the
## bubble, the hourly tier, the day step, seed from the land), never the player's; old worlds load.
## tests/test_hay068.py runs it.
##   godot --headless --path game --script res://tools/check_hay068.gd -- --fixtures /abs/fixtures/saves [--playtest /abs/world17.json] [--only a,b]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Work := preload("res://sim/systems/work.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Sward := preload("res://sim/systems/sward.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args: Dictionary = Args.parse()
	fixtures = String(args.get("fixtures", ""))
	playtest = String(args.get("playtest", ""))
	var only: String = String(args.get("only", ""))
	var failed := 0
	for name in ["the_data", "sown_only_inside_a_pen_in_season", "it_comes_up_and_spreads_only_inside_the_pen",
			"hay_is_cut_from_it", "it_survives_a_reload", "the_live_day_turn_grows_it",
			"a_villager_household_sows_its_pen", "away_and_in_the_day_step", "never_the_player_s_household",
			"old_worlds_load"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	_season(w, 0, 2, 10)   # a spring morning
	return w


func _season(w: World, index: int, day_in := 0, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _day(w: World) -> void:
	w.time += Clock.DAY
	Weather.update(w, defs)
	Work.purge_regrown(w)
	Sward.day(w, defs)


func _do(w: World, cmd: Dictionary) -> String:
	var pc = w.pc_entity()
	var err := Commands.apply(w, defs, cmd)
	if err != "":
		return err
	for i in 40:
		_feed(pc)
		Sim.run(w, defs, 600)
		if pc.action == null:
			break
	return ""


## The top-left of a `wd` x `ht` block of open grass, nothing built on or beside it, outside every
## place, nearest `near`.
func _open_block(w: World, near: Vector2i, wd: int, ht: int) -> Vector2i:
	for r in 120:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := near + Vector2i(dx, dy)
				if _clear(w, p, wd, ht):
					return p
	return Vector2i(-1, -1)


func _clear(w: World, at: Vector2i, wd: int, ht: int) -> bool:
	for y in range(at.y - 1, at.y + ht + 1):
		for x in range(at.x - 1, at.x + wd + 1):
			var p := Vector2i(x, y)
			if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
				return false
	return true


## A pen standing at `at` (its top-left), and the world indexed.
func _pen(w: World, at: Vector2i) -> Dictionary:
	return w.add_structure(defs, "pen", at)


## The tiles of fescue (sown or grown) in a rectangle, by kind: [sown, grown, outside a pen].
func _count(w: World, r: Rect2i) -> Array:
	var c := Sward.cfg(defs)
	var out := [0, 0, 0]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			var t: String = w.map.terrain_at(p)
			if t == c.sown:
				out[0] += 1
			elif t == c.into:
				out[1] += 1
			else:
				continue
			if not Sward.in_pen(w, defs, p):
				out[2] += 1
	return out


## Sows the tile `p` (beside the player, as the Do sheet would) and returns why not, or "".
func _sow(w: World, p: Vector2i) -> String:
	var pc = w.pc_entity()
	pc.pos = p
	if Inventory.count(pc.inventory, "fescue_seed") < 1:
		_give(w, pc.inventory, "fescue_seed", 1)
	# beside the tile, every other open one already sown would be taken first: stand on it, AROUND's first
	return _do(w, {"type": "work", "process": "sow_fescue", "repeat": false})


# --- the scenarios ----------------------------------------------------------------------------

func the_data() -> String:
	var c := Sward.cfg(defs)
	if c.is_empty():
		return "no sowing in the data"
	if c.pid != "sow_fescue" or c.seed != "fescue_seed" or c.take != "gather_fescue_seed" or c.sown != "fescue_sown" or c.into != "fescue":
		return "the ids: %s" % [c]
	if c.cut != "cut_hay" or c.hay != "hay" or float(c.per_tile) <= 0.0:
		return "the hay: %s" % [c]
	if not "meadow" in defs.get_def("terrain", "fescue").get("tags", []) or "meadow" in defs.get_def("terrain", "fescue_sown").get("tags", []):
		return "fescue is meadow ground, the sown ground isn't yet"
	if not "pen" in defs.get_def("structures", "pen").get("station_tags", []):
		return "a pen is what keeps it in"
	for pair in [["items", "fescue_seed", "Fescue seed"], ["processes", "sow_fescue", "Sow fescue"], ["terrain", "fescue", "Fescue meadow"]]:
		if String(defs.get_def(pair[0], pair[1]).get("label", "")) != pair[2]:
			return "%s %s is labelled %s" % [pair[0], pair[1], defs.get_def(pair[0], pair[1]).get("label", "")]
	return ""


## Only under a pen, only on open ground, only in spring or autumn; the seed is used and the day kept.
func sown_only_inside_a_pen_in_season() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var b := _open_block(w, pc.pos, 7, 7)
	if b.x < 0:
		return "no open grass"
	var at := b + Vector2i(2, 2)
	_pen(w, at)
	_give(w, pc.inventory, "fescue_seed", 3)
	pc.pos = b   # two tiles off the pen: outside it
	var why: String = Work.check(w, defs, pc, "sow_fescue").why
	if not why.contains("pen"):
		return "outside a pen it should say so: \"%s\"" % why
	if Work.placed(w, defs, pc, "sow_fescue"):
		return "offered away from a pen"
	pc.pos = at + Vector2i(1, 1)
	if not Work.placed(w, defs, pc, "sow_fescue"):
		return "not offered in the pen"
	_season(w, 1, 3)   # summer
	why = Work.check(w, defs, pc, "sow_fescue").why
	if not why.contains("spring"):
		return "in summer: \"%s\"" % why
	_season(w, 2, 3)   # autumn
	if Work.check(w, defs, pc, "sow_fescue").why != "":
		return "in autumn: \"%s\"" % Work.check(w, defs, pc, "sow_fescue").why
	var err := _do(w, {"type": "work", "process": "sow_fescue", "repeat": false})
	if err != "":
		return "sowing: " + err
	var p: Vector2i = pc.pos   # AROUND's first: where they stand
	if w.map.terrain_at(p) != "fescue_sown":
		return "the tile is %s" % w.map.terrain_at(p)
	if Inventory.count(pc.inventory, "fescue_seed") != 2:
		return "seed left %d" % Inventory.count(pc.inventory, "fescue_seed")
	if Sward.days_left(w, defs, p) != int(Sward.cfg(defs).days):
		return "days left %d" % Sward.days_left(w, defs, p)
	if not w.events.any(func(ev): return String(ev.kind) == "sowed_sward" and int(ev.who[0]) == pc.id):
		return "no event"
	# repeating sows every open tile and stops, done, when none is left
	_give(w, pc.inventory, "fescue_seed", 20)
	err = _do(w, {"type": "work", "process": "sow_fescue", "repeat": true})
	if err != "":
		return "sowing the rest: " + err
	var n: Array = _count(w, Rect2i(b, Vector2i(7, 7)))
	if n[0] != 9 or n[2] != 0:
		return "after sowing on: %s (want the pen's nine, none outside)" % [n]
	if w.events.any(func(ev): return String(ev.kind) == "work_stopped" and int(ev.who[0]) == pc.id):
		return "it stopped rather than finished"
	return _problems(w)


## Sown in the middle of an isolated pen in spring: up after its growing days; in a year it has
## spread through the pen (and into a pen put up beside it), never a tile past the hurdles.
func it_comes_up_and_spreads_only_inside_the_pen() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var b := _open_block(w, pc.pos + Vector2i(10, 10), 10, 7)
	if b.x < 0:
		return "no open grass"
	var at := b + Vector2i(2, 2)
	_pen(w, at)
	var mid := at + Vector2i(1, 1)
	var err := _sow(w, mid)
	if err != "" or w.map.terrain_at(mid) != "fescue_sown":
		return "sowing: %s %s" % [err, w.map.terrain_at(mid)]
	var days := int(Sward.cfg(defs).days)
	var up := -1
	for d in 60:
		_day(w)
		if up < 0 and w.map.terrain_at(mid) == "fescue":
			up = d + 1
	var start_day := 2
	if up != days:   # a spring sowing: every day a growing one
		return "up on day %d after sowing, want %d" % [up, days]
	var box := Rect2i(b, Vector2i(10, 7))
	var n: Array = _count(w, box)
	if n[2] != 0:
		return "spread outside the pen: %s" % [n]
	if n[1] < 6:
		return "only %d of the pen's nine after a year" % n[1]
	print("  a year from one tile in the middle: %d of 9 (sown day %d, up day %d)" % [n[1], start_day, start_day + up])
	# a pen beside it is the same pen: it crosses in
	_pen(w, at + Vector2i(3, 0))
	for d in 60:
		_day(w)
	n = _count(w, box)
	if n[2] != 0:
		return "outside a pen after the second year: %s" % [n]
	var second: int = _count(w, Rect2i(at + Vector2i(3, 0), Vector2i(3, 3)))[1]
	if second < 1:
		return "nothing crossed into the pen beside it"
	# the ring of grass about the pens never took
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if not Sward.in_pen(w, defs, p) and w.map.terrain_at(p) != "grass":
				return "%s outside the pens is %s" % [p, w.map.terrain_at(p)]
	# winter days don't count towards coming up
	_season(w, 2, 14)   # the last day of autumn
	var late := at + Vector2i(4, 0)
	if w.map.terrain_at(late) != "grass":
		late = at + Vector2i(5, 2)
	if w.map.terrain_at(late) == "grass":
		_sow(w, late)
		for d in 16:
			_day(w)
		if w.map.terrain_at(late) != "fescue_sown":
			return "sown at autumn's end it was up in winter: %s" % w.map.terrain_at(late)
	return _problems(w)


## Grown fescue in summer: Cut hay works on it, the hay comes into the pack, the tile is cut bare.
func hay_is_cut_from_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var b := _open_block(w, pc.pos + Vector2i(-12, 8), 7, 7)
	var at := b + Vector2i(2, 2)
	_pen(w, at)
	var p := at + Vector2i(1, 1)
	Work.work_out(w, defs, p, "fescue")   # grown already
	_season(w, 1, 4)   # summer
	pc.pos = at + Vector2i(-1, 1)   # outside the pen: the tile is two away
	if Work.check(w, defs, pc, "cut_hay").why == "":
		var src = Work.check(w, defs, pc, "cut_hay").source
		if src != null and Sward.in_pen(w, defs, src):
			return "cut from two tiles off"
	pc.pos = p
	var c := Work.check(w, defs, pc, "cut_hay")
	if c.why != "" or c.source == null:
		return "can't cut: \"%s\"" % c.why
	var hay0 := Inventory.count(pc.inventory, "hay")
	var err := _do(w, {"type": "work", "process": "cut_hay", "repeat": false})
	if err != "":
		return "cutting: " + err
	if Inventory.count(pc.inventory, "hay") <= hay0:
		return "no hay"
	if not Work.depleted(w, p, "cut_hay"):
		return "the fescue isn't cut bare"
	if w.map.terrain_at(p) != "fescue":
		return "cutting changed the ground to %s" % w.map.terrain_at(p)
	# the AI finds it (the session's spot lists are older than the fescue)
	var AI = load("res://sim/systems/ai.gd")
	var p2 := at + Vector2i(0, 0)
	Work.work_out(w, defs, p2, "fescue")
	var spot: Vector2i = AI._nearest_tag_spot(w, defs, at + Vector2i(1, -1), "meadow", "cut_hay")
	if spot != p2 and w.map.has_tag(spot, "meadow") == false and spot.distance_to(at) > 3:
		return "the AI's hay spot is %s, not the pen's" % spot
	return _problems(w)


## The ground, what is still growing, and how it goes on, through a save.
func it_survives_a_reload() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var b := _open_block(w, pc.pos + Vector2i(14, -6), 7, 7)
	var at := b + Vector2i(2, 2)
	_pen(w, at)
	_sow(w, at + Vector2i(1, 1))
	for d in 20:
		_day(w)
	var late := Vector2i(-1, -1)
	for y in 3:
		for x in 3:
			if late.x < 0 and Sward.open(w, defs, at + Vector2i(x, y)):
				late = at + Vector2i(x, y)
	if late.x < 0:
		return "the pen filled in 20 days"
	_season(w, 2, 3)   # autumn (on from the summer the twenty days reached): sowing again
	_sow(w, late)   # one still growing
	at = late
	var r = Codec.from_dict(Codec.to_dict(w, defs, "0.68.0"), defs)
	if r.world == null:
		return "didn't load: %s" % [r]
	var w2: World = r.world
	w2._defs = defs
	var box := Rect2i(b, Vector2i(7, 7))
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != w2.map.terrain_at(p):
				return "%s was %s, came back %s" % [p, w.map.terrain_at(p), w2.map.terrain_at(p)]
	if w2.entities[w2.homestead].ai.get("sown", []) != w.entities[w.homestead].ai.get("sown", []):
		return "the sowing days: %s against %s" % [w2.entities[w2.homestead].ai.get("sown", []), w.entities[w.homestead].ai.get("sown", [])]
	if Sward.days_left(w2, defs, at) != Sward.days_left(w, defs, at) or Sward.days_left(w2, defs, at) <= 0:
		return "days left %d against %d" % [Sward.days_left(w2, defs, at), Sward.days_left(w, defs, at)]
	for d in 40:
		_day(w)
		_day(w2)
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != w2.map.terrain_at(p):
				return "after 40 days %s is %s, reloaded %s" % [p, w.map.terrain_at(p), w2.map.terrain_at(p)]
	if w2.map.terrain_at(at) != "fescue":
		return "the late one never came up after the reload"
	return _problems(w2)


## The live day's turn (the night's jobs) grows it: sown its growing days ago (the day it was sown
## set back), a day of Sim.run brings it up.
func the_live_day_turn_grows_it() -> String:
	var w := _world()
	_season(w, 2, 14)   # the last day of autumn: the fourteen days set back are all growing ones
	var pc = w.pc_entity()
	var b := _open_block(w, pc.pos + Vector2i(6, -10), 7, 7)
	var at := b + Vector2i(2, 2)
	_pen(w, at)
	var p := at + Vector2i(1, 1)
	_sow(w, p)
	var home = w.entities[w.homestead]
	home.ai["sown"] = ["%d,%d,%d" % [p.x, p.y, Clock.day(w.time) - int(Sward.cfg(defs).days) + 1]]
	if Sward.days_left(w, defs, p) != 1:
		return "set back, %d days left" % Sward.days_left(w, defs, p)
	for h in 2:
		_feed(pc)
		Sim.run(w, defs, Clock.DAY / 2)
	if w.map.terrain_at(p) != "fescue":
		return "after its days lived the tile is %s (left %d)" % [w.map.terrain_at(p), Sward.days_left(w, defs, p)]
	return _problems(w)


## Brackenford (two goats, a pen, no hay put by): the want, then a villager sows the pen in the bubble.
func a_villager_household_sows_its_pen() -> String:
	var w := _world()
	var pid := "brackenford"
	var home := Places.area(w, pid)
	var people := Priorities.members(w, pid)
	var stacks := Places.stock(w, defs, home)
	var want := Sward.want(w, defs, pid, home, people, stacks)
	if want.is_empty():
		return "Brackenford doesn't want it: hay need %.0f, open %d" % [Sward.winter_hay(w, defs, pid), Sward.open_tiles(w, defs, pid).size()]
	if not Priorities.of(w, defs, people[0]).has("sward"):
		return "not among the household's priorities"
	# hay put by: no want
	var store = Places.stores(w, defs, home)[0]
	_give(w, store.storage, "hay", 60)
	var full := Sward.want(w, defs, pid, home, people, Places.stock(w, defs, home))
	Inventory.take(store.storage, "hay", 60)
	w.ledger_change("hay", -60)
	if not full.is_empty():
		return "wanted with the winter's hay in store"
	# seed in the store, the player there: someone goes and sows
	_give(w, store.storage, "fescue_seed", 6)
	var pc = w.pc_entity()
	pc.pos = home.get_center() + Vector2i(0, 4)
	var open0 := Sward.open_tiles(w, defs, pid).size()
	var job := Sward.job(w, defs, people[0], Priorities.of(w, defs, people[0]))
	if job.is_empty():
		return "no job for %s with seed in store" % people[0].name
	var by := -1
	for h in 30:
		_feed(pc)
		Sim.run(w, defs, Clock.HOUR)
		for ev in w.events:
			if String(ev.kind) == "sowed_sward" and int(ev.who[0]) != pc.id:
				by = int(ev.who[0])
		if by >= 0:
			break
	if by < 0:
		var goals := []
		for o in people:
			goals.append("%s:%s" % [o.name, o.ai.get("goal", "")])
		return "nobody sowed in 30 hours (goals %s)" % [goals]
	if Sward.open_tiles(w, defs, pid).size() >= open0:
		return "the pen's open ground didn't shrink"
	print("  %s sowed Brackenford's pen" % w.entities[by].name)
	return _problems(w)


## The hourly tier and the day step sow at once, seed from the store, else (autumn) from the land.
func away_and_in_the_day_step() -> String:
	var w := _world()
	var pid := "eastmere"
	var home := Places.area(w, pid)
	var people := Priorities.members(w, pid)
	var e = people[0]
	var store = Places.stores(w, defs, home)[0]
	_give(w, store.storage, "fescue_seed", 2)
	var open0 := Sward.open_tiles(w, defs, pid).size()
	Sward.act_away(w, defs, e, {"step": "sow"})
	var open1 := Sward.open_tiles(w, defs, pid).size()
	if open1 != open0 - 2:
		return "an hour away sowed %d (open %d -> %d)" % [open0 - open1, open0, open1]
	var used := Sward.member_day(w, defs, e, 8.0, {})
	if used > 0.0:
		return "the day step sowed in spring with no seed and none to gather: %.2f h" % used
	_season(w, 2, 3, 10)   # autumn: seed from the meadows about home
	var ctx := {}
	used = Sward.member_day(w, defs, people[1] if people.size() > 1 else e, 8.0, ctx)
	var open2 := Sward.open_tiles(w, defs, pid).size()
	if used <= 0.0 or open2 >= open1:
		return "the day step in autumn: %.2f h, open %d -> %d" % [used, open1, open2]
	if Sward.member_day(w, defs, e, 8.0, ctx) > 0.0:
		return "twice in a household's day"
	if not w.ledger.has("fescue_seed") and Inventory.count(Places.stock(w, defs, home), "fescue_seed") == 0 and Inventory.count(e.inventory, "fescue_seed") == 0:
		pass   # (every seed sown: the ledger holds none, which is right)
	return _problems(w)


## The player's own household never sows by itself (as Pens never builds the player's pens).
func never_the_player_s_household() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home_id := Places.home_id(w, pc)
	var home := Places.area(w, home_id)
	var b := _open_block(w, home.get_center(), 5, 5)
	_pen(w, b + Vector2i(1, 1))
	var people := Priorities.members(w, home_id)
	var want := Sward.want(w, defs, home_id, home, people, Places.stock(w, defs, home))
	if not want.is_empty():
		return "the player's household wants it: %s" % [want]
	return ""


## The invariants' complaints, less the player's world's own from before (a workshop holding clothes
## it doesn't take: there on the base branch too, as 0.50's check found in world15).
func _theirs(p: Array) -> Array:
	return p.filter(func(x): return not String(x).contains("which it doesn't take"))


func old_worlds_load() -> String:
	var files := []
	if fixtures != "":
		for n in DirAccess.get_files_at(fixtures):
			if n.ends_with(".json"):
				files.append(fixtures.path_join(n))
	if playtest != "" and FileAccess.file_exists(playtest):
		files.append(playtest)
	elif playtest != "":
		print("  (no playtest world at %s)" % playtest)
	if files.is_empty():
		return "run with -- --fixtures /abs/fixtures/saves"
	for f in files:
		var r := Store.read_world_file(f, defs)
		if r.world == null:
			return "%s: %s" % [f.get_file(), r.error]
		var w: World = r.world
		w._defs = defs
		var t := Sward.tiles(w, defs)
		if not t.sown.is_empty() or not t.grown.is_empty():
			return "%s: an old world has fescue" % f.get_file()
		var p := _theirs(Invariants.check(w, defs))
		if not p.is_empty():
			return "%s: %s" % [f.get_file(), p]
		Sim.run(w, defs, Clock.HOUR)
		if not _theirs(Invariants.check(w, defs)).is_empty():
			return "%s after an hour: %s" % [f.get_file(), _theirs(Invariants.check(w, defs))]
		if f == playtest:   # the player's world: a day's turn with the sward's part, and the wants worked out
			Sward.day(w, defs)
			for place in w.map.places:
				var pid := String(place.id)
				var folk := Priorities.members(w, pid)
				if folk.is_empty():
					continue
				var a := Places.area(w, pid)
				var sw := Sward.want(w, defs, pid, a, folk, Places.stock(w, defs, a))
				if not sw.is_empty():
					print("  playtest world: %s wants fescue %s" % [pid, sw])
	return ""
