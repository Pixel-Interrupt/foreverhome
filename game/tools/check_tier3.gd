extends SceneTree
## 0.49: tier 3 (systems/tier3.gd): far villages live a day at a time. Who goes and who never
## does, held people kept in tier 2, the hysteresis both ways, a far village's month, a trader,
## a raid, a friend calling from one, a reload mid-way, the walk to Brackenford, an older world,
## a skip. tests/test_tier3.py runs it.
##   godot --headless --path game --script res://tools/check_tier3.gd -- --fixtures /abs/fixtures/saves [--only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Far := preload("res://sim/systems/far.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const VILLAGE := Vector2i(203, 123)   # Brackenford's green
const SETTLE := 2 * Tier3.UPDATE_EVERY * Clock.MINUTE   # long enough for two of the tiers' updates (out of the bubble, then far)
const HOME := Vector2i(52, 131)

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = args.get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["far_villages_go_and_home_never_does", "held_people_stay_in_tier_2", "hysteresis_both_ways",
			"a_far_village_lives_a_month", "a_trader_calls_at_a_far_village", "a_raid_from_one_far_village_on_another",
			"a_friend_calls_from_a_far_village", "a_reload_mid_way_goes_on_the_same", "walking_to_brackenford_lifts_it_in_time",
			"an_older_world_drops_into_tier_3", "a_skip_takes_everyone_and_gives_them_back"]:
		if only.has("--only") and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _people(w: World, place: String) -> Array:
	return w.living_people().filter(func(e): return e.id != w.pc and Places.home_id(w, e) == place)


func _tiers(people: Array) -> Dictionary:
	var out := {}
	for e in people:
		out[e.tier] = int(out.get(e.tier, 0)) + 1
	return out


## Time run with the player character's needs kept met; returns the invariant problems seen
## (every game hour, and those the moves between tiers recorded).
func _run(w: World, seconds: int, step := Clock.HOUR) -> PackedStringArray:
	var pc := w.pc_entity()
	var out := PackedStringArray()
	var seen := w.events.size()
	while seconds > 0:
		var s := mini(step, seconds)
		Sim.run(w, defs, s)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		seconds -= s
		out.append_array(Invariants.check(w, defs))
		for i in range(seen, w.events.size()):
			if w.events[i].kind == "invariant_failed":
				out.append_array(w.events[i].data.problems)
		seen = w.events.size()
		if not out.is_empty():
			return out
	return out


func _walk_to(w: World, to: Vector2i) -> PackedStringArray:
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y})
	if err != "":
		return PackedStringArray([err])
	var out := PackedStringArray()
	for i in 8:
		out.append_array(_run(w, Clock.HOUR))
		if w.pc_entity().action == null or not out.is_empty():
			break
	return out


## The player set down at `at` (the nearest open tile), standing.
func _put_pc(w: World, at: Vector2i) -> void:
	var pc := w.pc_entity()
	pc.action = null
	pc.pos = _open_near(w, at)


func _open_near(w: World, at: Vector2i) -> Vector2i:
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := at + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
					return p
	return at


## A tile on Eastmere's row, `d` tiles west of its area (the reach the tiers measure).
func _west_of(w: World, place: String, d: int) -> Vector2i:
	var a := Places.area(w, place)
	return Vector2i(a.position.x - d, a.position.y + a.size.y / 2)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _food_need(defs_) -> String:
	for id in defs_.ids("needs"):
		if defs_.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			return id
	return ""


# --- scenarios ------------------------------------------------------------------------

func far_villages_go_and_home_never_does() -> String:
	var w := _world()
	var bad := _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	var east := _people(w, "eastmere")
	var brack := _people(w, "brackenford")
	if east.is_empty() or brack.is_empty():
		return "the map should have people at Eastmere and Brackenford"
	for e in east + brack:
		if e.tier != 3 and Tier3.held(w, e) == "":
			return "at the homestead, %s of %s should be in tier 3 (tier %d)" % [e.name, Places.home_id(w, e), e.tier]
		if e.tier == 3 and Tier3.held(w, e) != "":
			return "%s is held (%s) but in tier 3" % [e.name, Tier3.held(w, e)]
	if not east.all(func(e): return e.tier == 3):
		return "nobody at Eastmere is held in a new world: all should be far (%s)" % _tiers(east)
	for e in _people(w, "homestead") + _people(w, "hermitage"):
		if e.tier == 3:
			return "%s (%s) is near: not tier 3" % [e.name, Places.home_id(w, e)]
	# Brackenford's animals stay with the people held in tier 2 (Orrin employs Bree: their AI tends
	# the herd); once the work ends the household goes, and its animals with it.
	var herd := []
	for id in w.entity_ids():
		var a = w.entities[id]
		if a.kind == "animal" and a.alive and int(a.owner) == int(w.place_ids["brackenford"]):
			herd.append(a)
	if herd.is_empty():
		return "(Brackenford should keep animals in a new world)"
	if brack.any(func(e): return Tier3.held(w, e) != "") and herd.any(func(a): return a.tier != 2):
		return "with someone held at home, Brackenford's animals stay in tier 2 (%s)" % _tiers(herd)
	for b in w.bonds.duplicate():
		if b.type == "employer":
			Social.end(w, b, "test")
	bad = _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	if brack.any(func(e): return e.tier != 3) or herd.any(func(a): return a.tier != 3):
		return "with nobody held, Brackenford and its animals go to tier 3 (%s; %s)" % [_tiers(brack), _tiers(herd)]
	# The player at Eastmere: their own home is further than the radius, and never goes.
	_put_pc(w, Places.area(w, "eastmere").get_center())
	bad = _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	var home := _people(w, "homestead")
	if home.is_empty() or home.any(func(e): return e.tier == 3):
		return "the player's own household never goes to tier 3 (%s)" % _tiers(home)
	if Tier3.reach(Places.area(w, "homestead"), w.pc_entity().pos) <= Tier3.radius(defs):
		return "(the homestead should be beyond the radius from Eastmere)"
	if _people(w, "eastmere").any(func(e): return e.tier == 3):
		return "with the player there, Eastmere is out of tier 3 (%s)" % _tiers(_people(w, "eastmere"))
	return ""


func held_people_stay_in_tier_2() -> String:
	var w := _world()
	_run(w, SETTLE, Clock.MINUTE)
	var east := _people(w, "eastmere")
	var x = east[0]
	var y = east[1]
	x.ai["calling"] = {"from": w.time + 5 * Clock.DAY, "until": w.time + 6 * Clock.DAY, "met": false}
	y.in_break = true
	var bad := _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	if x.tier != 2 or y.tier != 2:
		return "a caller (%d) and someone in a break (%d) live an hour at a time" % [x.tier, y.tier]
	if east.slice(2).any(func(e): return e.tier != 3):
		return "the rest of Eastmere stays in tier 3 (%s)" % _tiers(east)
	if x.t2.has(Tier3.KEY) or y.t2.has(Tier3.KEY):
		return "out of tier 3, their clock goes"
	x.ai.erase("calling")
	y.in_break = false
	bad = _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	if x.tier != 3 or y.tier != 3:
		return "once free they go back to tier 3 (%d, %d)" % [x.tier, y.tier]
	return ""


func hysteresis_both_ways() -> String:
	var w := _world()
	var r := int(Tier3.radius(defs))
	var h := int(Tier3.hysteresis(defs))
	var east := _people(w, "eastmere")
	# [distance west of Eastmere, the tier its people should be in after it]
	for step in [[r + h + 6, 3], [r + 6, 3], [r - 1, 2], [r + 6, 2], [r + h + 6, 3]]:
		_put_pc(w, _west_of(w, "eastmere", step[0]))
		var d := Tier3.reach(Places.area(w, "eastmere"), w.pc_entity().pos)
		var bad := _run(w, SETTLE, Clock.MINUTE)
		if not bad.is_empty():
			return "at %.0f tiles: %s" % [d, "; ".join(bad)]
		if east.any(func(e): return e.tier != int(step[1])):
			return "at %.0f tiles from Eastmere its people should be in tier %d (%s)" % [d, step[1], _tiers(east)]
	return ""


func a_far_village_lives_a_month() -> String:
	var w := _world(11)
	var food := _food_need(defs)
	var far_ids := {}
	var start := 0
	_run(w, SETTLE, Clock.MINUTE)
	for e in _people(w, "eastmere") + _people(w, "brackenford"):
		far_ids[e.id] = true
		start += 1
	var seen := w.events.size()
	var short_beside_full := PackedStringArray()
	var fed := 0.0
	var counted := 0
	for day in 30:
		var bad := _run(w, Clock.DAY)
		if not bad.is_empty():
			return "day %d: %s" % [day, "; ".join(bad)]
		for pid in ["eastmere", "brackenford"]:
			var days: float = float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days)
			for e in _people(w, pid):
				if e.tier != 3:
					continue
				fed += float(e.needs.get(food, 0.0))
				counted += 1
				if float(e.needs.get(food, 100.0)) < 20.0 and days > 3.0:
					short_beside_full.append("%s day %d (%.0f, %.1f days at home)" % [e.name, day, e.needs[food], days])
	if not short_beside_full.is_empty():
		return "nobody goes hungry beside full stores: %s" % ", ".join(short_beside_full.slice(0, 5))
	var deaths := []
	var made := 0
	var lived_far := 0
	for i in range(seen, w.events.size()):
		var ev: Dictionary = w.events[i]
		if ev.who.is_empty() or not far_ids.has(int(ev.who[0])):
			continue
		if ev.kind == "died":
			deaths.append("%s (%s)" % [w.entities[int(ev.who[0])].name, ev.data.get("cause", "?")])
			if String(ev.data.get("cause", "")) in ["hunger", "thirst"]:
				return "%s died of %s in a month (far)" % [w.entities[int(ev.who[0])].name, ev.data.cause]
		if ev.kind == "made":
			made += 1
	for id in far_ids:
		if int(w.entities[id].t2.get(Tier3.KEY, -1)) >= 0:
			lived_far += 1
	if counted == 0 or fed / counted < 45.0:
		return "the far villages should eat: their food need averaged %.0f" % (fed / maxi(1, counted))
	if made < 20:
		return "the far villages should work: %d things made in a month" % made
	if deaths.size() * 3 > start:
		return "a far village's month shouldn't kill a third of them: %s" % [deaths]
	if lived_far < start / 2:
		return "most of them should still be living a day at a time (%d of %d)" % [lived_far, start]
	return ""


func a_trader_calls_at_a_far_village() -> String:
	var w := _world()
	_run(w, Clock.HOUR)
	var p: Dictionary = {}
	for fp in w.far.places:
		if String(fp.gate) == "east":
			p = fp
			break
	if p.is_empty():
		return "(no far place at the east gate in this world)"
	var store: Dictionary = Raids.store_in(w, Places.area(w, "eastmere"))
	Inventory.add(store.storage, "coin", 20)
	w.ledger_change("coin", 20)
	w.far.due = {"from": int(p.id), "at": w.time}
	var at_east := false
	var tiers_then := {}
	for hour in 60:
		var bad := _run(w, Clock.HOUR)
		if not bad.is_empty():
			return "; ".join(bad)
		for ev in w.events:
			if ev.kind == "trader_at" and String(ev.data.get("place", "")) == "eastmere" and not at_east:
				at_east = true
				tiers_then = _tiers(_people(w, "eastmere"))
		if at_east and Far.trader(w) == null:
			break
	if not at_east:
		return "the trader should call at Eastmere"
	if int(tiers_then.get(3, 0)) == 0:
		return "Eastmere should be living a day at a time while the trader calls (%s)" % tiers_then
	if not w.events.any(func(ev): return ev.kind == "trader_dealt" and String(ev.data.get("place", "")) == "eastmere") \
			and not w.events.any(func(ev): return ev.kind == "trader_at" and String(ev.data.get("place", "")) == "eastmere"):
		return "the trader should deal at Eastmere's store"
	return ""


## Eastmere's stores emptied and one of them hungry at nightfall: they set out (held, in tier 2)
## for the fullest store, Brackenford's (in tier 3), rob it, come home and go back to tier 3.
func a_raid_from_one_far_village_on_another() -> String:
	var w := _world()
	var food := _food_need(defs)
	while Clock.hour(w.time) != 22 or w.time % Clock.HOUR != 0:
		Sim.run(w, defs, Clock.MINUTE * 10)
	var x = _people(w, "eastmere")[0]
	for s in Places.stores(w, defs, Places.area(w, "eastmere")):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -int(st.qty))
				s.storage.erase(st)
	for st in x.inventory.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -int(st.qty))
			x.inventory.erase(st)
	x.needs[food] = 15.0
	# 0.85: a thief weighs the odds of every place with food; this scenario is a raid on Brackenford
	for p in w.map.places:
		if String(p.id) in ["brackenford", "eastmere"]:
			continue
		for sto in Places.stores(w, defs, Places.area(w, String(p.id))):
			for stack in sto.storage.duplicate():
				if float(defs.get_def("items", stack.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					w.ledger_change(stack.item, -int(stack.qty))
					sto.storage.erase(stack)
	var bs: Dictionary = Raids.store_in(w, Places.area(w, "brackenford"))
	Inventory.add(bs.storage, "dried_berries", 80)
	w.ledger_change("dried_berries", 80)
	var brack := _people(w, "brackenford")
	var before := {}
	for o in brack:
		before[o.id] = Social.opinion(w, o.id, x.id)
	var set_out := false
	var raided := false
	var held_seen := false
	# 0.54.2: the scenario is the raid's tiers, not the watch's roll (0.50: a watch Brackenford
	# keeps turns a thief back by chance, and whether it keeps one this night moves with every
	# draw before it): no catching for this one
	var catch_was: float = float(defs.config.trouble.watch.catch)
	defs.config.trouble.watch.catch = 0.0
	Raids.always_dare = true   # (0.84 folk: the raid's tiers here; how often the desperate dare is check_folk084's)
	for hour in 60:
		var bad := _run(w, Clock.HOUR)
		if not bad.is_empty():
			return "; ".join(bad)
		if x.ai.has("raid"):
			set_out = true
			held_seen = held_seen or x.tier == 2
			if x.tier == 3:   # (set out on the hour, after this minute's tiers: out of tier 3 the next)
				Sim.run(w, defs, SETTLE)
				if x.ai.has("raid") and x.tier == 3:
					return "a raider is held in tier 2 on the road"
		for ev in w.events:
			if ev.kind == "raided" and not ev.who.is_empty() and int(ev.who[0]) == x.id:
				raided = true
				if String(ev.data.get("from", "")) != "brackenford":
					return "the raid should be on the fullest store, Brackenford's (%s)" % ev.data
		if raided and not x.ai.has("raid") and x.tier == 3:
			break
	defs.config.trouble.watch.catch = catch_was
	Raids.always_dare = false
	if not set_out or not held_seen:
		return "a desperate Eastmere villager should set out to raid (set out %s, in tier 2 %s)" % [set_out, held_seen]
	if not raided:
		return "the raid should reach Brackenford's store"
	if brack.any(func(o): return o.tier == 1):
		return "(Brackenford should have stayed far)"
	if not brack.all(func(o): return not o.alive or Social.opinion(w, o.id, x.id) < float(before[o.id])):
		return "the robbed think less of the raider"
	if x.tier != 3:
		return "home again, the raider goes back to tier 3 (tier %d)" % x.tier
	return ""


func a_friend_calls_from_a_far_village() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for b in w.bonds.duplicate():   # (Orrin employs Bree: both held in tier 2; let the work go)
		if b.type == "employer":
			Social.end(w, b, "test")
	_run(w, SETTLE, Clock.MINUTE)
	var x = null
	for e in _people(w, "brackenford"):
		if e.tier == 3:
			x = e
			break
	if x == null:
		return "(nobody of Brackenford in tier 3)"
	if Social.bonds_between(w, pc.id, x.id, "friend").is_empty():
		Social.form(w, "friend", pc.id, x.id)
	w.opinions[Vector2i(x.id, pc.id)] = 60.0
	w.opinions[Vector2i(pc.id, x.id)] = 60.0
	while Clock.hour(w.time) != 7:
		_run(w, Clock.HOUR)
	x.ai["calling"] = {"from": w.time + Clock.HOUR, "until": w.time + 10 * Clock.HOUR, "met": false}
	var bad := _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	if x.tier != 2:
		return "a caller comes out of tier 3 for the journey (tier %d)" % x.tier
	var visited := false
	for hour in 14:
		bad = _run(w, Clock.HOUR)
		if not bad.is_empty():
			return "; ".join(bad)
		visited = visited or w.events.any(func(ev): return ev.kind == "visit" and int(ev.who[0]) == x.id)
		if x.tier == 3 and x.ai.has("calling"):
			return "the caller is held in tier 2 until the call is over"
	if not visited:
		return "the friend should arrive and call (tier %d, at %s, player at %s)" % [x.tier, x.pos, pc.pos]
	for hour in 30:
		bad = _run(w, Clock.HOUR)
		if not bad.is_empty():
			return "; ".join(bad)
		if x.tier == 3:
			return ""
	return "home again after the call, they go back to tier 3 (tier %d, at %s, calling %s)" % [x.tier, x.pos, x.ai.has("calling")]


func a_reload_mid_way_goes_on_the_same() -> String:
	var dir := ProjectSettings.globalize_path("user://check_tier3_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(5)
	_run(w, Clock.DAY)
	# into a far village's members' hour, some of them done for the day and some not
	var at := Tier3.at_of_day("brackenford") + 20 * Clock.MINUTE
	while w.time % Clock.DAY != at:
		Sim.run(w, defs, Clock.MINUTE)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	w2.checks = true
	if _form(w) != _form(w2):
		s.wipe()
		return "the reloaded world isn't the saved one"
	for x in [w, w2]:
		Sim.run(x, defs, 30 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "tier 3 went differently after a reload"


## The player walks from the homestead to Brackenford: the village comes out of tier 3 well
## before the bubble reaches it, each villager has an hour in tier 2 first, and nobody comes
## into the bubble anywhere near the player.
func walking_to_brackenford_lifts_it_in_time() -> String:
	var w := _world()
	for b in w.bonds.duplicate():   # (Orrin employs Bree: both held in tier 2; let the work go)
		if b.type == "employer":
			Social.end(w, b, "test")
	_run(w, SETTLE, Clock.MINUTE)
	var brack := _people(w, "brackenford")
	var far_at_start := brack.filter(func(e): return e.tier == 3)
	if far_at_start.is_empty():
		return "(Brackenford should start far)"
	var lifted := {}
	var bubbled := {}
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": VILLAGE.x, "y": VILLAGE.y})
	if err != "":
		return err
	var pc := w.pc_entity()
	var seen := w.events.size()
	for tick in 8 * 720:
		Sim.step(w, defs)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		for e in far_at_start:
			if e.tier == 2 and not lifted.has(e.id):
				lifted[e.id] = w.time
			if e.tier == 1 and not bubbled.has(e.id):
				bubbled[e.id] = w.time
				if not lifted.has(e.id):
					return "%s came straight from tier 3 into the bubble" % e.name
				if w.time - int(lifted[e.id]) < Clock.HOUR:
					return "%s had only %d minutes in tier 2 before the bubble" % [e.name, (w.time - int(lifted[e.id])) / 60]
				if (Vector2(e.pos) - Vector2(pc.pos)).length() < 20.0:
					return "%s came into the bubble %.0f tiles from the player, in sight" % [e.name, (Vector2(e.pos) - Vector2(pc.pos)).length()]
		if pc.action == null:
			break
	for i in range(seen, w.events.size()):
		if w.events[i].kind == "invariant_failed":
			return "; ".join(w.events[i].data.problems)
	if pc.action != null:
		return "the walk should end in Brackenford (at %s)" % pc.pos
	if far_at_start.any(func(e): return e.alive and e.tier == 3):
		return "in Brackenford nobody of it is far (%s)" % _tiers(far_at_start)
	return ""


func an_older_world_drops_into_tier_3() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v14_peoples.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	w.checks = true
	var bad := _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	var east := _people(w, "eastmere")
	if east.is_empty() or not east.any(func(e): return e.tier == 3):
		return "an older world's far village goes to tier 3 on its first updates (%s)" % _tiers(east)
	bad = _run(w, Clock.DAY)
	return "" if bad.is_empty() else "; ".join(bad)


func a_skip_takes_everyone_and_gives_them_back() -> String:
	var w := _world()
	_run(w, 6 * Clock.HOUR)
	if not _people(w, "eastmere").any(func(e): return e.tier == 3):
		return "(Eastmere should be far)"
	Skip.begin(w, defs)
	for e in w.living_people():
		if e.tier == 3 or e.t2.has(Tier3.KEY):
			return "the skip's day step has everyone: %s is still in tier 3" % e.name
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "; ".join(p)
	Skip.run(w, defs, 3)
	Skip.finish(w, defs, 0)
	var bad := _run(w, SETTLE, Clock.MINUTE)
	if not bad.is_empty():
		return "; ".join(bad)
	var pc_home := Places.home_id(w, w.pc_entity())
	for pid in ["eastmere", "brackenford"]:
		if pid != pc_home and Tier3.reach(Places.area(w, pid), w.pc_entity().pos) > Tier3.radius(defs) + Tier3.hysteresis(defs) \
				and _people(w, pid).any(func(e): return e.tier != 3 and Tier3.held(w, e) == ""):
			return "after the skip %s is far again (%s)" % [pid, _tiers(_people(w, pid))]
	return ""
