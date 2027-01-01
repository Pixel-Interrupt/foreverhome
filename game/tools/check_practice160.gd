extends SceneTree
## 1.6 (full_pack_home; systems/practice.gd): somebody practising a gathering picks what home is short of before what it
## has plenty of, fills their pack when the work is far from home, and goes home by the armful when it's near.
##   godot --headless --path game --script res://tools/check_practice160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Practice := preload("res://sim/systems/practice.gd")
const Codec := preload("res://sim/save/codec.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-31T00:00:00Z"
var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	defs.load_dir("res://data")
	var names := ["they_pick_what_home_lacks", "far_from_home_they_fill_the_pack", "near_home_an_armful_will_do", "the_same_after_a_reload",
			"a_made_world_left_alone"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += int(msg != "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(day := 2) -> Array:
	var w := World.new()
	w.found(defs, 7, UTC, true)
	w._defs = defs
	w.time = day * Clock.DAY + 10 * Clock.HOUR
	for e in w.living_people():
		if e.id != w.pc and e.tier == 1 and Places.store(w, defs, e, Places.home_area(w, e)) != null:
			e.action = null
			return [w, e]
	return [w, null]


func they_pick_what_home_lacks() -> String:
	var g := _world()
	var w = g[0]
	var e = g[1]
	var store = Places.store(w, defs, e, Places.home_area(w, e))
	var can := ["forage_berries", "dig_roots", "cut_thatch"]
	var by := {}
	for full in ["berries", "roots"]:
		e.ai.erase(Practice.KEY)
		store.storage = [{"item": full, "qty": 200, "spoil": 0.0}]
		w.time += 1
		var worths := can.map(func(p): return snappedf(Practice.worth(w, defs, e, p), 0.01))
		by[full] = Practice.pick(w, defs, e, "foraging", can)
		print("   plenty of %s: %s of %s" % [full, by[full], worths])
	return "" if by.berries != "forage_berries" and by.roots != "dig_roots" and by.berries != by.roots else "they pick what home has plenty of"


## Somebody with nine firewood and room for more, at the work `d` tiles from their store: whether they'd go on.
func _at(d: int) -> Array:
	var g := _world()
	var w = g[0]
	var e = g[1]
	var store = Places.store(w, defs, e, Places.home_area(w, e))
	e.pos = Vector2i(int(store.pos[0]) + d, int(store.pos[1]))
	e.inventory = []
	Inventory.add(e.inventory, "firewood", 9)
	e.ai["goal"] = "pursue_aim"
	Practice.pick(w, defs, e, "forestry", ["chop_firewood"])
	return [w, e]


func far_from_home_they_fill_the_pack() -> String:
	var g := _at(30)
	var w = g[0]
	var e = g[1]
	if not Practice.fills(w, defs, e):
		return "they turn back with nine pieces of wood"
	var n := 9
	while Practice.fills(w, defs, e) and n < 200:
		Inventory.add(e.inventory, "firewood", 1)
		n += 1
	print("   they go home with %d pieces of wood, %.1f of %.1f kg" % [n, Inventory.weight(defs, e.inventory), Inventory.carry_limit(defs, e)])
	if n < 12 or n >= 200:
		return "%d isn't a full pack" % n
	e.inventory = []
	Inventory.add(e.inventory, "firewood", 9)
	e.ai["goal"] = "stock_firewood"
	return "" if not Practice.fills(w, defs, e) else "somebody fetching wood for a cold hearth dawdles"


func near_home_an_armful_will_do() -> String:
	var g := _at(4)
	return "" if not Practice.fills(g[0], defs, g[1]) else "they fill the pack four steps from the store"


func the_same_after_a_reload() -> String:
	var g := _world()
	var w = g[0]
	Practice.pick(w, defs, g[1], "forestry", ["chop_firewood", "cut_poles"])
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(a)), defs)
	if r.world == null:
		return "%s" % [r.error]
	return "" if JSON.stringify(r.world.entities[g[1].id].ai[Practice.KEY]) == JSON.stringify(g[1].ai[Practice.KEY]) else "the pick comes back different: %s" % [r.world.entities[g[1].id].ai[Practice.KEY]]


## Two days in summer about the player's village, nobody handed anything: what is carried when a practice's load is put away.
## A made world two years on, with the player standing in the village where the most people live for a gathering craft: a
## day and a half of summer, before and after, counting the loads put away after practising further from home than an armful is
## carried back over (Practice.NEAR). (In a young village everybody is busy with the chores, and where people have a craft to live
## for hardly anybody practises a gathering. In autumn least of all, with food and firewood to get in: of 40 worlds, 9 had
## somebody at it. In summer it was two of three, of which this is one.)
## What it holds to is that they practise at all. How full the packs are is printed and not judged: once wants moved people to
## their crafts, seven such worlds had five walks home from far off between them with the rule and five without, 82% full
## against 66 in one and 66 against 81 in another. `far_from_home_they_fill_the_pack` is the rule's own proof.
## (1.6.2: in one of up to three worlds. Most spare hours go to what people want for themselves now, so a day and a half
## of one village may have nobody at it: seen 16, 0, and 0 times in these three, and 34, 7, and 0 in 1.6.1.)
func a_made_world_left_alone() -> String:
	var said := ""
	var args := Args.parse()
	for p_seed in ([int(args.seed)] if args.has("seed") else [16, 14, 15]):
		said = _left_alone(p_seed)
		if said == "":
			return ""
	return said


func _left_alone(p_seed: int) -> String:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"map": "made"})
	w._defs = defs
	preload("res://sim/systems/skip.gd").skip_years(w, defs, 2)
	w.time = (w.time / (60 * Clock.DAY)) * 60 * Clock.DAY + 24 * Clock.DAY + 6 * Clock.HOUR
	var by := {}
	for e in w.living_people():
		var sk := String(Purpose.goal_of(e).get("skill", "")) if e.id != w.pc else ""
		if sk != "" and e.pos != null and not AI._gathers_by(defs, sk).is_empty():
			by[Places.home_id(w, e)] = int(by.get(Places.home_id(w, e), 0)) + 1
	var best := ""
	for h in by:
		if best == "" or by[h] > by[best]:
			best = h
	if best == "":
		return "nobody in the world lives for a gathering craft"
	w.pc_entity().pos = Places.free_beside(w, Places.area(w, best), w.pc_entity().pos)
	var saved := Codec.to_json(Codec.to_dict(w, defs, "t"))
	var got := []
	for before in [true, false]:
		Practice.off = before
		w = Codec.from_dict(JSON.parse_string(saved), defs).world
		w._defs = defs
		Tiers.update(w, defs)
		var loads := []
		var was := {}
		var n := 0
		var until: int = w.time + 36 * Clock.HOUR
		while w.time < until:
			var u: int = w.time + 300
			while w.time < u:
				Sim.step(w, defs)
			for e in w.living_people():
				if e.tier != 1 or e.id == w.pc or e.pos == null:
					continue
				var goal := String(e.ai.get("goal", ""))
				if goal == "pursue_aim" and not Places.home_area(w, e).grow(Practice.NEAR).has_point(e.pos):
					was[e.id] = true
				elif goal == "put_away" and was.has(e.id):
					was.erase(e.id)
					loads.append(Inventory.weight(defs, e.inventory) / Inventory.carry_limit(defs, e))
				n += int(goal == "pursue_aim")
		var sum := 0.0
		for l in loads:
			sum += l
		got.append([loads.size(), sum / maxf(1.0, loads.size()), n])
	Practice.off = false
	print("   walks home from practice in %s, a day and a half: before %d, %.0f%% full; now %d, %.0f%% full; seen at it %d times" % [best, got[0][0], got[0][1] * 100.0, got[1][0], got[1][1] * 100.0, got[1][2]])
	return "" if got[1][2] > 0 else "nobody practises in a world left alone"
