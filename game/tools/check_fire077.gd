extends SceneTree
## 0.77 Viking: walls, lanterns, burning and razing (sim/systems/burning.gd, salt.gd; cover.gd's
## climb; data structures/defence.json, homes.json, items salt). The palisade a short climb and
## the stone wall a long one, a climber who can't fight and is easy to hit; the standing lantern
## on charcoal; the glow-lantern charged by a cast (its price, the land's strain); a building set
## alight with a torch, catching, beaten out in time; rain slows it, stone resists; neighbours
## drop their work to fight it; burned down it is a ruin, its stores lost through the ledger, and
## it can be raised again; the border shrinks; razed, struck off, salted (nothing grows, nobody
## settles), word of it, dread; a save mid-fire. tests/test_fire077.py runs it. Prints PASS/FAIL
## per scenario, then "ALL PASS" or "FAILED n"; `-- --only <name>`.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Cover := preload("res://sim/systems/cover.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Salt := preload("res://sim/systems/salt.gd")
const Wear := preload("res://sim/systems/wear.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Social := preload("res://sim/systems/social.gd")
const AI := preload("res://sim/systems/ai.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["walls_in_the_data", "a_wall_is_climbed_or_gone_round", "a_climber_cannot_fight",
			"the_lantern_burns_charcoal", "lanterns_go_out_by_day", "the_glow_lantern_takes_a_cast",
			"set_alight_needs_a_torch", "it_catches_then_burns_down", "beaten_out_in_time", "rain_slows_it", "stone_resists",
			"neighbours_drop_work_to_fight_it", "burned_down_is_a_ruin_and_stores_are_lost", "a_burned_building_is_raised_again",
			"the_border_shrinks", "a_crime_when_seen", "razed_and_struck_off", "salted_ground_grows_nothing_and_nobody_settles",
			"word_of_it_and_dread", "a_save_mid_fire", "nothing_burning_costs_nothing", "help_says_so", "on_the_playtest_world"]
	playtest = String(Args.parse().get("playtest", ""))
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	Priorities._cache.clear()
	_season(w, 1, 2, 11)   # a summer's day, late morning
	return w


func _season(w: World, index: int, day_in := 0, hour := 12) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


## Runs the world a minute at a time (the player kept fed), the weather held as set.
func _run(w: World, seconds: int) -> void:
	var sky := String(w.weather.get("sky", "fair"))
	var pc := w.pc_entity()
	var end := w.time + seconds
	while w.time < end:
		Sim.run(w, defs, mini(60, end - w.time))
		_feed(pc)
		pc.health = 100.0
		w.weather["sky"] = sky


## Open ground for `type` near `near` (a tile clear around it, walkable round it), or (-1, -1).
func _site(w: World, type: String, near: Vector2i, within := 14) -> Vector2i:
	var fp: Array = defs.get_def("structures", type).footprint
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(near.y - within, near.y + within):
		for x in range(near.x - within, near.x + within):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-2, int(fp[1]) + 2):
				for dx in range(-2, int(fp[0]) + 2):
					var p := at + Vector2i(dx, dy)
					if w.structure_at(p) != null or not w.map.walkable(p):
						clear = false
			var d: int = (at - near).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _put(w: World, type: String, near: Vector2i) -> Dictionary:
	var at := _site(w, type, near)
	if at.x < 0:
		return {}
	return w.add_structure(defs, type, at, 0.0)


## The player stood beside `s` (on a free walkable tile).
func _beside(w: World, s: Dictionary) -> void:
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, s, Vector2i(int(s.pos[0]), int(s.pos[1])) + Vector2i(-2, 0))
	pc.action = null


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


func _of_place(w: World, place: String, type: String) -> Variant:
	for s in w.structures:
		if String(s.type) == type and Wear.place_of(w, s) == place:
			return s
	return null


# --- walls -------------------------------------------------------------------------------------

func walls_in_the_data() -> String:
	for pair in [["palisade", "stone_wall"], ["palisade_ns", "stone_wall_ns"]]:
		var d: Dictionary = defs.get_def("structures", pair[0])
		if String(d.get("upgrades_to", "")) != pair[1]:
			return "%s is raised to %s" % pair
		var sw: Dictionary = defs.get_def("structures", pair[1])
		if int(d.get("climb_rounds", 0)) <= 0 or int(sw.get("climb_rounds", 0)) <= int(d.climb_rounds) * 3:
			return "a palisade a short climb, a stone wall a long one: %d, %d" % [int(d.get("climb_rounds", 0)), int(sw.get("climb_rounds", 0))]
		if float(sw.get("cover", 0.0)) < float(d.get("cover", 0.0)):
			return "a stone wall covers at least as well"
	if not Burning.burnable(defs, "palisade") or Burning.burnable(defs, "stone_wall") or Burning.burnable(defs, "well"):
		return "a palisade burns; a stone wall and a well don't"
	return ""


## A stretch of `type` across open ground near the homestead, its inner side east (+1).
func _wall(w: World, type: String) -> Dictionary:
	var s := _put(w, type, Vector2i(60, 150))
	if s.is_empty():
		return s
	s["inner"] = 1
	w.index_structures(defs)
	return s


func a_wall_is_climbed_or_gone_round() -> String:
	for kind in ["palisade_ns", "stone_wall_ns"]:
		var w := _world(7, false)
		var s := _wall(w, kind)
		if s.is_empty():
			return "no ground for a %s" % kind
		var mid := Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)
		var pc := w.pc_entity()
		pc.pos = mid + Vector2i(-1, 0)   # outside, facing the middle of it
		var goal := mid + Vector2i(1, 0)
		var closed: Array = Cover.closed_to(w, defs, pc.pos)
		if closed.is_empty():
			return "%s: its tiles are shut to someone outside in a fight" % kind
		var rounds := Cover.climb_rounds(w, defs, mid)
		if rounds != int(defs.get_def("structures", kind).climb_rounds):
			return "%s: climbed in %d rounds" % [kind, rounds]
		var round_path: Array = Pathing().find_avoiding(w.map, pc.pos, goal, closed)
		var over: Array = Combat._over_wall(w, defs, pc, goal, round_path, closed, Combat._charge(defs, pc, w))   # at a charge, as in a fight
		if kind == "palisade_ns" and (over.is_empty() or not closed.has(over[0])):
			return "a palisade, the way round longer than its short climb: over it (%d steps round)" % round_path.size()
		if kind == "stone_wall_ns" and not over.is_empty():
			return "a stone wall, the way round a few steps: round by the end, not over (%d steps round)" % round_path.size()
	return ""


func Pathing():
	return load("res://sim/systems/pathing.gd")


func a_climber_cannot_fight() -> String:
	var w := _world(7, true)
	var s := _wall(w, "palisade_ns")
	if s.is_empty():
		return "no ground"
	var tile := Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)
	var pc := w.pc_entity()
	pc.pos = tile + Vector2i(1, 0)
	var raider = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc:
			raider = o
			break
	raider.pos = tile + Vector2i(-1, 0)
	raider.tier = 1
	raider.hostile = true
	var calm: float = Combat.evasion(w, defs, pc, raider)
	raider.combat = {"target": w.pc, "next": 0, "climb": {"left": 2, "tile": [tile.x, tile.y]}}
	if Combat.evasion(w, defs, pc, raider) >= calm:
		return "halfway up, easier to hit: %.2f against %.2f" % [Combat.evasion(w, defs, pc, raider), calm]
	var hp := int(pc.hp)
	Combat.tick(w, defs, raider)
	if raider.pos != tile + Vector2i(-1, 0) or int(pc.hp) != hp:
		return "a round of climbing: still outside, nothing struck"
	w.time += int(defs.config.combat.round_seconds)
	Combat.tick(w, defs, raider)
	if raider.pos != tile:
		return "the climb done, they stand on the wall: %s" % [raider.pos]
	if Combat.climbing(raider):
		return "no longer climbing"
	return ""


# --- lanterns ----------------------------------------------------------------------------------

func the_lantern_burns_charcoal() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var s := _put(w, "standing_lantern", pc.pos)
	if s.is_empty():
		return "no ground"
	_beside(w, s)
	_give(w, pc, "firewood", 3)
	var why := Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(s.id)})
	if why == "" or Fire.lit(s):
		return "firewood won't do for a lantern"
	if Fire.next_fuel(defs, pc, s) != "":
		return "the screen offers nothing to feed it"
	_give(w, pc, "charcoal", 2)
	if Fire.next_fuel(defs, pc, s) != "charcoal":
		return "the screen offers charcoal"
	why = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(s.id)})
	if why != "" or Inventory.count(pc.inventory, "firewood") != 3 or Inventory.count(pc.inventory, "charcoal") != 1:
		return "a charcoal fed, the firewood kept: %s" % why
	var h := Fire.hours_left(defs, s)
	if h < 16.0 or h > 26.0:   # (0.79, warm079: 25 h, a lump a day now a lantern is topped up four at a time and burns on through the day)
		return "a charcoal a night: %.1f h" % h
	if Places.lamp_log_hours(defs, s) != h:
		return "the night's measure is a charcoal"
	# a villager keeping lamps at home feeds it charcoal, never firewood
	var torch := _put(w, "standing_torch", pc.pos)
	if not Places.lamp_takes(defs, torch, "firewood") or Places.lamp_takes(defs, s, "firewood") or not Places.lamp_takes(defs, s, "charcoal"):
		return "a torch takes wood, a lantern charcoal"
	return _problems(w)


## 1.5 (lanterns_out_by_day): from sunrise to sunset a standing lantern is out and keeps its charcoal, then shines
## again by itself; a torch burns on; a skipped day takes the night's share, whole.
func lanterns_go_out_by_day() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var lantern := _put(w, "standing_lantern", pc.pos)
	var torch := _put(w, "standing_torch", pc.pos)
	if lantern.is_empty() or torch.is_empty():
		return "no ground"
	var day0 := w.time / Clock.DAY * Clock.DAY
	var hrs: Array = Clock.daylight_hours(day0, defs.config.calendar)
	var burned := {}
	var seen := {}
	for h in 24:
		w.time = day0 + h * Clock.HOUR + 1800
		lantern["fuel"] = 5.0
		torch["fuel"] = 5.0
		for i in 60:
			Fire.tick(w, defs, 60)
		var sun: bool = h + 0.5 >= float(hrs[0]) and h + 0.5 < float(hrs[1])
		seen[sun] = true
		if (5.0 - float(lantern.fuel) > 0.001) == sun:
			return "at %d:30 (sun up: %s) the lantern burned %.3f" % [h, sun, 5.0 - float(lantern.fuel)]
		if Fire.shining(w, defs, lantern) == sun or not Fire.shining(w, defs, torch) or 5.0 - float(torch.fuel) < 0.001:
			return "at %d:30 (sun up: %s) it shines: %s, the torch: %s" % [h, sun, Fire.shining(w, defs, lantern), Fire.shining(w, defs, torch)]
		burned["l"] = float(burned.get("l", 0.0)) + 5.0 - float(lantern.fuel)
	if seen.size() != 2:
		return "a day has light and dark"
	for type in ["glow_lantern", "sung_lantern"]:   # (magic too, so a waking lasts twice the nights)
		if not bool(defs.get_def("structures", type).burns.get("night_only", false)):
			return "%s burns by day" % type
	w.time = day0
	var skipped := Fire.burn_for(w, defs, lantern, 24.0)
	if absf(skipped - float(burned.l)) > 0.09:
		return "a skipped day burns %.2f, a day lived %.2f" % [skipped, burned.l]
	if skipped > 0.08 * 24.0 * 0.75:
		return "a night's charcoal, not a day's: %.2f" % skipped
	return _problems(w)


func the_glow_lantern_takes_a_cast() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var s := _put(w, "glow_lantern", pc.pos)
	if s.is_empty():
		return "no ground"
	_beside(w, s)
	_give(w, pc, "firewood", 2)
	if Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(s.id)}) == "" or Fire.lit(s):
		return "never fed"
	if Commands.apply(w, defs, {"type": "charge_lantern", "structure": int(s.id)}) == "":
		return "no spell known: refused"
	pc.skills["magic"] = 2.0
	if not pc.spells.has("glimmer"):
		pc.spells.append("glimmer")
	var rest := float(pc.needs.rest)
	var pe = w.entities[w.homestead]
	var strain := int(pe.ai.get("strain", 0))
	var why := Commands.apply(w, defs, {"type": "charge_lantern", "structure": int(s.id)})
	if why != "":
		return "charged: %s" % why
	if float(pc.needs.rest) >= rest:
		return "a cast's price paid: rest %.1f -> %.1f" % [rest, float(pc.needs.rest)]
	var ev := _last(w, "lantern_charged")
	if ev.is_empty() or ev.data.has("awry"):
		return "charged: %s" % [ev]
	if not Fire.lit(s) or Fire.hours_left(defs, s) < 20.0:
		return "it burns four times the Glimmer's hours: %.1f" % Fire.hours_left(defs, s)
	if _last(w, "cast").is_empty():
		return "a cast, as any cast"
	if int(pe.ai.get("strain", 0)) <= strain:
		return "the land strained as casts do: %d -> %d" % [strain, int(pe.ai.get("strain", 0))]
	# never on a villager's lamp round
	if not Places.lamps(w, defs, Places.area(w, "homestead")).filter(func(x): return int(x.id) == int(s.id)).is_empty():
		return "the household never feeds it"
	return _problems(w)


# --- burning -----------------------------------------------------------------------------------

## A lone storehouse near the player in a world without the map's people (nobody to fight it).
func _lone(type := "storehouse", p_seed := 7) -> Array:
	var w := _world(p_seed, false)
	var pc := w.pc_entity()
	var s := _put(w, type, pc.pos + Vector2i(0, 6))
	_beside(w, s)
	return [w, s]


func set_alight_needs_a_torch() -> String:
	var a := _lone()
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	if Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)}) == "":
		return "no torch: refused"
	_give(w, pc, "torch", 1)
	var why := Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	if why != "" or not s.has("fire") or Inventory.count(pc.inventory, "torch") != 0:
		return "set alight, the torch spent: %s" % why
	if w.fires.size() != 1:
		return "the world's list of fires"
	if Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)}) == "":
		return "alight already"
	return _problems(w)


func it_catches_then_burns_down() -> String:
	var a := _lone()
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = pc.pos + Vector2i(-6, 0)
	_run(w, 20 * 60)
	if not s.has("fire") or int(s.fire.c) != 0:
		return "twenty minutes in, still smouldering: %s" % [s.get("fire")]
	_run(w, 40 * 60)
	if not s.has("fire") or int(s.fire.c) != 1 or _last(w, "fire_caught").is_empty():
		return "within the hour it has caught: %s" % [s.get("fire")]
	_run(w, 4 * Clock.HOUR)
	if s.has("fire") or String(s.type) != "ruined_hut" or int(s.get("burned", 0)) != 1 or String(s.get("was", "")) != "storehouse":
		return "unfought, it burns down to a ruin: %s" % [s]
	if not w.fires.is_empty() or _last(w, "burned_down").is_empty():
		return "nothing alight now"
	return _problems(w)


func beaten_out_in_time() -> String:
	var a := _lone()
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	_run(w, 10 * 60)
	var why := Commands.apply(w, defs, {"type": "fight_fire", "structure": int(s.id)})
	if why != "":
		return "fight it: %s" % why
	_run(w, 20 * 60)
	if s.has("fire") or String(s.type) != "storehouse":
		return "a smoulder beaten out in time: %s" % [s.get("fire")]
	var ev := _last(w, "fire_put_out")
	if ev.is_empty() or Wear.condition(s) >= Wear.FULL:
		return "out, and the worse for it: %s, %d" % [ev, Wear.condition(s)]
	if pc.action != null:
		return "the job's done: they stand down"
	return _problems(w)


func _heat_after(sky: String, type: String, minutes: int) -> float:
	var a := _lone(type)
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	w.weather["sky"] = sky
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = pc.pos + Vector2i(-6, 0)
	_run(w, minutes * 60)
	return float(s.fire.h) if s.has("fire") else -1.0


func rain_slows_it() -> String:
	var fair := _heat_after("fair", "storehouse", 30)
	var rain := _heat_after("rain", "storehouse", 30)
	var storm := _heat_after("storm", "storehouse", 30)
	if not (fair > rain and rain > storm and storm > 0.0):
		return "fair %.3f, rain %.3f, storm %.3f" % [fair, rain, storm]
	return ""


func stone_resists() -> String:
	var timber := _heat_after("fair", "storehouse", 30)
	var stone := _heat_after("fair", "stone_storehouse", 30)
	if not (stone > 0.0 and stone < timber):
		return "half stone burns slower: %.3f against %.3f" % [stone, timber]
	for t in ["stone_wall", "well", "forge", "armoury"]:
		if Burning.burnable(defs, t):
			return "%s won't burn" % t
	return ""


func neighbours_drop_work_to_fight_it() -> String:
	var w := _world(7, true)
	var hut: Variant = _of_place(w, "homestead", "hut")
	if hut == null:
		return "the homestead's hut"
	var stranger = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and Places.home_id(w, o) == "brackenford":
			stranger = o
			break
	stranger.pos = Places.beside(w, defs, hut, Vector2i(int(hut.pos[0]) - 2, int(hut.pos[1])))
	stranger.tier = 1
	_give(w, stranger, "torch", 1)
	var why := Burning.set_alight(w, defs, stranger, int(hut.id))
	if why != "":
		return "set alight: %s" % why
	stranger.pos = Vector2i(int(hut.pos[0]) - 15, int(hut.pos[1]))
	var fought := {}
	for i in 30:
		_run(w, 60)
		for id in w.bubble_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.action != null and String(o.action.get("type", "")) == "fight_fire":
				fought[o.id] = true
		if not hut.has("fire"):
			break
	if fought.is_empty():
		return "nobody of the homestead turned out"
	if fought.has(stranger.id):
		return "the fire-raiser doesn't fight it"
	if hut.has("fire") or String(hut.type) != "hut":
		return "the household beat it out: %s" % [hut.get("fire")]
	return _problems(w)


func burned_down_is_a_ruin_and_stores_are_lost() -> String:
	var a := _lone()
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	for it in [["stone", 20], ["poles", 20], ["roots", 20], ["firewood", 20], ["iron", 20]]:
		Inventory.add(s.storage, String(it[0]), int(it[1]))
		w.ledger_change(String(it[0]), int(it[1]))
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = pc.pos + Vector2i(-6, 0)
	_run(w, 6 * Clock.HOUR)
	if int(s.get("burned", 0)) != 1:
		return "burned down: %s" % [s]
	var ev := _last(w, "burned_down")
	if ev.is_empty() or (ev.data.lost as Dictionary).is_empty():
		return "much of what it held is lost: %s" % [ev]
	if (ev.data.lost as Dictionary).has("roots") == false:
		return "food never survives a fire"
	return _problems(w)   # (the ledger holds: Invariants)


func a_burned_building_is_raised_again() -> String:
	var a := _lone("hut")
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = pc.pos + Vector2i(-6, 0)
	_run(w, 6 * Clock.HOUR)
	if int(s.get("burned", 0)) != 1:
		return "burned"
	_beside(w, s)
	var why := Commands.apply(w, defs, {"type": "rebuild", "structure": int(s.id)})
	if why != "":
		return "lay the rebuild: %s" % why
	var plan = Wear.plan_on(w, int(s.id))
	if plan == null or not plan.has("rebuild"):
		return "a plan over the ruin"
	var inputs: Dictionary = Building.inputs_of(defs, plan)
	var full: Dictionary = {}
	for inp in defs.get_def("structures", "hut").build.inputs:
		full[String(inp.item)] = int(inp.qty)
	for item in full:
		if int(inputs.get(item, 0)) >= int(full[item]) or int(inputs.get(item, 0)) < int(full[item]) / 3:
			return "a good part of the cost: %s of %s" % [inputs, full]
	for item in inputs:
		plan.delivered[item] = int(inputs[item])
		w.ledger_change(item, int(inputs[item]))
	var hours := Building.labour_of(defs, plan)
	if hours >= float(defs.get_def("structures", "hut").build.labour_hours):
		return "less labour than building afresh"
	Building.add_labour(w, defs, pc, plan, int(hours * 3600.0) + 3600)
	if String(s.type) != "hut" or s.has("burned") or s.has("was"):
		return "it stands again as a hut: %s" % [s]
	if _last(w, "rebuilt").is_empty():
		return "rebuilt"
	return _problems(w)


func the_border_shrinks() -> String:
	var w := _world(7, false)
	var base: Rect2i = Places.base_area(w, "homestead")
	var at := Vector2i(base.end.x + 3, base.get_center().y)
	var s := {}
	for dy in range(-6, 7):
		var p := at + Vector2i(0, dy)
		if Building.placement_problem(w, defs, "storehouse", p) == "":
			s = w.add_structure(defs, "storehouse", p, 0.0)
			break
	if s.is_empty():
		return "no ground just outside the homestead"
	var grown: Rect2i = Places.area(w, "homestead")
	if grown.end.x <= base.end.x:
		return "a building just outside grows the home: %s against %s" % [grown, base]
	var pc := w.pc_entity()
	_beside(w, s)
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = base.get_center()
	_run(w, 6 * Clock.HOUR)
	if int(s.get("burned", 0)) != 1:
		return "burned down"
	var after: Rect2i = Places.area(w, "homestead")
	if after.end.x >= grown.end.x:
		return "the border shrinks back: %s, was %s" % [after, grown]
	return _problems(w)


func a_crime_when_seen() -> String:
	var w := _world(7, true)
	var pc := w.pc_entity()
	var hut: Variant = _of_place(w, "brackenford", "hut")
	var watcher = null
	for m in Places.members(w, "brackenford"):
		watcher = m
		break
	pc.pos = Places.beside(w, defs, hut, Vector2i(int(hut.pos[0]) - 2, int(hut.pos[1])))
	watcher.pos = pc.pos + Vector2i(0, 2)
	watcher.tier = 1
	watcher.action = null
	var before := Social.opinion(w, watcher.id, w.pc)
	_give(w, pc, "torch", 1)
	var why := Commands.apply(w, defs, {"type": "set_alight", "structure": int(hut.id)})
	if why != "":
		return why
	var ev := _last(w, "set_alight")
	if ev.is_empty() or not bool(ev.data.seen) or String(ev.data.get("place", "")) != "brackenford":
		return "seen at it: %s" % [ev]
	if Social.opinion(w, watcher.id, w.pc) > before - Burning.SEEN_ANGER + 1.0:
		return "they think far less of you: %.0f -> %.0f" % [before, Social.opinion(w, watcher.id, w.pc)]
	return _problems(w)


## Brackenford put to the torch by the player, and left to burn down (its people beating at it
## as they would, every building far enough gone that it falls first).
func _raze(w: World) -> String:
	var pc := w.pc_entity()
	pc.pos = Places.area(w, "brackenford").get_center()
	while not w.map.walkable(pc.pos) or w.structure_at(pc.pos) != null:
		pc.pos += Vector2i(1, 0)
	_give(w, pc, "torch", 1)
	var why := Burning.raze(w, defs, pc, "brackenford")   # (1.3, band_raze: the one-tap command went; the band's order sets each alight, so the whole village at once is the band hook's)
	if why != "":
		return "raze: %s" % why
	for s in w.fires:
		s.fire.h = 1.0
		s.fire.c = 1
		s.fire.b = 0.97
	pc.pos = Places.area(w, "homestead").get_center()
	_run(w, 30 * 60)
	return ""


func razed_and_struck_off() -> String:
	var w := _world(7, true)
	var people := Places.members(w, "brackenford").size()
	var why := _raze(w)
	if why != "":
		return why
	if not w.fires.is_empty():
		return "all burned: %d still alight" % w.fires.size()
	if not Salt.struck(w, "brackenford"):
		return "razed: struck off (%s)" % [_last(w, "razed")]
	var ev := _last(w, "razed")
	if ev.is_empty() or int(ev.who[0]) != w.pc or int(ev.data.fled) + int(ev.data.yielded) != people:
		return "its %d people fled or yielded: %s" % [people, ev]
	if not Places.members(w, "brackenford").is_empty():
		return "nobody lives there now"
	var Far = load("res://sim/systems/far.gd")
	if "brackenford" in Far._stops(w, defs, Vector2i(383, 123)):
		return "off the traders' roads"
	return _problems(w)


func salted_ground_grows_nothing_and_nobody_settles() -> String:
	var w := _world(7, true)
	var why := _raze(w)
	if why != "":
		return why
	var pc := w.pc_entity()
	pc.pos = Places.area(w, "brackenford").get_center()
	while not w.map.walkable(pc.pos) or w.structure_at(pc.pos) != null:
		pc.pos += Vector2i(1, 0)
	var n := Salt.needed(w, "brackenford")
	if n <= 0:
		return "salt needed"
	if Commands.apply(w, defs, {"type": "salt_earth"}) == "":
		return "no salt: refused"
	_give(w, pc, "salt", n)
	why = Commands.apply(w, defs, {"type": "salt_earth"})
	if why != "":
		return "salt it: %s" % why
	var field: Variant = _of_place(w, "brackenford", "field")
	if field != null:
		field["crop"] = {"id": "barley", "progress": 1.0, "planted": w.time, "tended": w.time}
		Farming.day(w, defs)
		if String((field["crop"] as Dictionary).get("failed", "")) != "salt":
			return "a crop on salted ground fails: %s" % [field["crop"]]
	if not Salt.blights(w, Places.area(w, "brackenford").get_center()):
		return "nothing grows"
	if Newcomer.stands_empty(w, defs, "brackenford") or Newcomer.start_refusal(w, defs, "brackenford") == "":
		return "nobody settles a salted village"
	if not Salt.blights(w, Places.area(w, "homestead").get_center()) == false:
		return "only its ground"
	# the salt fades over the years: certain for most of it, then a chance, then gone
	var until := Salt.until_at(w, Places.area(w, "brackenford").get_center())
	var years := float(until - w.time) / float(Clock.year_seconds(defs.config.calendar))
	if years < 25.0 or years > 35.0:
		return "about thirty years: %.1f" % years
	w.time = until + 1
	if Salt.blights(w, Places.area(w, "brackenford").get_center()) or Newcomer.start_refusal(w, defs, "brackenford") != "":
		return "the salt gone, it grows and can be settled again"
	if not Salt.struck(w, "brackenford"):
		return "struck off for good"
	return ""


func word_of_it_and_dread() -> String:
	var w := _world(7, true)
	var friend = null   # someone of Eastmere made a friend of a Brackenford villager
	var bm = Places.members(w, "brackenford")[0]
	for m in Places.members(w, "eastmere"):
		friend = m
		break
	Social.form(w, "friend", friend.id, bm.id)
	var before := Social.opinion(w, friend.id, w.pc)
	var why := _raze(w)
	if why != "":
		return why
	if Social.opinion(w, friend.id, w.pc) > before - Burning.FRIENDS_REMEMBER + 1.0:
		return "the razed's friends remember: %.0f -> %.0f" % [before, Social.opinion(w, friend.id, w.pc)]
	_run(w, Clock.HOUR)
	if Repute.strength(w, defs, w.pc_entity(), "razer") <= 0.0:
		return "word goes round: the razer of a village"
	# someone who has heard of it dreads you
	var heard = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc and Burning.dread(w, o, w.pc) > 0.0:
			heard = o
			break
	if heard == null:
		return "someone who heard it dreads you"
	return _problems(w)


func a_save_mid_fire() -> String:
	var a := _lone()
	var w: World = a[0]
	var s: Dictionary = a[1]
	var pc := w.pc_entity()
	_give(w, pc, "torch", 1)
	Commands.apply(w, defs, {"type": "set_alight", "structure": int(s.id)})
	pc.pos = pc.pos + Vector2i(-6, 0)
	_run(w, 50 * 60)
	w.quantize()
	var d := Codec.to_dict(w, defs, "t")
	var res: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	var w2: World = res.world
	w2.checks = true
	if w2.fires.size() != 1:
		return "the fire is still alight after a load: %d" % w2.fires.size()
	if _form(w) != _form(w2):
		return "the reload reads the same"
	_run(w, 2 * Clock.HOUR)
	_run(w2, 2 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "and runs on the same"
	return _problems(w2)


func nothing_burning_costs_nothing() -> String:
	var w := _world(7, true)
	if not w.fires.is_empty():
		return "nothing alight in a new world"
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and not Burning.npc_option(w, defs, o).is_empty():
			return "no fire to fight"
	return ""


func help_says_so() -> String:
	var all := ""
	for k in Help.TITLES:
		all += Help.text(String(k), defs) + "\n"
	for want in ["torch", "stone wall", "glow-lantern", "salt", "raze"]:
		if all.to_lower().find(want) < 0:
			return "Help mentions %s" % want
	return ""


# --- the player's world -------------------------------------------------------------------------

## With `--playtest <world.json>`: a building at the player's home set alight in their world, run
## an hour at a time as the game runs it: the household turns out, it is out or down within the
## day, the books balance, and a save mid-fire loads the same.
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
	var pc = w.pc_entity()
	var home: String = Places.home_id(w, pc)
	var had := Invariants.check(w, defs)   # (a world may come with complaints of its own)
	var t0 := Time.get_ticks_msec()
	Sim.run(w, defs, Clock.HOUR)
	var quiet := Time.get_ticks_msec() - t0
	var target = null
	for s in w.structures:
		var sd: Dictionary = defs.get_def("structures", s.type)
		if Burning.burnable(defs, String(s.type)) and Wear.place_of(w, s) == home and int(sd.get("capacity", 0)) == 0 and s.has("storage") and not bool(sd.get("nest", false)):
			target = s
			break
	if target == null:
		return "(the world: no store at home that would burn)"
	var why: String = Burning.set_alight(w, defs, pc, int(target.id), true)
	if why != "":
		return "set alight: %s" % why
	var n: int = w.events.size()
	var fought := {}
	t0 = Time.get_ticks_msec()
	var hours := 0
	while hours < 24 and w.fires.size() > 0:
		for i in 60:
			Sim.run(w, defs, 60)
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind == "person" and e.action != null and String(e.action.get("type", "")) == "fight_fire":
					fought[e.id] = e.name
		hours += 1
		if hours == 1:
			var res: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
			if res.world == null or (res.world.fires.size() != w.fires.size()):
				return "a save mid-fire: %s" % [res.get("error", "fires %d" % (0 if res.world == null else res.world.fires.size()))]
	var burning := (Time.get_ticks_msec() - t0) / float(maxi(1, hours))
	var said := []
	for ev in w.events.slice(n):
		if ev.kind in ["fire_caught", "fire_put_out", "burned_down"]:
			said.append(EventText.sentence(ev, w, defs))
	print("  %s at %s: %d h; fought by %s; %s" % [target.type, home, hours, fought.values(), " / ".join(said)])
	print("  an hour with nothing alight %d ms; an hour with a fire %.0f ms (loaded machine)" % [quiet, burning])
	if fought.is_empty():
		return "nobody turned out to fight it"
	if not w.fires.is_empty():
		return "still burning after a day"
	var bad := Array(Invariants.check(w, defs)).filter(func(x): return not had.has(x))
	if not bad.is_empty():
		return "invariants: %s" % [bad]
	return ""
