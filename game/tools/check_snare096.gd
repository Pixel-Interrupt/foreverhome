extends SceneTree
## 0.96, snares (systems/snares.gd): setting one (and the refusals), the catch's rate over days, the
## 3x3's weighting, spoiled and fox-taken catches, the Land's pressure (a dense line yields less),
## collecting and setting again (a broken one gives nothing back), a live rabbit walking into one,
## the ranged-weapon rule for the player and villagers, the villagers' lines in the live day and the
## day step (with their snares made from a pole and a rope), a reload mid-catch going on the same,
## and the designer's world (loads, its hunters set lines over a skipped season). tests/test_snare096.py.
##   godot --headless --path game --script res://tools/check_snare096.gd -- [--only a,b] [--playtest <world.json>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")
const AI := preload("res://sim/systems/ai.gd")
const Land := preload("res://sim/systems/land.gd")
const Snares := preload("res://sim/systems/snares.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	out_dir = OS.get_user_data_dir().path_join("check_snare096")
	var failed := 0
	for name in ["the_data", "a_snare_is_set", "collected_and_set_again", "the_catch_over_days", "the_3x3_weighs_its_own_tile_most",
			"a_catch_left_spoils_or_a_fox_has_it", "a_dense_line_yields_less", "a_rabbit_walks_into_one", "the_ranged_weapon_rule",
			"villagers_keep_a_line_live", "villagers_keep_a_line_in_the_day_step", "reloaded_mid_catch_it_goes_on_the_same", "the_designers_world",
			"the_game_is_where_the_rabbit_ground_is", "snare_work_ends_quietly_after_its_round", "a_housemate_sees_to_the_players_sprung_snares"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _strip(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## Woods tiles well away from every place, each with its whole 3x3 woods and nothing on it, `n` of
## them at least `apart` tiles apart (in different squares when `apart` is a square's size).
func _woods(w: World, n: int, apart: int, from := Vector2i(0, 0)) -> Array:
	var out := []
	var step := 3
	for y in range(from.y + 2, w.map.height - 2, step):
		for x in range(from.x + 2, w.map.width - 2, step):
			var p := Vector2i(x, y)
			if Snares.ground(w, p) < 0.999 or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
				continue
			var ok := true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if w.map.terrain_at(p + Vector2i(dx, dy)) != "forest" or w.structure_at(p + Vector2i(dx, dy)) != null:
						ok = false
			if not ok or not _far_from_places(w, p, 30):
				continue
			var near := false
			for q in out:
				if maxi(absi(q.x - p.x), absi(q.y - p.y)) < apart:
					near = true
					break
			if near:
				continue
			out.append(p)
			if out.size() >= n:
				return out
	return out


func _far_from_places(w: World, p: Vector2i, d: int) -> bool:
	for pl in w.map.places:
		if Places.area(w, String(pl.id)).grow(d).has_point(p):
			return false
	return true


func _raise(w: World, p: Vector2i, by := -1, owner := "") -> Dictionary:
	return Snares._raise(w, defs, p, by, owner)


## The day pass alone for `days` days, the clock moved on.
func _days(w: World, days: int) -> void:
	for d in days:
		w.time += Clock.DAY
		Snares.day(w, defs)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "\t", true, true)


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	if r.get("world") == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _problems(w: World) -> String:
	var bad := []
	for b in Invariants.check(w, defs):
		if not String(b).contains("workshop"):
			bad.append(b)
	return "" if bad.is_empty() else "invariants: %s" % str(bad.slice(0, 3))


func _snares_of(w: World, owner: String) -> Array:
	return Snares.all(w).filter(func(s): return String(s.get("owner", "")) == owner)


# --- scenarios ----------------------------------------------------------------------------------

func the_data() -> String:
	var mk: Dictionary = defs.get_def("processes", "make_snare")
	var ins := {}
	for i in mk.inputs:
		ins[String(i.item)] = int(i.qty)
	if ins != {"poles": 1, "rope": 1}:
		return "a snare is made from a pole and a rope: %s" % ins
	if not defs.has("processes", "twist_reed_rope"):
		return "reed rope can be twisted"
	var h: Dictionary = defs.get_def("processes", "hunt_small_game")
	if not Tools.ranged(h) or not Tools.needed(defs, h).is_empty():
		return "hunting small game needs a ranged weapon in hand, not a snare: %s" % h.requires
	for pid in ["set_snare", "collect_snare", "reset_snare"]:
		if not defs.has("processes", pid):
			return "no %s" % pid
	if not defs.has("structures", Snares.TYPE):
		return "no snare structure"
	if absf(Snares.W_CENTRE + 8.0 * Snares.W_ROUND - 1.0) > 1e-6:
		return "the 3x3's weights sum to one"
	return ""


func a_snare_is_set() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot: Vector2i = _woods(w, 1, 1)[0]
	pc.pos = spot
	_strip(w, pc.inventory, "snare")
	var why: String = Work.check(w, defs, pc, "set_snare").why
	if not why.contains("snare"):
		return "with no snare carried it says so: '%s'" % why
	if Work.placed(w, defs, pc, "set_snare"):
		return "Do doesn't offer setting a snare with none carried"
	_give(w, pc.inventory, "snare", 2)
	if not Work.placed(w, defs, pc, "set_snare") or Work.check(w, defs, pc, "set_snare").why != "":
		return "on woods with a snare: offered and allowed (%s)" % Work.check(w, defs, pc, "set_snare").why
	var led := int(w.ledger.get("snare", 0))
	Work._complete(w, defs, pc, "set_snare", null)
	var s = Snares.at(w, spot)
	if s == null or Inventory.count(pc.inventory, "snare") != 1 or int(w.ledger.get("snare", 0)) != led - 1:
		return "set: a structure where they stand, the snare out of the pack and the ledger"
	if int(s.get("by", -1)) != pc.id or String(s.get("owner", "")) != Places.home_id(w, pc):
		return "it is theirs and their household's: %s" % [s]
	if Snares.state(s) != "set" or w.events.filter(func(ev): return ev.kind == "snare_set").is_empty():
		return "set, and said"
	why = Work.check(w, defs, pc, "set_snare").why
	if not why.contains("stands here"):
		return "a second on the same tile is refused: '%s'" % why
	# open grass
	var grass := Vector2i(-1, -1)
	for y in range(spot.y - 40, spot.y + 40):
		for x in range(spot.x - 40, spot.x + 40):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.terrain_at(p) == "grass" and w.structure_at(p) == null and w.map.walkable(p):
				grass = p
				break
		if grass.x >= 0:
			break
	if grass.x >= 0:
		pc.pos = grass
		why = Work.check(w, defs, pc, "set_snare").why
		if not why.contains("woodland or meadow"):
			return "on grass it is refused: '%s'" % why
	# winter
	pc.pos = spot + Vector2i(1, 0)
	var t := w.time
	w.time += 2 * int(defs.config.calendar.season_days) * Clock.DAY
	why = Work.check(w, defs, pc, "set_snare").why
	w.time = t
	if not why.begins_with("Only in"):
		return "not in winter: '%s'" % why
	if not EventText.sentence(w.events.filter(func(ev): return ev.kind == "snare_set")[0], w, defs).contains("set a snare"):
		return "the event's words"
	return _problems(w)


## 1.0.1 (playtest: "Snare set... Stopped: Something stands here already"; "Set it again: 2 raw
## meat... Stopped: No sprung snare of yours beside you"): Do's work repeats, and the round after
## a snare's had nothing to do: setting, collecting, and setting again end with their round,
## with no "stopped".
func snare_work_ends_quietly_after_its_round() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_feed(pc)
	var spot: Vector2i = _woods(w, 1, 1)[0]
	pc.pos = spot
	_strip(w, pc.inventory, "snare")
	_give(w, pc.inventory, "snare", 2)
	var stops := func(): return w.events.filter(func(ev): return ev.kind == "work_stopped").size()
	var err: String = Commands.apply(w, defs, {"type": "work", "process": "set_snare", "repeat": true})
	if err != "":
		return "set: " + err
	for i in 12:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if pc.action == null:
			break
	if pc.action != null or Snares.at(w, spot) == null:
		return "setting ends with the snare set (action %s)" % [pc.action]
	if stops.call() != 0:
		return "setting ended with a 'stopped': %s" % [w.events.filter(func(ev): return ev.kind == "work_stopped").back().data]
	var s = Snares.at(w, spot)
	pc.pos = spot + Vector2i(1, 0)
	s["sprung"] = "rabbit"
	s["snared"] = w.time
	err = Commands.apply(w, defs, {"type": "work", "process": "reset_snare", "repeat": true})
	if err != "":
		return "reset: " + err
	for i in 12:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if pc.action == null:
			break
	if pc.action != null or Snares.state(s) != "set":
		return "setting again ends with it set (action %s)" % [pc.action]
	if stops.call() != 0:
		return "setting again ended with a 'stopped'"
	err = Commands.apply(w, defs, {"type": "work", "process": "collect_snare", "repeat": true})
	if err != "":
		return "collect: " + err
	for i in 12:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if pc.action == null:
			break
	if pc.action != null or Snares.at(w, spot) != null:
		return "collecting ends with it in the pack"
	return "" if stops.call() == 0 else "collecting ended with a 'stopped'"


## 1.0.1 (playtest: "do villagers clear my snares as chores? it would be nice if they did"): the
## household's hunter, on the morning round, empties the player's sprung snares near home into the
## stores and sets them again; a set one, or one far off, is left alone.
func a_housemate_sees_to_the_players_sprung_snares() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hid := Places.home_id(w, pc)
	var mates: Array = Places.members(w, hid).filter(func(o): return o.id != pc.id)
	if mates.is_empty():
		return "the player should have a housemate"
	for o in mates:
		o.skills["hunting"] = 0.0
	mates[0].skills["hunting"] = 3.0
	var area := Places.area(w, hid)
	var near_spots: Array = []
	var reach := area.grow(Snares.PLAYERS_REACH - 2)
	for y in range(reach.position.y, reach.end.y):
		for x in range(reach.position.x, reach.end.x):
			var p := Vector2i(x, y)
			if area.has_point(p) or not Snares.ground_ok(w, p) or w.structure_at(p) != null:
				continue
			if near_spots.is_empty() or maxi(absi(near_spots[0].x - p.x), absi(near_spots[0].y - p.y)) >= 3:
				near_spots.append(p)
			if near_spots.size() >= 2:
				break
		if near_spots.size() >= 2:
			break
	if near_spots.size() < 2:
		return "no woods or meadow near home to test on"
	var sprung := _raise(w, near_spots[0], pc.id, hid)
	var left_set := _raise(w, near_spots[1], pc.id, hid)
	if not area.grow(Snares.PLAYERS_REACH).has_point(near_spots[0]) or not area.grow(Snares.PLAYERS_REACH).has_point(near_spots[1]):
		return "test spots should lie near home: %s %s (home %s)" % [near_spots[0], near_spots[1], area]
	sprung["sprung"] = "rabbit"
	sprung["snared"] = w.time
	var meat0 := Inventory.count(Places.stock(w, defs, area), "raw_meat")
	Snares._lines(w, defs)
	if Snares.state(sprung) != "set":
		return "the sprung one is set again (%s)" % Snares.state(sprung)
	if Inventory.count(Places.stock(w, defs, area), "raw_meat") < meat0 + 1:
		return "its catch went into the stores at home"
	if Snares.state(left_set) != "set" or Snares.at(w, near_spots[1]) == null:
		return "a set one is left where it stands"
	var seen := w.events.filter(func(ev): return ev.kind == "snare_seen_to")
	if seen.size() != 1 or int(seen[0].who[1]) != pc.id or int(seen[0].who[0]) != mates[0].id:
		return "one snare_seen_to, by the hunter, for the player: %d" % seen.size()
	# far from home: left for the player
	var far: Vector2i = Vector2i(-1, -1)
	for p in _woods(w, 40, 3):
		if not area.grow(Snares.PLAYERS_REACH + 4).has_point(p):
			far = p
			break
	if far.x < 0:
		return ""
	var fs := _raise(w, far, pc.id, hid)
	fs["sprung"] = "rabbit"
	Snares._lines(w, defs)
	return "" if Snares.state(fs) == "rabbit" else "one far from home is the player's to see to"


func collected_and_set_again() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot: Vector2i = _woods(w, 1, 1)[0]
	var s := _raise(w, spot, pc.id, Places.home_id(w, pc))
	pc.pos = spot + Vector2i(1, 0)
	if Work.placed(w, defs, pc, "reset_snare"):
		return "a set snare isn't offered for setting again"
	if not Work.placed(w, defs, pc, "collect_snare"):
		return "a set snare of yours beside you can be collected"
	s["sprung"] = "rabbit"
	s["snared"] = w.time
	if not Work.placed(w, defs, pc, "reset_snare") or Work.check(w, defs, pc, "reset_snare").why != "":
		return "a sprung one can be set again"
	var meat0 := Inventory.count(pc.inventory, "raw_meat")
	var led := int(w.ledger.get("raw_meat", 0))
	Work._complete(w, defs, pc, "reset_snare", null)
	var got := Inventory.count(pc.inventory, "raw_meat") - meat0
	if got < Snares.MEAT or int(w.ledger.get("raw_meat", 0)) != led + got:
		return "the catch into the pack through the ledger (%d)" % got
	if Snares.state(s) != "set" or Snares.at(w, spot) == null:
		return "set again where it stands"
	# someone else's: not offered
	var other := _raise(w, spot + Vector2i(0, 1), 99999, "brackenford")
	other["sprung"] = "rabbit"
	var mine_seen = Snares.beside(w, pc, "reset")
	if mine_seen != null:
		return "another household's snare isn't yours to empty"
	# collect: catch and snare
	s["sprung"] = "rabbit"
	s["snared"] = w.time
	var sn0 := Inventory.count(pc.inventory, "snare")
	Work._complete(w, defs, pc, "collect_snare", null)
	if Snares.at(w, spot) != null or Inventory.count(pc.inventory, "snare") != sn0 + 1:
		return "collected: the snare into the pack, gone from the map"
	var ev: Array = w.events.filter(func(e): return e.kind == "snare_collected")
	if ev.is_empty() or not EventText.sentence(ev[-1], w, defs).contains("raw meat"):
		return "said with what it held"
	# a broken one gives nothing back
	var b := _raise(w, spot, pc.id, Places.home_id(w, pc))
	b["sprung"] = "broke"
	if Work.placed(w, defs, pc, "reset_snare") and Snares.beside(w, pc, "reset") == b:
		return "a broken snare can't be set again"
	sn0 = Inventory.count(pc.inventory, "snare")
	Work._complete(w, defs, pc, "collect_snare", null)
	if Snares.at(w, spot) != null or Inventory.count(pc.inventory, "snare") != sn0:
		return "a broken one is cleared, nothing back"
	w.structures.erase(other)
	w.index_structures(defs)
	return _problems(w)


func the_catch_over_days() -> String:
	var w := _world()
	w.time = Clock.DAY + 9 * Clock.HOUR   # spring's second day: 28 days of spring and summer ahead
	var spots: Array = _woods(w, 24, Land.cell_size(defs) + 1)
	if spots.size() < 12:
		return "(only %d woods spots apart)" % spots.size()
	var list := []
	for p in spots:
		list.append(_raise(w, p))
	var caught := 0
	var days := 28
	var junk := []
	for d in days:
		w.time += Clock.DAY
		Snares.day(w, defs)
		for s in list:
			if Snares.state(s) != "set":
				if Snares.holds(s):
					caught += 1
				elif Snares.state(s) == "broke":
					caught += 1
				Snares.take_catch(w, defs, null, s, junk)
				s.erase("sprung")
				s.erase("snared")
		if Clock.season(w.time, defs.config.calendar) == "winter":
			return "(ran into winter)"
	var rate := float(caught) / float(days * list.size())
	print("  (%d snares, %d days: %.2f a snare a day, a catch every %.1f days)" % [list.size(), days, rate, 1.0 / maxf(rate, 0.001)])
	if rate < 0.25 or rate > 0.5:
		return "about a rabbit a snare every 2-3 days on good ground: %.2f a day" % rate
	# out of season: nothing
	w.time += 2 * int(defs.config.calendar.season_days) * Clock.DAY
	w.time -= w.time % (int(defs.config.calendar.season_days) * Clock.DAY)
	while Clock.season(w.time, defs.config.calendar) != "winter":
		w.time += Clock.DAY
	for d in 10:
		w.time += Clock.DAY
		Snares.day(w, defs)
	for s in list:
		if Snares.state(s) != "set":
			return "nothing caught in winter"
	return ""   # (the catches went into a list outside the world: no invariants here)


func the_3x3_weighs_its_own_tile_most() -> String:
	var w := _world()
	var p: Vector2i = _woods(w, 1, 1)[0]
	if absf(Snares.ground(w, p) - 1.0) > 1e-6:
		return "whole woods about it: ground 1 (%.3f)" % Snares.ground(w, p)
	# its own tile only: the centre's share; one round it only: the round's
	var own := 0.0
	var one := 0.0
	var saved := {}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			saved[q] = w.map.terrain_at(q)
	for q in saved:
		if q != p:
			w.map.set_terrain(q, "stream")
	own = Snares.ground(w, p)
	w.map.set_terrain(p, "stream")
	w.map.set_terrain(p + Vector2i(1, 0), "forest")
	one = Snares.ground(w, p)
	for q in saved:
		w.map.set_terrain(q, String(saved[q]))
	if absf(own - Snares.W_CENTRE) > 1e-6 or absf(one - Snares.W_ROUND) > 1e-6 or own <= one:
		return "its own tile %.3f, one beside it %.3f: the tile likeliest" % [own, one]
	# a live rabbit: on the tile more often than beside it
	var hits_c := 0
	var hits_r := 0
	var s := _raise(w, p)
	for i in 400:
		var a = Animals.spawn_at(w, defs, "rabbit", p)
		w.time += 60
		var before := Snares.state(s)
		Snares.stepped(w, defs, a)
		if Snares.state(s) != before:
			hits_c += 1
			s.erase("sprung")
			s.erase("snared")
		Animals.remove(w, a)
		var b = Animals.spawn_at(w, defs, "rabbit", p + Vector2i(1, 1))
		w.time += 60
		before = Snares.state(s)
		Snares.stepped(w, defs, b)
		if Snares.state(s) != before:
			hits_r += 1
			s.erase("sprung")
			s.erase("snared")
		Animals.remove(w, b)
	print("  (own tile %.2f, beside %.3f; a live rabbit stepping on it caught %d in 400, beside it %d)" % [own, one, hits_c, hits_r])
	if hits_c <= hits_r * 2 or hits_c < 80 or hits_r < 10:
		return "a rabbit on its tile is caught far more often than one beside it: %d vs %d" % [hits_c, hits_r]
	return ""


func a_catch_left_spoils_or_a_fox_has_it() -> String:
	var w := _world()
	var spots: Array = _woods(w, 60, 3)
	var list := []
	for p in spots:
		var s := _raise(w, p)
		s["sprung"] = "rabbit"
		s["snared"] = w.time
		list.append(s)
	_days(w, 1)
	var fox1 := list.filter(func(s): return Snares.state(s) == "fox").size()
	_days(w, 1)
	var fox2 := list.filter(func(s): return Snares.state(s) == "fox").size()
	var held2 := list.filter(func(s): return Snares.holds(s)).size()
	_days(w, 1)
	var held3 := list.filter(func(s): return Snares.holds(s)).size()
	var spoiled := list.filter(func(s): return Snares.state(s) == "spoiled").size()
	print("  (%d catches left: a fox had %d the first day, %d by the second; %d still held at two days, %d at three; %d spoiled)" % [list.size(), fox1, fox2, held2, held3, spoiled])
	if fox1 < list.size() * 0.1 or fox1 > list.size() * 0.45:
		return "about a quarter to a fox the first day: %d of %d" % [fox1, list.size()]
	if held3 != 0 or spoiled == 0:
		return "spoiled by %d days" % Snares.SPOIL_DAYS
	# what it says
	var junk := []
	if not Snares.take_catch(w, defs, null, list[0], junk).is_empty():
		return "nothing comes of a lost catch"
	if not Snares.words(w, defs, list.filter(func(s): return Snares.state(s) == "spoiled")[0]).contains("spoiled"):
		return "the inspector says it spoiled"
	return ""


func a_dense_line_yields_less() -> String:
	var w := _world()
	var cs: int = Land.cell_size(defs)
	# a square of nearly all woods, far from home: a dense line of snares in it, and a lone snare in another
	var dense := []
	var lone := []
	var best_cell := -1
	for p in _woods(w, 40, cs + 1):
		var cell: int = Land.cell_of(w, defs, p)
		var c: Vector2i = Land.cell_centre(w, defs, cell)
		var r := Rect2i(c - Vector2i(cs / 2, cs / 2), Vector2i(cs, cs))
		var spots := []
		for y in range(r.position.y + 1, r.end.y - 1, 2):
			for x in range(r.position.x + 1, r.end.x - 1, 2):
				var q := Vector2i(x, y)
				if Snares.ground(w, q) >= 0.999 and w.structure_at(q) == null and Land.cell_of(w, defs, q) == cell:
					spots.append(q)
		if spots.size() >= 20 and best_cell < 0:
			best_cell = cell
			for q in spots.slice(0, 20):
				dense.append(_raise(w, q))
		elif lone.size() < 8 and Land.cell_of(w, defs, p) != best_cell:
			lone.append(_raise(w, p))
	if dense.is_empty() or lone.size() < 4:
		return "(no square of woods for a dense line: %d, %d lone)" % [dense.size(), lone.size()]
	var junk := []
	var n_dense := 0
	var n_lone := 0
	var days := 30
	for d in days:
		w.time += Clock.DAY
		Snares.day(w, defs)
		for s in dense + lone:
			if Snares.state(s) != "set":
				if s in dense:
					n_dense += 1
				else:
					n_lone += 1
				Snares.take_catch(w, defs, null, s, junk)
				s.erase("sprung")
				s.erase("snared")
	var rd := float(n_dense) / float(days * dense.size())
	var rl := float(n_lone) / float(days * lone.size())
	print("  (30 days: %d snares in one square %.2f a snare a day (the square's game now %.2f), %d alone %.2f)" % [dense.size(), rd, Land.mult_cell(w, defs, "hunt_small_game", best_cell), lone.size(), rl])
	if rd >= rl * 0.75:
		return "a dense line catches less a snare than lone ones: %.2f vs %.2f" % [rd, rl]
	return ""


func a_rabbit_walks_into_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var p: Vector2i = _woods(w, 1, 1)[0]
	pc.pos = p + Vector2i(3, 0)
	Tiers.update(w, defs)
	var s := _raise(w, p, pc.id, Places.home_id(w, pc))
	var a = null
	for i in 60:
		a = Animals.spawn_at(w, defs, "rabbit", p + Vector2i(0, 1))
		a.ai["trail"] = [[p.x, p.y]]
		Animals._take_step(w, a, a.ai.trail)
		if Snares.state(s) != "set":
			break
		Animals.remove(w, a)
		a = null
		w.time += 60
	if a == null:
		return "a rabbit stepping onto a set snare is caught now and then (60 tries)"
	if a.alive or int(a.ai.get(Snares.SNARED, -1)) != int(s.id) or a.pos != p:
		return "the rabbit lies in the snare until the hour's purge"
	var ev: Array = w.events.filter(func(e): return e.kind == "snare_caught")
	if ev.is_empty() or int(ev[-1].data.get("by", -1)) != pc.id:
		return "said, with whose snare it was"
	var aid: int = a.id
	Animals.purge(w, defs)
	if w.entities.has(aid):
		return "the snared rabbit goes at the purge"
	if Snares.state(s) == "rabbit":
		# collected, it is meat like any catch
		pc.pos = p + Vector2i(1, 0)
		var m0 := Inventory.count(pc.inventory, "raw_meat")
		Work._complete(w, defs, pc, "reset_snare", null)
		if Inventory.count(pc.inventory, "raw_meat") <= m0:
			return "the walked-in rabbit is meat when collected"
	return _problems(w)


func the_ranged_weapon_rule() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot: Vector2i = AI._nearest_tag_spot(w, defs, pc.pos, "forest", "hunt_small_game")
	pc.pos = spot
	for it in ["sling", "bow", "longbow", "oaksung_longbow"]:
		_strip(w, pc.inventory, it)
	var why: String = Work.check(w, defs, pc, "hunt_small_game").why
	if why != Tools.RANGED_WHY:
		return "with nothing to shoot with, hunting small game is refused for it: '%s'" % why
	_give(w, pc.inventory, "sling", 1)
	why = Work.check(w, defs, pc, "hunt_small_game").why
	if why != "":
		return "with a sling in hand it can be done: '%s'" % why
	pc.ai["hand"] = {"ranged": ["", 0]}   # put away by choice: not in hand
	if Work.check(w, defs, pc, "hunt_small_game").why != Tools.RANGED_WHY:
		return "a sling put away isn't in hand"
	pc.ai.erase("hand")
	_strip(w, pc.inventory, "sling")
	_give(w, pc.inventory, "bow", 1)
	var arrows := Inventory.count(pc.inventory, "arrows")
	if Work.check(w, defs, pc, "hunt_small_game").why != "":
		return "a bow does as well (no arrows needed)"
	Work._complete(w, defs, pc, "hunt_small_game", spot)
	if Inventory.count(pc.inventory, "arrows") != arrows or Inventory.count(pc.inventory, "bow") != 1:
		return "nothing is used up"
	# a villager: the same rule in what they'd gather
	var e = null
	for o in Places.members(w, "brackenford"):
		if o.id != w.pc:
			e = o
			break
	if e == null:
		return "(nobody at Brackenford)"
	e.skills["hunting"] = 10.0
	for it in ["sling", "bow", "longbow", "oaksung_longbow", "snare"]:
		_strip(w, e.inventory, it)
	if "hunt_small_game" in AI.household_foods(w, defs, e):
		return "a villager with nothing to shoot with doesn't hunt small game"
	if Tools.available(w, defs, e, defs.get_def("processes", "hunt_small_game")):
		return "Tools.available says no without one"
	_give(w, e.inventory, "sling", 1)
	if not Tools.available(w, defs, e, defs.get_def("processes", "hunt_small_game")):
		return "with a sling, they may"
	return _problems(w)


## A household's line set up, seen to and taken up for the winter, through `step` (the day pass of
## one tier). `making`: also that the snares are made from a pole and a rope or three reeds from the
## stores (the day step, whose pass runs before the members' day can use the materials up; live, the
## members may use them first, so the line is given snares instead).
func _line_check(w: World, step: Callable, making: bool) -> String:
	var hid := "brackenford"
	var people: Array = Places.members(w, hid).filter(func(o): return o.id != w.pc)
	if people.is_empty():
		return "(no Brackenford folk)"
	var area := Places.area(w, hid)
	for o in people:
		o.skills["hunting"] = 0.0
		_strip(w, o.inventory, "snare")
	for o in w.living_people():   # (1.1: the other villages keep no line here, so the tally is Brackenford's: a fishing village cuts reeds for its nets now, and may make a snare of them)
		if Places.home_id(w, o) != hid:
			o.skills["hunting"] = 0.0
	for st in Places.stores(w, defs, area):
		_strip(w, st.storage, "snare")
		_strip(w, st.storage, "rope")
		_strip(w, st.storage, "thatch")
	Snares.tally.clear()
	var store = Places.stores(w, defs, area)[0]
	if making:   # (live, a villager may learn to hunt in the day itself: the day step holds this)
		_give(w, store.storage, "snare", 4)
		step.call()
		if not _snares_of(w, hid).is_empty():
			return "a household with no hunter sets no line"
	_strip(w, store.storage, "snare")
	people[0].skills["hunting"] = 5.0
	if making:
		_give(w, store.storage, "hide", 40)   # (1.6, hides_about: short of hides, a hunter cuts the pole and the reeds on the round: check_herds160)
		_give(w, store.storage, "poles", 1)
		for st in Places.stores(w, defs, area):
			_strip(w, st.storage, "rope")
			_strip(w, st.storage, "thatch")
		step.call()
		if not _snares_of(w, hid).is_empty():
			return "no rope and no reeds: no snare made"
		_give(w, store.storage, "poles", 1)
		_give(w, store.storage, "rope", 1)
		step.call()
		if _snares_of(w, hid).size() != 1 or int(Snares.tally.get("made", 0)) != 1:
			return "a snare made from a pole and the rope in the stores, and set (%d set, tally %s)" % [_snares_of(w, hid).size(), Snares.tally]
		_give(w, store.storage, "poles", 1)
		for st in Places.stores(w, defs, area):
			_strip(w, st.storage, "rope")
			_strip(w, st.storage, "thatch")
		_give(w, store.storage, "thatch", 3)
		step.call()
		if _snares_of(w, hid).size() != 2 or int(Snares.tally.get("made", 0)) != 2:
			return "the next from three bundles of reeds twisted into a rope (%d set, tally %s)" % [_snares_of(w, hid).size(), Snares.tally]
	else:
		for st in Places.stores(w, defs, area):   # (1.6: with little put by, as the better fed a village is the more a place must catch to be worth its checking)
			for sk in st.storage.duplicate():
				if float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					_strip(w, st.storage, String(sk.item))
		_give(w, store.storage, "snare", 4)
		step.call()
		step.call()
		_strip(w, store.storage, "snare")
	var line := _snares_of(w, hid)
	var now := Places.area(w, hid)   # (0.99: a village that grows over the days reaches further, and may grow over a snare set outside it)
	for s in line:
		var q := Snares.pos_of(s)
		if area.has_point(q) or not now.grow(Snares.LINE_REACH).has_point(q):
			return "set about home, outside the village: %s" % q
	if line.size() != Snares.LINE_EACH:
		return "the line is %d for one hunter: %d" % [Snares.LINE_EACH, line.size()]
	var broke0 := int(Snares.tally.get("broke", 0)) - line.filter(func(x): return Snares.state(x) == "broke").size()
	step.call()
	var torn := int(Snares.tally.get("broke", 0)) - broke0   # (0.99: a catch may tear one, one in ten, by the snare's id and the day: gone when seen to, and none to set again)
	if _snares_of(w, hid).size() + torn != Snares.LINE_EACH:
		return "no more without snares to set: %d (%d torn)" % [_snares_of(w, hid).size(), torn]
	if torn > 0:   # one torn: a snare in the stores makes the line up again
		_give(w, store.storage, "snare", torn)
		step.call()
		if _snares_of(w, hid).size() != Snares.LINE_EACH:
			return "a torn snare's place taken by one from the stores: %d" % _snares_of(w, hid).size()
	# a catch is taken into the stores, the snare set again
	var s0: Dictionary = _snares_of(w, hid)[0]
	s0["sprung"] = "rabbit"
	s0["snared"] = w.time
	var sprung_at: int = w.time
	var col0 := int(Snares.tally.get("collected", 0))
	step.call()
	# (1.3: set again, it may catch another the same night: only the old catch still in it is a fault)
	if (Snares.state(s0) == "rabbit" and int(s0.get("snared", 0)) <= sprung_at) or int(Snares.tally.get("collected", 0)) <= col0 or int(Snares.tally.get("meat", 0)) < Snares.MEAT:
		return "the morning's check takes the catch home and sets it again (tally %s)" % Snares.tally
	# a broken one is gone, and another set from the stores
	var s1: Dictionary = _snares_of(w, hid)[1]
	s1["sprung"] = "broke"
	_give(w, store.storage, "snare", 1)
	step.call()
	if s1 in w.structures or _snares_of(w, hid).size() != Snares.LINE_EACH:
		return "a broken snare is cleared and another set (%d)" % _snares_of(w, hid).size()
	# winter: taken up into the store
	while Clock.season(w.time + Clock.DAY, defs.config.calendar) != "winter":
		w.time += Clock.DAY
	var sn0 := Places.count_at(w, defs, area, "snare")
	step.call()
	if not _snares_of(w, hid).is_empty() or Places.count_at(w, defs, area, "snare") < sn0 + Snares.LINE_EACH - 1:
		return "the line taken up for the winter, into the stores (%d left, %d stored)" % [_snares_of(w, hid).size(), Places.count_at(w, defs, area, "snare") - sn0]
	return _problems(w)


func villagers_keep_a_line_live() -> String:
	var w := _world()
	var hid := "brackenford"
	for o in Places.members(w, hid):
		_feed(o)
	# the live day's turn: Night's day jobs run the pass once a game day, the same as the tools' _day_turn
	return _line_check(w, func():
		Sim.run(w, defs, Clock.DAY)
		for o in Places.members(w, hid):
			_feed(o), false)


func villagers_keep_a_line_in_the_day_step() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Skip.begin(w, defs)
	var r := _line_check(w, func():
		Chronicle.day(w, defs)
		for o in w.living_people():
			if Places.home_id(w, o) != "brackenford":
				o.skills["hunting"] = 0.0   # (1.1: Eastmere's fishers learn to hunt over the days, and cut reeds for their nets: no line of theirs in Brackenford's tally)
		for o in Places.members(w, "brackenford"):
			_feed(o), true)
	Skip.finish(w, defs, 1)
	return r


func reloaded_mid_catch_it_goes_on_the_same() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spots: Array = _woods(w, 16, 4)
	for i in spots.size():
		var s := _raise(w, spots[i], pc.id if i % 2 == 0 else -1, Places.home_id(w, pc) if i % 2 == 0 else "")
		if i % 3 == 0:
			s["sprung"] = "rabbit"
			s["snared"] = w.time - Clock.DAY
	_days(w, 2)
	var w2 := _reload(w)
	if w2 == null:
		return "didn't load"
	if _form(w) != _form(w2):
		return "the reloaded form differs"
	var sprung := Snares.all(w2).filter(func(s): return s.has("sprung")).size()
	_days(w, 12)
	_days(w2, 12)
	if _form(w) != _form(w2):
		return "the snares went on differently after a reload"
	print("  (%d snares, %d sprung at the reload; the same twelve days on after it)" % [spots.size(), sprung])
	return ""


func the_designers_world() -> String:
	if playtest == "":
		print("  (no world given)")
		return ""
	var src := playtest.get_base_dir()
	var dir := out_dir.path_join("playtest")
	DirAccess.make_dir_recursive_absolute(dir.path_join("maps"))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.copy_absolute(playtest, dir.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), dir.path_join("atlas.json"))
	if DirAccess.dir_exists_absolute(src.path_join("maps")):
		for f in DirAccess.get_files_at(src.path_join("maps")):
			DirAccess.copy_absolute(src.path_join("maps").path_join(f), dir.path_join("maps").path_join(f))
	var r := Store.new(dir).load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	var pc := w.pc_entity()
	if pc == null or not pc.alive:
		return "the player isn't alive on load"
	var carried := 0
	for id in w.entity_ids():
		carried += Inventory.count(w.entities[id].inventory, "snare")
	var season := Clock.season(w.time, defs.config.calendar)
	var t0 := Time.get_ticks_msec()
	var days := 30
	Skip.begin(w, defs)
	Skip.run(w, defs, days)
	Skip.finish(w, defs, 1)
	var set := Snares.all(w)
	var homes := {}
	for s in set:
		homes[String(s.get("owner", ""))] = true
	print("  (%s on load, %d snares carried; %d days skipped in %.0f s: %d snares standing for %d households; the day passes: %s; the player can hunt small game: %s)" % [season, carried, days, (Time.get_ticks_msec() - t0) / 1000.0, set.size(), homes.size(), str(Snares.tally), Tools.armed(defs, pc)])
	if not pc.alive:   # (1.7.1: a month with nobody at the helm, and a band killed them: the rest is asked of the world as it was)
		print("  (the player died in the skip; loaded again)")
		w = Store.new(dir).load_world(defs).world
		pc = w.pc_entity()
	# a snare of the player's set and seen to on the real world
	var spot := Vector2i(-1, -1)
	for rr in range(1, 30):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var q: Vector2i = pc.pos + Vector2i(dx, dy)
				if spot.x < 0 and Snares.ground_ok(w, q) and w.structure_at(q) == null:
					spot = q
		if spot.x >= 0:
			break
	if spot.x >= 0:
		pc.pos = spot
		_give(w, pc.inventory, "snare", 1)
		var why: String = Work.check(w, defs, pc, "set_snare").why
		if why == "":
			Work._complete(w, defs, pc, "set_snare", null)
			if Snares.at(w, spot) == null:
				return "the player's snare wasn't set on their world"
		elif not why.begins_with("Only in"):
			return "setting a snare on the designer's world: %s" % why
	# (the world's own floats may land a last digit apart on the first trip through the codec, as
	# before snares: so the snares are compared, then a second trip must be exact)
	var w2 := _reload(w)
	if w2 == null:
		return "the designer's world with snares doesn't reload"
	if JSON.stringify(Snares.all(w), "", true, true) != JSON.stringify(Snares.all(w2), "", true, true):
		return "its snares don't reload the same"
	var w3 := _reload(w2)
	if w3 == null or _form(w2) != _form(w3):
		return "reloaded again, it isn't the same"
	_days(w2, 5)
	_days(w3, 5)
	if JSON.stringify(Snares.all(w2), "", true, true) != JSON.stringify(Snares.all(w3), "", true, true):
		return "the snares go on differently after a reload"
	var bad := _problems(w)
	if bad != "":
		print("  (%s)" % bad)
	return ""


## 0.99 (snare_where_game; the designer: "make sure villagers aren't setting snares in the middle of
## nowhere and are putting them where small game actually are"): a square's game counts how much of it
## is rabbit ground, so a tile of meadow in a square of open grass draws less than one in a whole wood
## or meadow at the same numbers, for the siting and the catch alike.
func the_game_is_where_the_rabbit_ground_is() -> String:
	var w := _world()
	var rich := Vector2i(-1, -1)
	var poor := Vector2i(-1, -1)
	var poor_h := 1.0
	for y in range(8, w.map.height - 8, 5):
		for x in range(8, w.map.width - 8, 5):
			var p := Vector2i(x, y)
			if not Snares.ground_ok(w, p):
				continue
			var h := Snares.habitat(w, defs, Land.cell_of(w, defs, p))
			if h >= 0.95 and rich.x < 0:
				rich = p
			elif h > 0.05 and h < 0.45 and h < poor_h:
				poor = p
				poor_h = h
	if rich.x < 0 or poor.x < 0:
		return "no whole square and no patchy one on the map: %s %s" % [rich, poor]
	var gr := Snares.game_at(w, defs, rich)
	var gp := Snares.game_at(w, defs, poor)
	print("  (whole square %s game %.2f; patchy %s, %.0f%% rabbit ground, game %.2f)" % [rich, gr, poor, poor_h * 100.0, gp])
	if gp >= gr * 0.6:
		return "a patch of rabbit ground in open grass should draw well under a whole square: %.2f against %.2f" % [gp, gr]
	return ""
