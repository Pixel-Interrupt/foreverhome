extends SceneTree
## 1.7: the tutorial dream after the designer's new-player test of 1.6.1, by the commands the screen gives
## (sim/systems/dreaming.gd). Names are the ledger's proof:
##  - drink_then_draw (npe_drink_then_draw): thirsty, they drink from the stream first, with nothing to drink
##    in the pack; then water is drawn, and is in the pack to carry;
##  - a_flag_on_what_the_step_wants (npe_arrow_to_things): every step that asks for something on the ground has
##    a flag there (Flags.asked, which the map draws with its arrow): the right ground, buildings, and beasts, near enough to
##    walk to, and the same flag till the step is done; a step that asks for nothing there has none, nor does
##    the real world;
##  - the_meat_is_in_the_pack (npe_meat_in_pack): a rabbit's meat is in the pack as it falls, and the next step
##    says so;
##  - three_rabbits_three_pelts (npe_second_rabbit): no pelts in the pack at the start; three rabbits hunted,
##    each giving a pelt (to a full pack too), counted on the banner; then the hood;
##  - the_hood_goes_on (npe_hood_worn): sewn, it is on their head, and the next step says it went on by itself
##    and sends them to the pack's Equipped;
##  - purpose_asked_once (npe_purpose_once): chosen when they were made, the second night has no such step and
##    they have it in the dream; not chosen, it is asked;
##  - what_the_first_night_taught (npe_no_second_forage): no foraging and no hunting on the second night,
##    apprenticed in foraging or not; an apprentice hunter sets a snare, which the first night didn't teach;
##  - a_pottage_of_several_things (npe_pottage): cooking is tried with a pottage, all it wants in the pack, its
##    fire lit however late it is; the meat isn't asked for; anything eaten of it is made good;
##  - every_step_waits_for_its_end (npe_steps_wait): each work of both nights begun isn't the step: not seen
##    the minute before its end, and seen at it: the gathering, the water, the campfire, the thatch, the sling, the
##    cooking, the hood, a chat, and a try of every skill there is (the snare among them); a work given up isn't.
##   godot --headless --path game --script res://tools/check_dream170.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const UTC := "2027-01-01T00:00:00Z"
const NAMES := ["drink_then_draw", "a_flag_on_what_the_step_wants", "the_meat_is_in_the_pack", "three_rabbits_three_pelts", "the_hood_goes_on",
		"purpose_asked_once", "what_the_first_night_taught", "a_pottage_of_several_things", "every_step_waits_for_its_end"]

var defs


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


# --- helpers ------------------------------------------------------------------------------------------

func _real(aim := "", appr := "") -> World:
	var w := World.new()
	w.found(defs, 11, UTC, true, {"pc": {"name": "Ashlin", "aim": aim}})
	w._defs = defs
	if appr != "":
		Apprentice.take(w, defs, w.pc_entity(), appr)
	return w


func _cmd(d, c: Dictionary) -> String:
	return Commands.apply(d, defs, c)


func _at(d) -> String:
	return String(Dreaming.current(d).get("id", ""))


func _ids(d) -> Array:
	return Dreaming.steps(d).map(func(s): return String(s.id))


func _before(d, step: String) -> void:
	for id: String in _ids(d):
		if id == step:
			return
		Dreaming.mark(d, id)


func _words(d) -> String:
	return Dreaming.words(d, defs, Dreaming.current(d))


func _until(d, step: String, hours: float) -> bool:
	var end: int = d.time + int(hours * 3600)
	while d.time < end and not d.dreaming.seen.has(step):
		Sim.run(d, defs, 60)
	return d.dreaming.seen.has(step)


func _shore() -> World:
	var d := Dreaming.build(defs, _real(), UTC, "shore")
	d.time = Clock.day(d.time) * Clock.DAY + 9 * Clock.HOUR
	return d


func _have(d, item: String) -> int:
	return Inventory.count(d.pc_entity().inventory, item)


func _beside(d, at: Vector2i) -> Vector2i:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var p: Vector2i = at + off
		if d.map.walkable(p) and d.structure_at(p) == null and not d.living_people().any(func(e): return e.pos == p):
			return p
	return at


func _structure(d, type: String):
	for s in d.structures:
		if String(s.type) == type:
			return s
	return null


func _put(d, at: Vector2i) -> void:
	d.pc_entity().action = null
	d.pc_entity().pos = at


func _campfire(d) -> void:
	var pc = d.pc_entity()
	d.add_structure(defs, "campfire", pc.pos + Vector2i(1, 0), 12.0)
	Dreaming.mark(d, "campfire")


## A rabbit brought down with the sling, as the sheet's Hunt goes after it. "" or why not.
func _hunt_one(d) -> String:
	var pc = d.pc_entity()
	var was := int(d.dreaming.get("rabbits", 0))
	var end: int = d.time + 4 * 3600
	var why := ""
	while int(d.dreaming.get("rabbits", 0)) == was and d.time < end:
		var r = Dreaming.nearest_rabbit(d)
		if r != null and pc.combat.is_empty():
			_cmd(d, {"type": "stance", "intent": "aggressive", "method": Combat.hunt_method(defs, pc)})
			why = _cmd(d, {"type": "attack", "target": r.id})
		Sim.run(d, defs, 5)
	pc.combat = {}
	pc.action = null
	return "" if int(d.dreaming.get("rabbits", 0)) > was else "no rabbit in four hours (%s)" % why


# --- scenarios ----------------------------------------------------------------------------------------

func drink_then_draw() -> String:
	var d := _shore()
	_before(d, "drink")
	if _at(d) != "drink" or _have(d, "water") > 0:
		return "after eating comes %s, with %d water" % [_at(d), _have(d, "water")]
	if not _words(d).contains("stream") or not _words(d).contains("Drink"):
		return "the step says %s" % _words(d)
	var sp: Array = Dreaming.spot(d, defs)
	_put(d, _beside(d, sp[0]))
	var why := _cmd(d, {"type": "satisfy", "need": "water"})
	if why != "" or String(d.events[-1].data.get("from", "")) != "stream" or _at(d) != "draw":
		return "drinking: %s %s, step %s" % [why, d.events[-1].data, _at(d)]
	why = _cmd(d, {"type": "work", "process": "draw_water", "repeat": false})
	if why != "" or not _until(d, "draw", 1.0) or _have(d, "water") < 1 or _at(d) != "need":
		return "drawing: %s, %d water, step %s" % [why, _have(d, "water"), _at(d)]
	print("  drunk from the stream, then %d water drawn" % _have(d, "water"))
	return ""


func a_flag_on_what_the_step_wants() -> String:
	var real := _real()
	if not Flags.asked(real, defs).is_empty():
		return "the real world has a dream's flag"
	var d := _shore()
	var told := PackedStringArray()
	var wants := {"gather": "berry_thicket", "drink": "stream", "draw": "stream", "thatch": "reeds"}
	for id: String in _ids(d):
		if id == "cook":
			_campfire(d)
			_put(d, d.map.spawn)
		if id in ["rabbit", "pelts"]:
			d.pc_entity().inventory.append({"item": "sling", "qty": 1, "spoil": 0.0})
			Sim.run(d, defs, 120)
		var f: Array = Flags.asked(d, defs)
		if id in ["wake", "walk", "eat", "need", "campfire", "sling", "meal", "hood", "worn", "talk"]:
			if not f.is_empty():
				return "%s has a flag: %s" % [id, f]
		elif f.size() != 1:
			return "%s has %d flags" % [id, f.size()]
		else:
			var at := Vector2i(int(f[0].x), int(f[0].y))
			var pc = d.pc_entity()
			var away: int = maxi(absi(at.x - pc.pos.x), absi(at.y - pc.pos.y))
			if wants.has(id) and d.map.terrain_at(at) != String(wants[id]):
				return "%s's flag is on %s" % [id, d.map.terrain_at(at)]
			if id in ["drink", "draw"] and not range(1, 4).any(func(k): return d.map.walkable(at + Vector2i(k, 0))) and not range(1, 4).any(func(k): return d.map.walkable(at + Vector2i(0, k))):
				return "%s's flag is on the open water" % id
			if id in ["cook", "sleep"] and d.structure_at(at) == null:
				return "%s's flag is on no building" % id
			if id in ["rabbit", "pelts"] and at != Dreaming.nearest_rabbit(d).pos:
				return "%s's flag isn't on the rabbit" % id
			if away > (14 if id not in ["village", "sleep"] else 60):
				return "%s's flag is %d tiles off" % [id, away]
			if wants.has(id):   # a step along, and it stays where it was
				_put(d, pc.pos + Vector2i(0, 1))
				var g: Array = Flags.asked(d, defs)
				if Vector2i(int(g[0].x), int(g[0].y)) != at:
					return "%s's flag moved as they walked" % id
				_put(d, pc.pos - Vector2i(0, 1))
			told.append("%s: %s, %d off" % [id, f[0].note, away])
		Dreaming.mark(d, id)
	# from wherever the berries took them, the stream is the one by the clearing
	var d3 := _shore()
	_before(d3, "drink")
	_put(d3, Vector2i(5, 36) if d3.map.walkable(Vector2i(5, 36)) else d3.map.spawn - Vector2i(10, 0))
	var f3: Dictionary = Flags.asked(d3, defs)[0]
	if maxi(absi(int(f3.x) - d3.map.spawn.x), absi(int(f3.y) - d3.map.spawn.y)) > 10:
		return "from %s, the stream's flag is at %d, %d" % [d3.pc_entity().pos, f3.x, f3.y]
	# a building laid out, to walk up to
	var d2 := _shore()
	_before(d2, "campfire")
	_cmd(d2, {"type": "place_plan", "structure": "campfire", "x": d2.pc_entity().pos.x + 2, "y": d2.pc_entity().pos.y})
	if Flags.asked(d2, defs).size() != 1:
		return "no flag on the campfire laid out"
	# the second night's
	var places := {"cooking": "campfire", "medicine": "campfire", "smithing": "forge", "melee": "training_yard", "ranged": "archery_butts", "farming": "field"}
	for sk in ["medicine", "smithing", "melee", "ranged", "farming", "animal_handling", "oaksinging", "hunting"]:
		var h := Dreaming.build(defs, _real("", sk if sk != "hunting" else ""), UTC, "hearth")
		if sk == "hunting":
			h = Dreaming.build(defs, _hunter(), UTC, "hearth")
		for id: String in _ids(h):
			if id.begins_with("try:") and id != "try:construction":
				var f: Array = Flags.asked(h, defs)
				if f.size() != 1:
					return "%s has %d flags" % [id, f.size()]
				var at := Vector2i(int(f[0].x), int(f[0].y))
				var t := id.substr(4)
				var s = h.structure_at(at)
				if places.has(t) and (s == null or String(s.type) != String(places[t])):
					return "%s's flag is on %s" % [id, s.type if s != null else "the ground"]
				if t in ["oaksinging", "hunting"] and h.map.terrain_at(at) != "forest":
					return "%s's flag is on %s" % [id, h.map.terrain_at(at)]
				if t == sk:
					told.append("%s: %s" % [id, f[0].note])
			Dreaming.mark(h, id)
	print("  " + "; ".join(told))
	return ""


func _hunter() -> World:
	var r := _real()
	r.pc_entity().ai[Apprentice.KEY] = "hunting"
	return r


func the_meat_is_in_the_pack() -> String:
	var d := _shore()
	_before(d, "rabbit")
	d.pc_entity().inventory.append({"item": "sling", "qty": 1, "spoil": 0.0})
	var why := _hunt_one(d)
	if why != "" or _have(d, "raw_meat") < 1 or _at(d) != "cook":
		return "%s, %d meat, step %s" % [why, _have(d, "raw_meat"), _at(d)]
	if not _words(d).contains("already in your pack"):
		return "the step says %s" % _words(d)
	return ""


func three_rabbits_three_pelts() -> String:
	var d := _shore()
	if _have(d, Dreaming.PELT) > 0:
		return "they start with %d pelts" % _have(d, Dreaming.PELT)
	_before(d, "rabbit")
	d.pc_entity().inventory.append({"item": "sling", "qty": 1, "spoil": 0.0})
	var why := _hunt_one(d)
	if why != "" or _have(d, Dreaming.PELT) != 1:
		return "the first: %s, %d pelts" % [why, _have(d, Dreaming.PELT)]
	for s in ["cook", "meal"]:
		Dreaming.mark(d, s)
	if _at(d) != "pelts" or Dreaming.tally(d, Dreaming.current(d)) != [1, 3]:
		return "after the meal comes %s, counted %s" % [_at(d), Dreaming.tally(d, Dreaming.current(d))]
	why = _hunt_one(d)
	if why != "" or _have(d, Dreaming.PELT) != 2 or _at(d) != "pelts" or Dreaming.tally(d, Dreaming.current(d)) != [2, 3]:
		return "the second: %s, %d pelts, step %s" % [why, _have(d, Dreaming.PELT), _at(d)]
	d.pc_entity().inventory.append({"item": "logs" if defs.has("items", "logs") else "stone", "qty": 400, "spoil": 0.0})   # (a pack with room for nothing)
	why = _hunt_one(d)
	if why != "" or _have(d, Dreaming.PELT) != 3 or _at(d) != "hood":
		return "the third, the pack full: %s, %d pelts, step %s" % [why, _have(d, Dreaming.PELT), _at(d)]
	return ""


func the_hood_goes_on() -> String:
	var d := _shore()
	_before(d, "hood")
	Dreaming.look(d, defs)   # (three pelts: the hunts are three_rabbits_three_pelts')
	if Dreaming.hood_on(d, defs):
		return "a hood before it is sewn"
	var why := _cmd(d, {"type": "work", "process": "sew_fur_hood", "repeat": false})
	if why != "" or not _until(d, "hood", 3.0) or _at(d) != "worn":
		return "sewing: %s, step %s" % [why, _at(d)]
	if String(Needs.worn(defs, d.pc_entity()).get("head", "")) != Dreaming.HOOD:
		return "on the head: %s" % [Needs.worn(defs, d.pc_entity())]
	for bit in ["went on by itself", "nothing better", "Pack", "Equipped"]:
		if not _words(d).contains(bit):
			return "the step doesn't say %s: %s" % [bit, _words(d)]
	if String(Dreaming.current(d).target) != "pack":
		return "the step outlines %s" % Dreaming.current(d).target
	return ""


func purpose_asked_once() -> String:
	var goal := String(Purpose.choices(_real(), defs, _real().pc_entity())[0])
	var chosen := _real(goal)
	var was: Dictionary = chosen.pc_entity().ai.aim.duplicate()
	var d := Dreaming.build(defs, chosen, UTC, "hearth")
	if "aim" in _ids(d):
		return "chosen at the start, it is asked again"
	if String(d.pc_entity().ai.get("aim", {}).get("id", "")) != goal:
		return "they don't have it in the dream: %s" % [d.pc_entity().ai.get("aim")]
	d.pc_entity().ai.aim["id"] = "x"
	if chosen.pc_entity().ai.aim != was:
		return "the dream's is the real one"
	d = Dreaming.build(defs, _real(), UTC, "hearth")
	if not "aim" in _ids(d) or d.pc_entity().ai.has("aim"):
		return "left for later, it isn't asked: %s" % [_ids(d)]
	return ""


func what_the_first_night_taught() -> String:
	for appr in ["", "smithing"]:
		var ids := _ids(Dreaming.build(defs, _real("", appr), UTC, "hearth"))
		if "try:foraging" in ids or "try:hunting" in ids:
			return "apprenticed in '%s', the second night asks %s" % [appr, ids]
		if not "try:cooking" in ids or not "try:construction" in ids or (appr != "" and not "try:" + appr in ids):
			return "a try is missing: %s" % [ids]
	var ids := _ids(Dreaming.build(defs, _hunter(), UTC, "hearth"))
	if not "try:hunting" in ids or "try:foraging" in ids:
		return "an apprentice hunter's: %s" % [ids]
	return ""


func a_pottage_of_several_things() -> String:
	var d := Dreaming.build(defs, _real(), UTC, "hearth")
	var pc = d.pc_entity()
	_before(d, "try:cooking")
	d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
	if not _words(d).contains("pottage"):
		return "the step says %s" % _words(d)
	var need: Array = defs.get_def("processes", "cook_pottage").inputs
	if need.size() < 3:
		return "a pottage is %s" % [need]
	for s in need:
		if _have(d, String(s.item)) < int(s.qty):
			return "%d %s in the pack" % [_have(d, String(s.item)), s.item]
	pc.inventory = pc.inventory.filter(func(s): return String(s.item) != "carrot")   # (eaten raw)
	var fire: Dictionary = _structure(d, "campfire")
	fire["fuel"] = 0.02
	_put(d, _beside(d, Vector2i(int(fire.pos[0]), int(fire.pos[1]))))
	Sim.run(d, defs, 120)
	# another thing cooked isn't it
	Inventory.add(pc.inventory, "raw_fish", 1)
	var why := _cmd(d, {"type": "work", "process": "cook_fish", "repeat": false})
	Sim.run(d, defs, 1200)
	if why != "" or _have(d, "cooked_fish") + _have(d, "raw_fish") < 1 or _at(d) != "try:cooking":
		return "a fish cooked: %s, step %s" % [why, _at(d)]
	pc.action = null
	why = _cmd(d, {"type": "work", "process": "cook_pottage", "repeat": false})
	if why != "" or not _until(d, "try:cooking", 2.0) or _have(d, "pottage") < 1:
		return "the pottage: %s, %d in the pack" % [why, _have(d, "pottage")]
	return ""


## A work begun (`cmd`, already applied) isn't the step, nor is it a minute before it ends; its end is. "" or why not.
func _waits(d, step: String, hours: float) -> String:
	var pc = d.pc_entity()
	if pc.action == null:
		return "%s: nothing under way" % step
	var kind := String(pc.action.type)
	var end: int = d.time + int(hours * 3600)
	while d.time < end and not d.dreaming.seen.has(step):
		var rounds := int(pc.action.get("done", 0)) if pc.action != null else -1
		Dreaming.look(d, defs)   # (as the screen's banner looks)
		if d.dreaming.seen.has(step) and pc.action != null:
			return "%s is done with the %s still under way: %s" % [step, kind, pc.action]
		Sim.run(d, defs, 10)
		if d.dreaming.seen.has(step) and pc.action != null and String(pc.action.type) == kind and int(pc.action.get("done", 0)) <= rounds:
			return "%s is done with the %s still under way: %s" % [step, kind, pc.action]
	return "" if d.dreaming.seen.has(step) else "%s never done" % step


func every_step_waits_for_its_end() -> String:
	var d := _shore()
	var pc = d.pc_entity()
	# the walk: a few steps, and stopped
	var why := _cmd(d, {"type": "walk_to", "x": pc.pos.x + 6, "y": pc.pos.y})
	why = why if why != "" else _waits(d, "walk", 1.0)
	if why != "":
		return why
	var works := [["gather", "forage_berries"], ["draw", "draw_water"], ["thatch", "cut_thatch"], ["sling", "make_sling"], ["cook", "cook_meat"], ["hood", "sew_fur_hood"]]
	_campfire(d)
	var fire: Vector2i = pc.pos
	for x in works:
		_before(d, String(x[0]))
		Dreaming.look(d, defs)
		var sp: Array = Dreaming.spot(d, defs)
		if String(x[0]) == "cook":
			_put(d, fire)
			pc.inventory.append({"item": "raw_meat", "qty": 1, "spoil": 0.0})
			d.structures[-1]["fuel"] = 12.0
		elif not sp.is_empty():
			_put(d, _beside(d, sp[0]))
		why = _cmd(d, {"type": "work", "process": String(x[1]), "repeat": false})
		why = "%s: %s" % [x[0], why] if why != "" else _waits(d, String(x[0]), 4.0)
		if why != "":
			return why
	# the campfire, and one given up half way
	d = _shore()
	pc = d.pc_entity()
	why = _cmd(d, {"type": "place_plan", "structure": "campfire", "x": pc.pos.x + 1, "y": pc.pos.y})
	why += _cmd(d, {"type": "build"})
	why = why if why != "" else _waits(d, "campfire", 3.0)
	if why != "":
		return why
	_put(d, Vector2i(18, 18))
	var tobin = d.living_people().filter(func(e): return e.id != d.pc)[0]
	tobin.action = null
	tobin.pos = Vector2i(19, 18)
	why = _cmd(d, {"type": "ask", "of": tobin.id, "request": "chat"})
	why = why if why != "" else _waits(d, "talk", 2.0)
	if why != "":
		return why
	# a try of every skill
	var done := PackedStringArray()
	for sk in ["hunting", "construction", "cooking", "melee", "ranged", "medicine", "smithing", "calligraphy", "farming", "animal_handling", "oaksinging", "crafting"]:
		var r := _hunter() if sk == "hunting" else _real("", "" if sk in ["construction", "cooking"] else sk)
		var h := Dreaming.build(defs, r, UTC, "hearth")
		var hp = h.pc_entity()
		h.time = Clock.day(h.time) * Clock.DAY + 10 * Clock.HOUR
		_before(h, "try:" + sk)
		var sp: Array = Dreaming.spot(h, defs)
		if not sp.is_empty():
			_put(h, sp[0] if sk in ["hunting", "farming"] else _beside(h, sp[0]))
		if sk == "construction":
			_put(h, Vector2i(20, 16))
			why = _cmd(h, {"type": "place_plan", "structure": "standing_torch", "x": 21, "y": 16})
			why += _cmd(h, {"type": "build"})
		elif sk == "calligraphy":
			var C = Lazy.l("res://sim/systems/calligraphy.gd")
			why = _cmd(h, {"type": "write_plan", "plan": C.MAP_HERE})
		else:
			var pid: String = {"hunting": "set_snare", "cooking": "cook_pottage", "melee": "drill_melee", "ranged": "shoot_at_butts", "medicine": "make_woundwort_poultice",
					"smithing": "forge_knife", "farming": "sow_barley", "animal_handling": "milk_goat", "oaksinging": "sing_stump"}.get(sk, String(h.dreaming.craft))
			why = _cmd(h, {"type": "work", "process": pid, "repeat": false})
			if sk == "hunting" and why == "":   # given up half way
				Sim.run(h, defs, 10 * 60)
				hp.action = null
				Sim.run(h, defs, 120)
				Dreaming.look(h, defs)
				if h.dreaming.seen.has("try:hunting"):
					return "a snare given up half way is the step"
				why = _cmd(h, {"type": "work", "process": pid, "repeat": false})
		if why != "":
			return "trying %s: %s" % [sk, why]
		var t0: int = h.time
		why = _waits(h, "try:" + sk, 8.0)
		if why != "":
			return why
		done.append("%s %d" % [sk, (h.time - t0) / 60])
	print("  minutes to each try's end: " + ", ".join(done))
	return ""
