extends SceneTree
## 1.6: the tutorial dream's first night, by the commands the screen gives. Names are the ledger's proof:
##  - water_is_drunk_then_drawn (dream_draw_water; 1.7, npe_drink_then_draw: in that order): no water in the
##    pack; the stream is a short walk from the start; drinking from it is the step, and then drawing is;
##  - the_first_hunt (dream_first_hunt): thatch cut from the reeds by the stream, a sling made of it, a rabbit out on the grass that comes by
##    itself and is still there to be had if one gets away, shot with the sling, its meat cooked at the
##    campfire, eaten (before the berries, however full they were), and its pelt sewn into a hood with two
##    more rabbits' (1.7, npe_second_rabbit); each act its own step, in order;
##  - the_woods_come_first (dream_woods_first): they start alone in a clearing in the woods, everything the
##    first steps want near by and nobody within sight of it; the path leads to the village, walked for
##    real; then a chat and a bed there end the night;
##  - none_of_it_crosses: the real character's pack, skills, needs, and dice are as they were, and the second
##    night starts without any of it.
##   godot --headless --path game --script res://tools/check_dream160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Pathing := preload("res://sim/systems/pathing.gd")

const UTC := "2026-12-30T00:00:00Z"
const NAMES := ["water_is_drunk_then_drawn", "the_first_hunt", "the_woods_come_first", "none_of_it_crosses"]

var defs
var _hunted = null


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = "a script error" if msg == null else String(msg)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _real(seed_ := 11) -> World:
	var w := World.new()
	w.found(defs, seed_, UTC)
	return w


func _cmd(d, c: Dictionary) -> String:
	return Commands.apply(d, defs, c)


func _at(d) -> String:
	return String(Dreaming.current(d).get("id", ""))


func _until(d, step: String, hours: float) -> bool:
	var end: int = d.time + int(hours * 3600)
	while d.time < end and not d.dreaming.seen.has(step):
		Sim.run(d, defs, 60)
	return d.dreaming.seen.has(step)


func _to_water(d) -> int:
	var pc = d.pc_entity()
	var best := 1 << 20
	var at := Vector2i(-1, -1)
	for y in range(30, 47):
		for x in range(15, 30):
			var p := Vector2i(x, y)
			if not d.map.walkable(p) or d.map.terrain_at(p) == "reeds":
				continue
			var wet := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				wet = wet or d.map.terrain_at(p + o) == "stream"
			if wet:
				var n: int = Pathing.find(d.map, pc.pos, p).size()
				if n > 0 and n < best:
					best = n
					at = p
	pc.action = null
	pc.pos = at
	return best


func water_is_drunk_then_drawn() -> String:
	var d := Dreaming.build(defs, _real(), UTC, "shore")
	var pc = d.pc_entity()
	if Inventory.count(pc.inventory, "water") > 0:
		return "they start with water in the pack"
	for s in ["wake", "walk", "gather", "eat"]:
		Dreaming.mark(d, s)
	if _at(d) != "drink":
		return "after eating comes %s" % _at(d)
	var away := _to_water(d)
	if away > 12:
		return "the stream is %d steps off" % away
	var why := _cmd(d, {"type": "satisfy", "need": "water"})
	if why != "" or _at(d) != "draw":
		return "drinking: %s, step %s" % [why, _at(d)]
	why = _cmd(d, {"type": "work", "process": "draw_water", "repeat": false})
	if why != "" or not _until(d, "draw", 1.0):
		return "drawing water: %s" % why
	print("  the stream %d steps off; then %s" % [away, _at(d)])
	return "" if Inventory.count(pc.inventory, "water") > 0 and _at(d) == "need" else "after drawing: %d water, step %s" % [Inventory.count(pc.inventory, "water"), _at(d)]


func _hunt(real, print_it := true):
	var d := Dreaming.build(defs, real, UTC, "shore")
	var pc = d.pc_entity()
	for s in ["wake", "walk", "gather", "eat", "draw", "drink", "need"]:
		Dreaming.mark(d, s)
	d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
	pc.needs["food"] = 100.0
	var why := _cmd(d, {"type": "place_plan", "structure": "campfire", "x": pc.pos.x + 1, "y": pc.pos.y})
	why += _cmd(d, {"type": "build"})
	if why != "" or not _until(d, "campfire", 3.0) or _at(d) != "thatch":
		return "the campfire: %s, step %s" % [why, _at(d)]
	var fire: Vector2i = pc.pos
	if Inventory.count(pc.inventory, "thatch") > 0:
		return "they start with thatch"
	pc.pos = Vector2i(21, 39)
	why = _cmd(d, {"type": "work", "process": "cut_thatch", "repeat": false})
	if why != "" or not _until(d, "thatch", 3.0) or _at(d) != "sling" or Inventory.count(pc.inventory, "thatch") < 2:
		return "the thatch: %s, step %s, %s" % [why, _at(d), pc.inventory]
	pc.action = null
	pc.pos = fire
	why = _cmd(d, {"type": "work", "process": "make_sling", "repeat": false})
	if why != "" or not _until(d, "sling", 2.0) or _at(d) != "rabbit":
		return "the sling: %s, step %s" % [why, _at(d)]
	Sim.run(d, defs, 120)
	var r = Dreaming.nearest_rabbit(d, Dreaming.RABBIT_NEAR)
	if r == null:
		return "no rabbit came"
	# one that gets away: gone, and another comes
	r.alive = false
	r.pos = null
	Sim.run(d, defs, 120)
	r = Dreaming.nearest_rabbit(d, Dreaming.RABBIT_NEAR)
	if r == null:
		return "no second rabbit came"
	var said := Dreaming.words(d, defs, Dreaming.current(d))
	if not said.contains(" to the ") or said.contains("%"):
		return "the rabbit's step says %s" % said
	var t0: int = d.time
	var shots := 0
	while not d.dreaming.seen.has("rabbit") and d.time < t0 + 4 * 3600:
		r = Dreaming.nearest_rabbit(d)
		if r != null and pc.combat.is_empty():
			_cmd(d, {"type": "stance", "intent": "aggressive", "method": Combat.hunt_method(defs, pc)})   # (as the sheet's Hunt: main._attack)
			why = _cmd(d, {"type": "attack", "target": r.id})
			shots += 1 if why == "" else 0
		Sim.run(d, defs, 5)
	if not d.dreaming.seen.has("rabbit"):
		return "no rabbit shot in four hours (%d tries, last: %s)" % [shots, why]
	var took: int = d.time - t0
	if Inventory.count(pc.inventory, "raw_meat") < 1 or Inventory.count(pc.inventory, "rabbit_pelt") != 1 or _at(d) != "cook":
		return "the rabbit gave %s, step %s" % [pc.inventory, _at(d)]
	pc.combat = {}
	pc.action = null
	pc.pos = fire
	Sim.run(d, defs, 60)
	why = _cmd(d, {"type": "work", "process": "cook_meat", "repeat": false})
	if why != "" or not _until(d, "cook", 1.0) or _at(d) != "meal":
		return "cooking: %s, step %s" % [why, _at(d)]
	var berries: int = Inventory.count(pc.inventory, "berries")
	var meat: int = Inventory.count(pc.inventory, "cooked_meat")
	pc.needs["food"] = 99.5
	Sim.run(d, defs, 60)
	why = _cmd(d, {"type": "satisfy", "need": "food"})
	if why != "" or _at(d) != "pelts" or Inventory.count(pc.inventory, "berries") != berries or Inventory.count(pc.inventory, "cooked_meat") >= meat:
		return "eating it: %s, step %s, %s" % [why, _at(d), pc.inventory]
	t0 = d.time   # 1.7 (npe_second_rabbit): two more, for their pelts
	while not d.dreaming.seen.has("pelts") and d.time < t0 + 8 * 3600:
		r = Dreaming.nearest_rabbit(d)
		if r != null and pc.combat.is_empty():
			_cmd(d, {"type": "stance", "intent": "aggressive", "method": Combat.hunt_method(defs, pc)})
			_cmd(d, {"type": "attack", "target": r.id})
		Sim.run(d, defs, 5)
	pc.combat = {}
	pc.action = null
	if Inventory.count(pc.inventory, "rabbit_pelt") != 3 or _at(d) != "hood":
		return "two more rabbits: %d pelts, step %s" % [Inventory.count(pc.inventory, "rabbit_pelt"), _at(d)]
	why = _cmd(d, {"type": "work", "process": "sew_fur_hood", "repeat": false})
	if why != "" or not _until(d, "hood", 3.0) or _at(d) != "worn":
		return "the hood: %s, step %s" % [why, _at(d)]
	Dreaming.mark(d, "worn")   # 1.7 (npe_hood_worn): the screen's, as the pack's Equipped opens (ui_dream170_check)
	if print_it:
		print("  a rabbit in %d minutes (%d goes at it); \"%s\"" % [took / 60, shots, said])
	_hunted = d
	return ""


func the_first_hunt() -> String:
	for s in [11, 12, 13]:   # (three characters: three dreams' dice)
		var why = _hunt(_real(s))
		if why == null or why != "":
			return "%d: %s" % [s, why]
	return ""


func the_woods_come_first() -> String:
	var why = _hunt(_real(), false)
	if why == null or why != "":
		return String(why) if why != null else "a script error"
	var d = _hunted
	var pc = d.pc_entity()
	var start := Vector2i(int(d.dreaming.from[0]), int(d.dreaming.from[1]))
	var fresh := Dreaming.build(defs, _real(), UTC, "shore")
	var trees := 0
	for y in range(-9, 10):
		for x in range(-14, 15):
			if fresh.map.terrain_at(start + Vector2i(x, y)) == "forest":
				trees += 1
	for e in fresh.living_people():
		if e.id != fresh.pc and maxi(absi(e.pos.x - start.x), absi(e.pos.y - start.y)) < 15:
			return "%s is %s from the start" % [e.name, e.pos - start]
	if trees < 120:
		return "%d trees about the start" % trees
	var words := Dreaming.words(d, defs, Dreaming.current(d))
	pc.action = null
	pc.pos = start
	var to := Vector2i(18, 19)
	var steps: int = Pathing.find(d.map, start, to).size()
	why = _cmd(d, {"type": "walk_to", "x": to.x, "y": to.y})
	if why != "" or not _until(d, "village", 2.0) or _at(d) != "talk":
		return "to the village: %s, at %s, step %s" % [why, pc.pos, _at(d)]
	var o = null
	for e in d.living_people():
		if e.id != d.pc and (e.action == null or String(e.action.type) != "sleep"):
			o = e
	pc.action = null
	o.action = null
	o.pos = pc.pos + Vector2i(1, 0)
	why = _cmd(d, {"type": "ask", "of": o.id, "request": "chat"})
	if why != "" or not _until(d, "talk", 2.0) or _at(d) != "sleep":   # 1.7 (npe_steps_wait): had, not agreed
		return "a chat: %s, step %s" % [why, _at(d)]
	pc.action = null
	d.time = Clock.day(d.time) * Clock.DAY + 21 * Clock.HOUR
	pc.needs["rest"] = 60.0
	why = _cmd(d, {"type": "sleep"})
	if why != "" or not Dreaming.done(d):
		return "the night: %s, step %s" % [why, _at(d)]
	print("  %d trees about the start; %d steps to the village; \"%s\"" % [trees, steps, words])
	return ""


func none_of_it_crosses() -> String:
	var real := _real()
	var rp = real.pc_entity()
	var was := [rp.inventory.duplicate(true), rp.skills.duplicate(), rp.needs.duplicate(), real.rng.state, rp.ai.duplicate(true)]
	var why = _hunt(real, false)
	if why == null or why != "":
		return String(why) if why != null else "a script error"
	var got := Dreaming.wake(_hunted, real)
	if not got.is_empty() or was != [rp.inventory, rp.skills, rp.needs, real.rng.state, rp.ai]:
		return "waking changed them: %s %s" % [got, rp.inventory]
	var h = Dreaming.build(defs, real, UTC, "hearth").pc_entity()
	for it in ["fur_hood", "rabbit_pelt", "cooked_meat", "raw_meat"]:
		if Inventory.count(h.inventory, it) > 0:
			return "the second night starts with %s" % it
	return ""
