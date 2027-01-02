extends SceneTree
## 0.99 (npe_three_isles and the rest of the designer's 2026-12-22 asks): the three-night dream
## (sim/systems/dreaming.gd, sim/systems/vision.gd).
##   godot --headless --path game --script res://tools/check_dream099.gd [-- --only NAME]
## - three_isles_slept_between (npe_three_isles): three nights, a world each (the Shore, the Hearth,
##   the Vision's scenes), each ending in a night's sleep or the last scene; the second built from
##   the real character after the apprenticeship (its skill, its first use, its spells).
## - the_shore_teaches_needs (npe_teach_basics): walk, gather, eat, drink, a need's card, a
##   campfire, sleep, seen as they're done.
## - the_hearth_teaches_people (npe_teach_basics): a chat, a good turn (a favour or a gift), an
##   answer to someone who comes to ask, a lesson, what you live for (the first step of a path only).
## - every_skill_is_tried (npe_teach_basics): for a character apprenticed in each skill there is
##   (and the hollow art), the Hearth asks a try of every skill they know, the apprenticeship's
##   among them, each with its own plain prompt, and each try can be done there and is seen.
## - no_step_says_tap_wait (npe_wait_auto): no step's words tell the player to tap Wait; the
##   gathering step says the work starts by itself.
## - the_campfire_step_says_walk_up_and_work (npe_campfire_step): the words say to walk up to the
##   campfire placed, then Do, then Here; a plan laid out isn't the step, the fire built by working
##   on it is.
## - the_isles_folk_take_it_easy (npe_isle_pace): the isles' folk walk at half pace (the dreamer at
##   full), most of them are easygoing, and a walk of theirs takes twice as long in the dream.
## - a_lesson_is_short (npe_short_lesson): a lesson in the dream is done in about two game hours, or
##   four practice games, and the teacher lets the dreamer go then.
## - the_vision_shows_its_scenes (npe_showcase, npe_vision_scenes): the band putting out in two
##   longships; the wizard warding a friend and slinging firebolts, the pair seeing off a wolf pack;
##   a village's shield wall (Formations), archers behind, holding against a band of raiders;
##   an oaksinger singing a stump green; the explorer camped by a ruin (a tent, a lit fire, a dog
##   at heel). Each is watched only: the dreamer does nothing in it.
## - the_vision_villages_dressed (npe_vision_dress, 0.99.1): the weavers' sheep in a pen by the spinner,
##   the mercenaries walled with a watchtower and an armoury, the herders' animals in pens, and Vaelor
##   working the rite to tend the land.
## - the_vision_shows_every_village_kind (npe_vision_villages): a scene for every village kind the
##   data has, its folk of the kind's peoples doing the kind's own work, its buildings ones the game
##   has; nothing in any scene that the data lacks.
## - the_vision_villages_fleshed_out (vision_villages_flavour, 1.0): every village of the Vision (and
##   the raiders' and the traders' second villages) has three homes or more and its trade's buildings;
##   the smiths' a stone town on paved streets (Hearthfold), the traders' market village in the woods
##   (Ithevael), the hunters' a walled fort in the deep woods, shut but for its gates, with oak-grown
##   lamps, snares out, and an oaksinger singing a stump green (Isolation).
## - the_visions_run_longer (vision_scenes_more, 1.0): the raiders cross in two longships, land on the
##   far shore, and set its houses alight, and they catch; the traders paddle coracles down to the
##   market village, land, and trade at its stalls; the wizard's pair, the pack seen off, build a
##   campfire, feed it, and sit down to cook their meat. Each runs longer than a 0.99 scene.
## - the_vision_costs_nothing_outside (cost): no scene is saved; no scene is made at start-up (not
##   in Lazy.WARM); an ordinary world's run is the same as before the Vision's hook; a scene is
##   small, built in milliseconds, and a scene's minute is cheap.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Aims := preload("res://sim/systems/aims.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Vision := preload("res://sim/systems/vision.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-22T00:00:00Z"

var defs: Defs
var _real: World = null


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var names := ["three_isles_slept_between", "the_shore_teaches_needs", "the_hearth_teaches_people", "every_skill_is_tried",
			"no_step_says_tap_wait", "the_campfire_step_says_walk_up_and_work", "the_isles_folk_take_it_easy", "a_lesson_is_short",
			"the_vision_shows_its_scenes", "the_vision_shows_every_village_kind", "the_vision_villages_dressed", "the_vision_villages_fleshed_out", "the_visions_run_longer", "the_vision_costs_nothing_outside"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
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

func real() -> World:
	if _real == null:
		_real = World.new()
		_real.found(defs, 7, UTC, true, {"pc": {"name": "Ashlin", "colour": "#3a6ea5", "hair": "2:1", "skin": 3}})
		_real._defs = defs
	return _real


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _person(w: World, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


func _cmd(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## The real character as they'd be after an apprenticeship in `id`, the real world kept as it was:
## [the dream's second night built from them, the first use given]. Put back after.
func _apprenticed_hearth(id: String) -> Array:
	var r := real()
	var pc = r.pc_entity()
	var keep := {"skills": pc.skills.duplicate(), "spells": pc.spells.duplicate(), "modifiers": pc.modifiers.duplicate(true), "ai": pc.ai.duplicate(true),
			"events": r.events.size()}
	var why := Apprentice.take(r, defs, pc, id)
	var got := String(r.events[-1].get("data", {}).get("first", "")) if why == "" and r.events.size() > keep.events else ""
	var h = Dreaming.build(defs, r, UTC, "hearth") if why == "" else null
	pc.skills = keep.skills
	pc.spells = keep.spells
	pc.modifiers = keep.modifiers
	pc.ai = keep.ai
	r.events.resize(keep.events)
	return [h, got, why]


## A free walkable tile beside `at`.
func _beside(w: World, at: Vector2i) -> Vector2i:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var p: Vector2i = at + off
		if w.map.walkable(p) and w.structure_at(p) == null and not w.living_people().any(func(e): return e.pos == p):
			return p
	return at


func _structure(w: World, type: String):
	for s in w.structures:
		if String(s.type) == type:
			return s
	return null


func _put(w: World, e, at: Vector2i) -> void:
	e.action = null
	e.pos = at


# --- scenarios --------------------------------------------------------------------------------

func three_isles_slept_between() -> String:
	var r := real()
	var before := _form(r)
	var rng := r.rng.state
	var shore := Dreaming.build(defs, r, UTC, "shore")
	var hearth := Dreaming.build(defs, r, UTC, "hearth")
	if _form(r) != before or r.rng.state != rng:
		return "building the nights changed the real world"
	if shore.map_id != "dream_isle" or hearth.map_id != "dream_hearth" or shore == hearth:
		return "the nights' isles are %s and %s" % [shore.map_id, hearth.map_id]
	if Dreaming.night_of(shore) != "shore" or Dreaming.night_of(hearth) != "hearth":
		return "the nights are %s and %s" % [Dreaming.night_of(shore), Dreaming.night_of(hearth)]
	for w in [shore, hearth]:
		var steps := Dreaming.steps(w)
		if String(steps[-1].id) != "sleep":
			return "%s doesn't end in sleep: %s" % [Dreaming.night_of(w), steps[-1].id]
		for x in w.map.width:
			for y in [0, w.map.height - 1]:
				if w.map.walkable(Vector2i(x, y)):
					return "%s's shore is open at %d,%d" % [w.map_id, x, y]
	var ids := Vision.ids(defs)
	if ids.size() < Vision.LEAD.size() + 3:
		return "the Vision has %d scenes: %s" % [ids.size(), ids]
	# the second night is built from the character after the apprenticeship: its skill, its first use
	var got := _apprenticed_hearth("smithing")
	var h2 = got[0]
	if h2 == null:
		return "smithing apprenticeship: %s" % got[2]
	var hp = h2.pc_entity()
	if float(hp.skills.get("smithing", 0.0)) < Apprentice.LEVEL or String(hp.ai.get(Apprentice.KEY, "")) != "smithing":
		return "the second night's dreamer isn't apprenticed: %s %s" % [hp.skills, hp.ai.get(Apprentice.KEY)]
	if String(got[1]) != "" and not (hp.ai.get("recipes", []) as Array).has(String(got[1]).get_slice(":", 1)):
		return "the first use %s isn't known on the second night: %s" % [got[1], hp.ai.get("recipes", [])]
	var g3 := _apprenticed_hearth("magic")
	if g3[0] == null or (g3[0].pc_entity().spells as Array).is_empty():
		return "a magic apprentice's spell isn't known on the second night"
	# sleep marks the night's end
	var p = shore.pc_entity()
	for s in Dreaming.SHORE_STEPS:
		if String(s.id) != "sleep":
			Dreaming.mark(shore, String(s.id))
	shore.time = Clock.day(shore.time) * Clock.DAY + 21 * Clock.HOUR
	p.needs["rest"] = 60.0
	var why := _cmd(shore, {"type": "sleep"})
	if why != "" or not Dreaming.done(shore):
		return "a night's sleep didn't end the first night: %s %s" % [why, shore.dreaming.seen.keys()]
	print("  nights: shore %dx%d, hearth %dx%d; %d scenes: %s" % [shore.map.width, shore.map.height, hearth.map.width, hearth.map.height, ids.size(), ", ".join(ids)])
	return ""


func the_shore_teaches_needs() -> String:
	var d := Dreaming.build(defs, real(), UTC, "shore")
	# 0.99.1: where to wake, first; 1.6: check_dream160; 1.7: drinking first, three pelts, and the hood looked at (check_dream170)
	var want := ["wake", "walk", "gather", "eat", "drink", "draw", "need", "campfire", "thatch", "sling", "rabbit", "cook", "meal", "pelts", "hood", "worn", "village", "talk", "sleep"]
	var got := Dreaming.steps(d).map(func(s): return String(s.id))
	if got != want:
		return "the first night's steps are %s" % [got]
	Dreaming.mark(d, "wake")   # (its Got it)
	var pc = d.pc_entity()
	d.time = Clock.day(d.time) * Clock.DAY + 9 * Clock.HOUR
	var why := _cmd(d, {"type": "satisfy", "need": "food"})
	var woke: Vector2i = pc.pos
	pc.pos = Vector2i(22, 37)   # 1.6: beside the stream
	why += _cmd(d, {"type": "satisfy", "need": "water"})
	pc.pos = woke
	if why != "" or not d.dreaming.seen.has("eat") or not d.dreaming.seen.has("drink"):
		return "eat and drink: %s %s" % [why, d.dreaming.seen]
	why = _cmd(d, {"type": "walk_to", "x": pc.pos.x + 5, "y": pc.pos.y})
	Sim.run(d, defs, 30 * 60)
	if not d.dreaming.seen.has("walk"):
		return "the walk wasn't seen: %s" % why
	_put(d, pc, Vector2i(25, 12))
	why = _cmd(d, {"type": "work", "process": "forage_berries"})
	Sim.run(d, defs, Clock.HOUR)
	if not d.dreaming.seen.has("gather"):
		return "gathering wasn't seen: %s" % why
	if d.dreaming.seen.has("need"):
		return "a need's card was seen before it was opened"
	Dreaming.mark(d, "draw")   # (1.6: check_dream160's)
	Dreaming.mark(d, "need")   # (the screen marks it: main._open_need; ui_dream099_check opens the card)
	if Dreaming.current(d).id != "campfire":
		return "after the need the banner says %s" % Dreaming.current(d).id
	return ""


func the_hearth_teaches_people() -> String:
	var d := Dreaming.build(defs, real(), UTC, "hearth")
	var got := Dreaming.steps(d).map(func(s): return String(s.id))
	for id in ["kindness", "answer", "lesson", "aim"]:
		if not id in got:
			return "no %s step on the second night: %s" % [id, got]
	var pc = d.pc_entity()
	d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
	var brisa = _person(d, "Brisa")
	_put(d, brisa, pc.pos + Vector2i(1, 0))
	var why := _cmd(d, {"type": "ask", "of": brisa.id, "request": "chat"})
	_till(d, "talk", 2.0)   # 1.7 (npe_steps_wait): the chat had, not agreed
	if why != "" or not d.dreaming.seen.has("talk"):
		return "chat: %s %s" % [why, d.dreaming.seen]
	# a gift (the dreamer carries one to give)
	var gift := ""
	for s in pc.inventory:
		if Kindness.giftable(defs, String(s.item)):
			gift = String(s.item)
	if gift == "":
		return "the dreamer carries nothing to give: %s" % [pc.inventory]
	pc.action = null
	brisa.action = null
	_put(d, brisa, pc.pos + Vector2i(1, 0))
	why = _cmd(d, {"type": "gift", "of": brisa.id, "item": gift})
	if why != "" or not d.dreaming.seen.has("kindness"):
		return "gift %s: %s %s" % [gift, why, d.dreaming.seen]
	# someone comes over to ask
	if Dreaming.current(d).id != "answer":
		return "after the good turn the banner says %s" % Dreaming.current(d).id
	var asked := false
	for i in 180:
		Sim.run(d, defs, 60)
		if pc.ai.has("offer"):
			asked = true
			break
	if not asked:
		var a = d.entities.get(int(d.dreaming.get("asker", -1)))
		return "nobody came to ask in three hours (asker %s at %s, the dreamer at %s)" % [a.name if a != null else "none", a.pos if a != null else null, pc.pos]
	var o: Dictionary = pc.ai.offer
	if String(o.what) != "teach":
		return "the offer is %s" % [o]
	var words := Dreaming.words(d, defs, Dreaming.current(d))
	if not words.contains(d.entities[int(o.from)].name):
		return "the banner doesn't name who's asking: %s" % words
	why = _cmd(d, {"type": "answer", "accept": true})
	if why != "" or not d.dreaming.seen.has("answer"):
		return "answer: %s %s" % [why, d.dreaming.seen]
	if Dreaming.teacher_of(d) == null:
		return "nobody is teaching the dreamer after a yes"
	# what you live for: the first step of a path
	var opts: Array = Purpose.choices(d, defs, pc)
	if opts.is_empty():
		return "nothing to live for on offer"
	for gid in opts:
		if Aims.tier(defs, String(gid)) > 1:
			return "%s is past a path's first step" % gid
	why = _cmd(d, {"type": "set_goal", "goal": String(opts[0])})
	if why != "" or not d.dreaming.seen.has("aim"):
		return "set_goal %s: %s %s" % [opts[0], why, d.dreaming.seen]
	print("  asked by %s (%s); gave a %s; aims on offer: %d" % [d.entities[int(o.from)].name, o.skill, gift, opts.size()])
	return ""


## 1.7 (npe_steps_wait): a step is its act finished, so its act is run to its end.
func _till(d: World, step: String, hours: float) -> void:
	var end: int = d.time + int(hours * 3600)
	while d.time < end and not d.dreaming.seen.has(step):
		Sim.run(d, defs, 60)


## How each skill is tried on the Hearth: where to stand (beside a structure, or a tile) and the
## command. (The prompts in Dreaming.TRY_WORDS send the player to the same places.)
func _try(d: World, sk: String) -> String:
	var pc = d.pc_entity()
	pc.action = null
	var st := func(type: String) -> Vector2i:
		var s = _structure(d, type)
		return _beside(d, Vector2i(int(s.pos[0]), int(s.pos[1]))) if s != null else pc.pos
	match sk:
		"cooking":
			_put(d, pc, st.call("campfire"))
			return _cmd(d, {"type": "work", "process": "cook_pottage"})   # 1.7 (npe_pottage)
		"construction":
			_put(d, pc, Vector2i(20, 16))
			var why := _cmd(d, {"type": "place_plan", "structure": "standing_torch", "x": 21, "y": 16})
			return why if why != "" else _cmd(d, {"type": "build"})
		"crafting":
			return _cmd(d, {"type": "work", "process": String(d.dreaming.craft)})
		"hunting":
			_put(d, pc, Vector2i(9, 10))
			return _cmd(d, {"type": "work", "process": "set_snare"})
		"melee":
			_put(d, pc, st.call("training_yard"))
			return _cmd(d, {"type": "work", "process": "drill_melee"})
		"ranged":
			_put(d, pc, st.call("archery_butts"))
			return _cmd(d, {"type": "work", "process": "shoot_at_butts"})
		"social":
			var o = _person(d, "Lark")
			_put(d, o, pc.pos + Vector2i(1, 0))
			return _cmd(d, {"type": "ask", "of": o.id, "request": "chat"})
		"medicine":
			_put(d, pc, st.call("campfire"))
			return _cmd(d, {"type": "work", "process": "make_woundwort_poultice"})
		"magic", "dark_art":
			var sp := ""
			for s in pc.spells:
				var sd: Dictionary = defs.get_def("spells", String(s))
				if sd.has("cast_cost") and String(sd.get("kind", "")) != "art":
					sp = String(s)
			var cmd := {"type": "cast", "spell": sp}
			if sk == "dark_art":
				var o = _person(d, "Corran")
				_put(d, o, pc.pos + Vector2i(1, 0))
				o.action = null
				cmd["from"] = o.id
			return _cmd(d, cmd)
		"smithing":
			_put(d, pc, st.call("forge"))
			return _cmd(d, {"type": "work", "process": "forge_knife"})
		"calligraphy":
			var Calligraphy = Lazy.l("res://sim/systems/calligraphy.gd")
			var can: Array = Calligraphy.writable(d, defs, pc)
			return _cmd(d, {"type": "write_plan", "plan": String(can[0]) if not can.is_empty() else Calligraphy.MAP_HERE})
		"farming":
			var f = _structure(d, "field")
			_put(d, pc, Vector2i(int(f.pos[0]), int(f.pos[1])))
			return _cmd(d, {"type": "work", "process": "sow_barley"})
		"animal_handling":
			for id in d.entity_ids():
				var a = d.entities[id]
				if a.kind == "animal" and String(a.animal) == "goat":
					_put(d, pc, _beside(d, a.pos))
					a.action = null
			for pid in ["milk_goat", "care_goat"]:
				var why := _cmd(d, {"type": "work", "process": pid})
				if why == "":
					return ""
			return _cmd(d, {"type": "work", "process": "milk_goat"})
		"oaksinging":
			_put(d, pc, Vector2i(9, 9))
			return _cmd(d, {"type": "work", "process": "sing_stump"})
	return "no way to try %s" % sk


func every_skill_is_tried() -> String:
	var r := real()
	var ids: Array = Apprentice.choices(defs, r.pc_entity())
	var lines := PackedStringArray()
	for id in ids:
		var got := _apprenticed_hearth(String(id))
		var d = got[0]
		if d == null:
			return "%s: %s" % [id, got[2]]
		var tries: Array = d.dreaming.get("tries", [])
		var want := String(id)
		if not want in tries:
			return "apprenticed in %s, the Hearth tries %s" % [id, tries]
		for sk in tries:
			if not Dreaming.TRY_WORDS.has(String(sk)):
				return "%s has no prompt of its own" % sk
			var s := {"id": "try:" + String(sk), "skill": String(sk)}
			var w := Dreaming.words(d, defs, s)
			if w == "" or w.contains("%"):
				return "%s's prompt reads %s" % [sk, w]
		d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
		var why := _try(d, want)
		if why != "":
			return "apprenticed in %s, trying it: %s" % [id, why]
		_till(d, "try:" + want, 8.0)
		if not d.dreaming.seen.has("try:" + want):
			var pc = d.pc_entity()
			return "trying %s wasn't seen (%s at %s, %.4f against %.4f)" % [want, pc.action, pc.pos, float(pc.skills.get(want, 0.0)), float(d.dreaming.skills.get(want, 0.0))]
		lines.append(want)
	# the skills every character comes with, tried too
	var d0 := Dreaming.build(defs, r, UTC, "hearth")
	for sk in d0.dreaming.tries:
		d0.time = Clock.day(d0.time) * Clock.DAY + 10 * Clock.HOUR
		var why := _try(d0, String(sk))
		if why != "":
			return "trying %s: %s" % [sk, why]
		_till(d0, "try:" + String(sk), 8.0)
		if not d0.dreaming.seen.has("try:" + String(sk)):
			return "trying %s wasn't seen" % sk
	print("  tried on the Hearth, apprenticed in each: %s; and what every character starts with: %s" % [", ".join(lines), ", ".join(d0.dreaming.tries)])
	return ""


func no_step_says_tap_wait() -> String:
	for night in ["shore", "hearth"]:
		var d := Dreaming.build(defs, real(), UTC, night)
		for s in Dreaming.steps(d):
			var w := Dreaming.words(d, defs, s)
			if w.contains("Wait"):
				return "%s's %s step says: %s" % [night, s.id, w]
	for sk in Dreaming.TRY_WORDS:
		if String(Dreaming.TRY_WORDS[sk]).contains("Wait"):
			return "the %s try says Wait" % sk
	var gather := String(Dreaming.SHORE_STEPS.filter(func(s): return s.id == "gather")[0].words)
	if not gather.contains("starts by itself"):
		return "the gathering step doesn't say the work starts by itself: %s" % gather
	return ""


func the_campfire_step_says_walk_up_and_work() -> String:
	var step: Dictionary = Dreaming.SHORE_STEPS.filter(func(s): return s.id == "campfire")[0]
	var w := String(step.words)
	for bit in ["Build", "Campfire", "walk up to it", "Here", "work on it"]:
		if not w.contains(bit):
			return "the campfire step doesn't say '%s': %s" % [bit, w]
	var d := Dreaming.build(defs, real(), UTC, "shore")
	var pc = d.pc_entity()
	d.time = Clock.day(d.time) * Clock.DAY + 9 * Clock.HOUR
	_put(d, pc, Vector2i(18, 16))
	var why := _cmd(d, {"type": "place_plan", "structure": "campfire", "x": 21, "y": 16})
	if why != "":
		return "place: " + why
	Sim.run(d, defs, 20 * 60)
	if d.dreaming.seen.has("campfire"):
		return "laying the plan out counted as the campfire"
	_put(d, pc, Vector2i(20, 16))   # walked up to it
	why = _cmd(d, {"type": "build"})
	if why != "":
		return "working on it: " + why
	Sim.run(d, defs, 2 * Clock.HOUR)
	if not d.dreaming.seen.has("campfire"):
		return "the campfire built wasn't seen (plans %s)" % [d.plans]
	return ""


func the_isles_folk_take_it_easy() -> String:
	for night in ["shore", "hearth"]:
		var d := Dreaming.build(defs, real(), UTC, night)
		var pc = d.pc_entity()
		var folk := d.living_people().filter(func(e): return e.id != d.pc)
		var easy := folk.filter(func(e): return (e.ai.get("traits", []) as Array).has("lazy")).size()
		if easy * 2 < folk.size():
			return "%s: %d of %d folk are easygoing" % [night, easy, folk.size()]
		var f = folk[0]
		var at: Vector2i = f.pos
		var dm := Peoples.walk_mult(d, defs, f, at + Vector2i(1, 0))
		var pm := Peoples.walk_mult(d, defs, pc, pc.pos + Vector2i(1, 0))
		var was: Dictionary = d.dreaming
		d.dreaming = {}
		var plain := Peoples.walk_mult(d, defs, f, at + Vector2i(1, 0))
		d.dreaming = was
		if not is_equal_approx(dm, plain * Dreaming.FOLK_PACE) or not is_equal_approx(pm, Peoples.walk_mult(World.new(), defs, pc, pc.pos + Vector2i(1, 0))):
			return "%s: folk walk x%.2f (x%.2f awake), the dreamer x%.2f" % [night, dm, plain, pm]
	# measured: a walk of ten tiles, in the dream and with the dream's pace taken off
	var minutes := []
	for slow in [true, false]:
		var d := Dreaming.build(defs, real(), UTC, "hearth")
		d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
		var o = _person(d, "Wenna")
		_put(d, o, Vector2i(3, 13))
		o.ai["next_think"] = d.time + Clock.DAY
		var why := _cmd(d, {"type": "walk_to", "x": 13, "y": 13, "who": o.id})
		if why != "":
			return "walk: " + why
		var t := 0
		var was: Dictionary = d.dreaming.duplicate(true)
		if not slow:
			d.dreaming = {}
		while o.pos.x < 13 and t < 120:
			Sim.run(d, defs, 60)
			t += 1
		d.dreaming = was
		minutes.append(t)
	if int(minutes[0]) < int(minutes[1]) * 3 / 2:
		return "ten tiles took %d minutes in the dream and %d without its pace" % minutes
	print("  ten tiles: %d minutes on the isle, %d at an ordinary pace" % minutes)
	return ""


func a_lesson_is_short() -> String:
	for by in ["time", "games"]:
		var d := Dreaming.build(defs, real(), UTC, "hearth")
		var pc = d.pc_entity()
		d.time = Clock.day(d.time) * Clock.DAY + 10 * Clock.HOUR
		Dreaming.mark(d, "talk")
		Dreaming.mark(d, "kindness")
		var asked := false
		for i in 180:
			Sim.run(d, defs, 60)
			if pc.ai.has("offer"):
				asked = true
				break
		if not asked:
			return "%s: nobody came to ask" % by
		var why := _cmd(d, {"type": "answer", "accept": true})
		if why != "":
			return "answer: " + why
		var t = Dreaming.teacher_of(d)
		var start := d.time
		if by == "games":
			# beside the teacher, four practice rounds (Sim.practise, as the screen's game does)
			for i in Dreaming.LESSON_ROUNDS:
				for k in 40:
					if t.action != null and String(t.action.get("type", "")) == "teach":
						break
					Sim.run(d, defs, 60)
				pc.action = null
				pc.pos = _beside(d, t.pos)
				why = _cmd(d, {"type": "practise", "score": 0.8})
				if why != "" and i == 0:
					return "practise: %s (the teacher %s at %s, the dreamer at %s)" % [why, t.action, t.pos, pc.pos]
			if d.dreaming.seen.has("lesson"):
				return "the lesson was over as the last game was scored"   # 1.7 (npe_steps_wait): its half hour passes first, as on the screen
			_till(d, "lesson", 0.6)
		else:
			var mins := 0
			while not d.dreaming.seen.has("lesson") and mins < 6 * 60:
				Sim.run(d, defs, 60)
				mins += 1
		if not d.dreaming.seen.has("lesson"):
			return "%s: the lesson wasn't over in %d game minutes (rounds %s, minutes %s)" % [by, (d.time - start) / 60, d.dreaming.lesson.get("rounds"), d.dreaming.lesson.get("min")]
		var took: int = (d.time - start) / 60
		if by == "time" and took > Dreaming.LESSON_MINUTES + 90:
			return "the lesson took %d game minutes" % took
		var cc = t.ai.get("commit")
		if cc is Dictionary and String(cc.get("kind", "")) == "teach" and int(cc.get("left", 0)) > 0 and int(cc.get("until", 0)) > d.time:
			return "%s: the teacher hasn't let the dreamer go: %s" % [by, cc]
		Sim.run(d, defs, 10 * 60)
		if t.action != null and String(t.action.get("type", "")) == "teach" and int(t.action.get("student", -1)) == d.pc:
			return "%s: still teaching after the lesson's end" % by
		print("  a lesson by %s: over in %d game minutes (rounds %d, minutes taught %d)" % [by, took, int(d.dreaming.lesson.get("rounds", 0)), int(d.dreaming.lesson.get("min", 0))])
	return ""


func _run_scene(sc: Dictionary) -> void:   # (1.0: as the screen runs it: Vision.advance, a fight's after-beat too)
	var w = sc.world
	var t0: int = w.time
	while w.time < Vision.end_of(sc, t0):
		Vision.advance(defs, sc, 60)


func _events(w, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _ships(w) -> int:
	return w.structures.filter(func(s): return String(s.type) == "longship").size()


func the_vision_shows_its_scenes() -> String:
	var r := real()
	for id in Vision.LEAD:
		if not id in Vision.ids(defs):
			return "the %s scene is missing (the data lacks its pieces?)" % id
	var lines := PackedStringArray()
	# the band puts out in two longships
	var sc := Vision.build(defs, r, "longships", UTC)
	var w = sc.world
	var helms := []
	var start := {}
	for fid in sc.focus:
		start[fid] = w.entities[fid].pos
	_run_scene(sc)
	var boats := _events(w, "boarded_raft").size()
	var aboard := _events(w, "came_aboard").size()
	var out := 0
	for fid in sc.focus:
		out = maxi(out, w.entities[fid].pos.y - start[fid].y)
	# 1.7 (npe_vision_fire_soon): one of the two has crossed already as the scene opens; the other is seen to put out
	if boats < 1 or aboard < 2 or _ships(w) < 2 or out < 6:
		return "longships: %d boarded, %d came aboard, %d tiles out" % [boats, aboard, out]
	for ev in _events(w, "boarded_raft"):   # (1.0: they land after, so the helms are those who boarded)
		if not int(ev.who[0]) in helms:
			helms.append(int(ev.who[0]))
	if helms.size() != 1:
		return "longships: %d at a helm" % helms.size()
	lines.append("longships: one ashore, one put out with %d crew, %d tiles out to sea" % [aboard, out])
	# the wizard and the friend against the wolves
	sc = Vision.build(defs, r, "wizard", UTC)
	w = sc.world
	if w.arena.is_empty() or String(w.arena.foe) != "wolves":
		return "wizard: not an Arena bout against wolves: %s" % [w.arena]
	var wiz = w.pc_entity()
	var friend = null
	for fid in w.arena.sides.you:
		if int(fid) != w.pc:
			friend = w.entities[int(fid)]
	var wolves: Array = w.arena.sides.foe
	var t := 0
	while t < 60 and Lazy.l("res://sim/systems/arena.gd").over(w, defs) == "":
		Sim.run(w, defs, 60)
		t += 1
	var wards := _events(w, "cast").filter(func(ev): return String(ev.get("data", {}).get("spell", "")) == "ward" and int(ev.who[0]) == wiz.id)
	var bolts := _events(w, "cast").filter(func(ev): return String(ev.get("data", {}).get("spell", "")) == "firebolt" and int(ev.who[0]) == wiz.id)
	var warded_friend: bool = wards.any(func(ev): return (ev.who as Array).has(friend.id) or int(ev.get("data", {}).get("target", -1)) == friend.id) or friend.ai.has("ward")
	var beaten := 0
	for fid in wolves:
		var a = w.entities.get(int(fid))
		if a == null or not a.alive or a.ai.has("leaving") or not a.hostile:
			beaten += 1
	if wards.is_empty() or bolts.is_empty() or not warded_friend:
		return "wizard: %d wards (on the friend: %s), %d bolts" % [wards.size(), warded_friend, bolts.size()]
	if not wiz.alive or not friend.alive or beaten < wolves.size():
		return "wizard: the wizard %s, the friend %s, %d of %d wolves seen off (%s)" % [wiz.alive, friend.alive, beaten, wolves.size(), Lazy.l("res://sim/systems/arena.gd").over(w, defs)]
	lines.append("wizard: %d wards, %d firebolts, %d wolves seen off in %d minutes" % [wards.size(), bolts.size(), wolves.size(), t])
	# a shield wall against a band
	sc = Vision.build(defs, r, "shieldwall", UTC)
	w = sc.world
	if w.arena.is_empty() or String(w.arena.foe) != "band":
		return "shieldwall: not an Arena bout against a band: %s" % [w.arena]
	var lead = w.pc_entity()
	if String(lead.ai.get("formation", "")) != "shield_wall":
		return "shieldwall: the leader's formation is %s" % lead.ai.get("formation", "")
	var ours: Array = w.arena.sides.you
	var shooters := 0
	for fid in ours:
		if String(w.entities[int(fid)].stance.get("method", "")) == "ranged":
			shooters += 1
	t = 0
	while t < 60 and Lazy.l("res://sim/systems/arena.gd").over(w, defs) == "":
		Sim.run(w, defs, 60)
		t += 1
	var held := _events(w, "holds_line").size()
	var won: String = Lazy.l("res://sim/systems/arena.gd").over(w, defs)
	if ours.size() < 5 or shooters < 2 or held == 0 or not won in ["won", "they_yielded"]:
		return "shieldwall: %d of ours (%d shooting), the line held %d times, %s after %d minutes" % [ours.size(), shooters, held, won, t]
	var standing := 0
	for fid in ours:
		if w.entities[int(fid)].alive:
			standing += 1
	lines.append("shieldwall: %d in the wall (%d archers) held the line against %d raiders, won in %d minutes, %d standing" % [ours.size(), shooters, (w.arena.sides.foe as Array).size(), t, standing])
	# the oaksinger
	sc = Vision.build(defs, r, "oaksong", UTC)
	w = sc.world
	_run_scene(sc)
	if _events(w, "sang_stump").is_empty():
		return "oaksong: no stump sung (%s)" % [w.events.map(func(ev): return ev.kind)]
	lines.append("oaksong: a stump sung green")
	# the explorer
	sc = Vision.build(defs, r, "explorer", UTC)
	w = sc.world
	var fenna = w.entities[int(sc.focus[0])]
	var near := func(type: String) -> bool:
		var s = _structure(w, type)
		return s != null and maxi(absi(int(s.pos[0]) - fenna.pos.x), absi(int(s.pos[1]) - fenna.pos.y)) <= 5
	var dog = null
	for b in w.bonds:
		if String(b.type) == "companion" and int(b.b) == fenna.id:
			dog = w.entities.get(int(b.a))
	if not near.call("tent") or not near.call("campfire") or not near.call("ruin") or dog == null or String(dog.animal) != "dog":
		return "explorer: tent %s, fire %s, ruin %s, dog %s" % [near.call("tent"), near.call("campfire"), near.call("ruin"), dog]
	var fire = _structure(w, "campfire")
	if float(fire.get("fuel", 0.0)) <= 0.0:
		return "explorer: the fire isn't lit"
	_run_scene(sc)
	if maxi(absi(dog.pos.x - fenna.pos.x), absi(dog.pos.y - fenna.pos.y)) > 3:
		return "explorer: the dog wandered off: %s, the explorer %s" % [dog.pos, fenna.pos]
	lines.append("explorer: tent, lit fire, ruin, and a dog at heel (%s, %s)" % [dog.pos, fenna.pos])
	# watched only: the dreamer does nothing in any of them
	for id in Vision.LEAD:
		var s2 := Vision.build(defs, r, id, UTC)
		_run_scene(s2)
		var w2 = s2.world
		if not s2.has("fight"):   # (in a bout the player's copy is one of the fighters)
			for ev in w2.events:
				if (ev.who as Array).size() > 0 and int(ev.who[0]) == w2.pc and String(ev.kind) in ["made", "chatted", "cast", "built", "attacked"]:
					return "%s: the dreamer %s" % [id, ev.kind]
		if Vision.caption(id) == "":
			return "%s has no words" % id
	print("  " + "\n  ".join(lines))
	return ""


func the_vision_villages_dressed() -> String:
	var r := real()
	var got := {}
	for id in ["weavers", "guards", "herders", "wisefolk"]:
		var sc: Dictionary = Vision.build(defs, r, id, UTC)
		if sc.is_empty():
			return "no %s scene" % id
		var w = sc.world
		var kinds := {}
		for eid in w.entity_ids():
			var e = w.entities[eid]
			if e.kind == "animal":
				kinds[e.animal] = int(kinds.get(e.animal, 0)) + 1
		var types := {}
		for st in w.structures:
			types[String(st.type)] = int(types.get(String(st.type), 0)) + 1
		got[id] = {"animals": kinds, "types": types, "w": w}
	if int(got.weavers.animals.get("sheep", 0)) < 4 or int(got.weavers.types.get("pen", 0)) < 1:
		return "the weavers have %s and %s" % [got.weavers.animals, got.weavers.types]
	var g: Dictionary = got.guards.types
	if int(g.get("watchtower", 0)) < 1 or int(g.get("armoury", 0)) < 1 or int(g.get("palisade", 0)) + int(g.get("palisade_ns", 0)) < 6:
		return "the mercenaries' village has %s" % [g]
	if not Vision.caption("guards").begins_with("A village of mercenaries"):
		return "the guards' caption: %s" % Vision.caption("guards")
	if int(got.herders.types.get("pen", 0)) < 3:
		return "the herders have %s" % [got.herders.types]
	var sc4: Dictionary = Vision.build(defs, r, "wisefolk", UTC)
	var w4 = sc4.world
	var tending := false
	for k in 30:
		Sim.run(w4, defs, 60)
		for eid in w4.entity_ids():
			var e = w4.entities[eid]
			if e.kind == "person" and e.name == "Vaelor" and e.action != null and String(e.action.get("spell", "")) == "tend_land":
				tending = true
	if not tending:
		return "Vaelor never tended the land"
	return ""


## 1.0: a scene's village `place` ("homestead", or "other": its second): the buildings touching its
## area grown by `grow`, by type, and how many of them are homes.
func _village(w, place: String, grow := 8) -> Dictionary:
	var area := Rect2i()
	for mp in w.map.places:
		if String(mp.id) == place:
			var a = mp.area
			area = (a if a is Rect2i else Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))).grow(grow)
	var types := {}
	var homes := 0
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		var fp: Array = d.get("footprint", [1, 1])
		if not area.intersects(Rect2i(int(st.pos[0]), int(st.pos[1]), int(fp[0]), int(fp[1]))):
			continue
		types[String(st.type)] = int(types.get(String(st.type), 0)) + 1
		if int(d.get("capacity", 0)) > 0:
			homes += 1
	return {"types": types, "homes": homes, "area": area}


## Whether the tiles of `walls` shut `from` in: nothing reached from it, stepping four ways round the
## walls, gets to the map's edge.
func _shut_in(w, from: Vector2i, walls: Dictionary) -> bool:
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if p.x == 0 or p.y == 0 or p.x == w.map.width - 1 or p.y == w.map.height - 1:
			return false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if not seen.has(q) and not walls.has(q):
				seen[q] = true
				todo.append(q)
	return true


func the_vision_villages_fleshed_out() -> String:
	var r := real()
	# each village's own trade, in buildings the game has (and three homes or more: past two huts)
	var want := {
		"traders": {"market_stall": 1, "storehouse": 1, "coracle": 2},
		"hunters": {"wooden_gate": 2, "glow_lantern": 2, "archery_butts": 1, "drying_rack": 2, "snare_trap": 2},
		"smiths": {"stone_house": 3, "stone_storehouse": 1, "forge": 1, "quarry": 1, "well": 1},
		"farmers": {"field": 3, "pen": 1, "well": 1, "granary": 1},
		"weavers": {"loom": 2, "pen": 1},
		"guards": {"training_yard": 1, "armoury": 1, "watchtower": 1},
		"healers": {"infirmary": 1, "campfire": 1, "well": 1},
		"fishers": {"drying_rack": 2, "smokehouse": 1, "coracle": 1},
		"herders": {"pen": 3, "granary": 1},
		"wisefolk": {"shrine": 1, "glow_lantern": 2},
	}
	var lines := PackedStringArray()
	for id in Vision.ids(defs):
		if id in Vision.LEAD and id != "longships":
			continue
		var sc := Vision.build(defs, r, id, UTC)
		var w = sc.world
		var places := ["homestead"]
		if Vision.OTHER_PLACES.has(id):
			places.append("other")
		for place in places:
			var v := _village(w, place)
			if int(v.homes) < 3:
				return "%s (%s): %d homes %s" % [id, place, v.homes, v.types]
			var need: Dictionary = want.get(id, {}) if place == "homestead" else {}
			if id == "traders" and place == "other":
				need = {"market_stall": 2}
			for t in need:
				if int(v.types.get(t, 0)) < int(need[t]):
					return "%s (%s): %d %s, wanted %d (%s)" % [id, place, int(v.types.get(t, 0)), t, int(need[t]), v.types]
			lines.append("%s%s: %d homes, %s" % [id, "" if place == "homestead" else " (its second village)", v.homes, v.types])
		if id == "smiths":   # Hearthfold: a stone town, not huts, on paved streets (1.1, vision8_stone: laid stone paths)
			var v2 := _village(w, "homestead")
			var paved := 0
			for i in w.paths:
				if String(w.paths[i]) == "stone_path":
					paved += 1
			if int(v2.types.get("hut", 0)) > 0 or paved < 20:
				return "smiths: %d huts, %d paved tiles" % [int(v2.types.get("hut", 0)), paved]
		if id == "traders":   # Ithevael: the market village in the woods
			var a: Rect2i = _village(w, "other", 4).area
			var trees := 0
			var all := 0
			for y in range(a.position.y, a.end.y):
				for x in range(a.position.x, a.end.x):
					var p := Vector2i(x, y)
					if w.map.in_bounds(p):
						all += 1
						if (defs.get_def("terrain", w.map.terrain_at(p)).get("tags", []) as Array).has("forest"):
							trees += 1
			if trees * 4 < all:
				return "traders: the market village has %d trees in %d tiles about it" % [trees, all]
		if id == "hunters":   # Isolation: a fort in the deep woods, shut but for its gates; an oaksinger at work
			var walls := {}
			var gates := {}
			for st in w.structures:
				var d: Dictionary = defs.get_def("structures", String(st.type))
				if String(st.type) in ["palisade", "palisade_ns", "wooden_gate"]:
					var fp: Array = d.footprint
					for dy in int(fp[1]):
						for dx in int(fp[0]):
							walls[Vector2i(int(st.pos[0]) + dx, int(st.pos[1]) + dy)] = true
					if String(st.type) == "wooden_gate":
						gates[Vector2i(int(st.pos[0]), int(st.pos[1]))] = true
			var cf: Array = _structure(w, "campfire").pos
			var inside := Vector2i(int(cf[0]), int(cf[1]) + 1)
			if not _shut_in(w, inside, walls):
				return "hunters: the fort's wall has a gap"
			var open := walls.duplicate()
			for g in gates:
				open.erase(g)
			if _shut_in(w, inside, open):
				return "hunters: no gate leads out"
			var a2: Rect2i = _village(w, "homestead", 10).area
			var trees2 := 0
			for y in w.map.height:
				for x in w.map.width:
					if not a2.has_point(Vector2i(x, y)) and w.map.terrain_at(Vector2i(x, y)) in ["forest", "berry_thicket"]:
						trees2 += 1
			if trees2 * 2 < w.map.width * w.map.height - a2.get_area():
				return "hunters: not in the deep woods (%d trees outside the fort)" % trees2
			_run_scene(sc)
			if _events(w, "sang_stump").is_empty():
				return "hunters: nobody sang the stump green"
			lines.append("hunters: walled (%d wall tiles), %d gates, a stump sung green" % [walls.size(), gates.size()])
	print("  " + "\n  ".join(lines))
	return ""


func the_visions_run_longer() -> String:
	var r := real()
	var lines := PackedStringArray()
	# the raiders: across, ashore, and the far village set burning
	var sc := Vision.build(defs, r, "longships", UTC)
	var w = sc.world
	var far: Rect2i = _village(w, "other", 0).area
	_run_scene(sc)
	if int(sc.minutes) <= Vision.MINUTES:
		return "longships: still %d minutes" % sc.minutes
	if _events(w, "boarded_raft").size() < 1 or _events(w, "came_aboard").size() < 2 or _ships(w) < 2:
		return "longships: %d boarded, %d came aboard" % [_events(w, "boarded_raft").size(), _events(w, "came_aboard").size()]
	for fid in sc.focus:
		var e = w.entities[int(fid)]
		if e.ai.has("raft") or e.ai.has("crew") or e.pos.y < far.position.y - 3:
			return "longships: %s isn't ashore on the far side (%s; the village from row %d)" % [e.name, e.pos, far.position.y]
	var lit := _events(w, "set_alight").filter(func(ev): return String(ev.data.get("place", "")) == "other")
	var caught := _events(w, "fire_caught").filter(func(ev): return String(ev.data.get("place", "")) == "other")
	var burning: Array = w.structures.filter(func(s): return s.has("fire"))
	if lit.size() < 3 or caught.is_empty() or burning.size() < 3:
		return "longships: %d set alight, %d caught, %d burning" % [lit.size(), caught.size(), burning.size()]
	lines.append("raiders: 2 longships across, all 6 ashore, %d houses set alight, %d caught, in %d minutes" % [lit.size(), caught.size(), sc.minutes])
	# the traders: coracles down to the market village, landed, trading at its stalls
	sc = Vision.build(defs, r, "traders", UTC)
	w = sc.world
	var mkt: Rect2i = _village(w, "other", 3).area
	_run_scene(sc)
	if int(sc.minutes) <= Vision.MINUTES:
		return "traders: still %d minutes" % sc.minutes
	var landed := _events(w, "left_raft").filter(func(ev): return mkt.has_point(Vector2i(int(ev.data.x), int(ev.data.y))))
	if _events(w, "boarded_raft").size() < 2 or landed.size() < 2:
		return "traders: %d boarded, %d landed at the market village" % [_events(w, "boarded_raft").size(), landed.size()]
	var stalls: Array = w.structures.filter(func(s): return String(s.type) == "market_stall" and mkt.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))
	var at_stall := 0
	for ev in _events(w, "traded"):
		var keeper = w.entities.get(int(ev.who[1]))
		if keeper == null or Places.home_id(w, keeper) != "other":
			continue
		for s in stalls:
			if maxi(absi(keeper.pos.x - int(s.pos[0])), absi(keeper.pos.y - int(s.pos[1]))) <= 2:
				at_stall += 1
				break
	if at_stall < 2:
		return "traders: %d trades at the market's stalls (%d traded in all)" % [at_stall, _events(w, "traded").size()]
	lines.append("traders: 2 coracles landed at the market village, %d trades at its stalls" % at_stall)
	# the wolf hunters: the fight won, a campfire built and fed, sitting down to cook
	sc = Vision.build(defs, r, "wizard", UTC)
	w = sc.world
	_run_scene(sc)
	if not sc.has("over_at") or Lazy.l("res://sim/systems/arena.gd").over(w, defs) != "won":
		return "wizard: the fight wasn't won (%s)" % Lazy.l("res://sim/systems/arena.gd").over(w, defs)
	var after := func(ev): return int(ev.t) >= int(sc.over_at)
	var built := _events(w, "built").filter(after).filter(func(ev): return String(ev.data.get("type", "")) == "campfire")
	var fed := _events(w, "fed_fire").filter(after).filter(func(ev): return bool(ev.data.get("lit", false)))
	var cooked := _events(w, "made").filter(after).filter(func(ev): return String(ev.data.get("process", "")) == "cook_meat")
	var sat := 0
	var fire = _structure(w, "campfire")
	for fid in w.arena.sides.you:
		var e = w.entities[int(fid)]
		if e.alive and e.ai.has(Vision.SIT) and fire != null and maxi(absi(e.pos.x - int(fire.pos[0])), absi(e.pos.y - int(fire.pos[1]))) <= 1:
			sat += 1
	var laid: bool = sc.has("fire_at")   # 1.3 (vision_wizard_camp): the camp's own fire, laid before the fight, lit after it
	if (built.is_empty() and not laid) or fed.is_empty() or cooked.is_empty() or sat < 2:
		return "wizard: campfire built %d (laid %s), fed %d, meat cooked %d, %d sitting by it" % [built.size(), laid, fed.size(), cooked.size(), sat]
	lines.append("wizard: the pack seen off, then a campfire %s and fed, both sat by it, %d rounds of meat cooked" % ["laid at the camp" if laid else "built", cooked.size()])
	print("  " + "\n  ".join(lines))
	return ""


func the_vision_shows_every_village_kind() -> String:
	var r := real()
	var ids := Vision.ids(defs)
	var lines := PackedStringArray()
	for k in Vision._kinds(defs):
		var kid := String(k.id)
		if not kid in ids:
			return "no scene for the %s" % kid
		var sc := Vision.build(defs, r, kid, UTC)
		var w = sc.world
		for s in w.structures:
			if not defs.has("structures", String(s.type)):
				return "%s: a %s, which the game doesn't have" % [kid, s.type]
		var builds: Array = (k.get("build", []) as Array) + ["hut", "campfire", "storehouse", "market_stall", "coracle", "loom", "shrine", "archery_butts", "quarry", "forge", "drying_rack", "pen", "field", "training_yard"]
		var peoples: Dictionary = k.get("peoples", {})
		for fid in sc.focus:
			var e = w.entities[int(fid)]
			if e.kind == "person" and not peoples.has(String(e.people)):
				return "%s: %s is a %s, not of the kind's peoples %s" % [kid, e.name, e.people, peoples.keys()]
		_run_scene(sc)
		var skills: Dictionary = k.get("skills", {})
		var did := {}
		for ev in w.events:
			if (ev.who as Array).is_empty() or int(ev.who[0]) == w.pc:
				continue
			match String(ev.kind):
				"made", "tended", "sowed":
					var pid := String(ev.get("data", {}).get("process", ""))
					var sk := String(defs.get_def("processes", pid).get("skill", "")) if pid != "" else "farming"
					did[sk] = int(did.get(sk, 0)) + 1
				"cast":
					did["magic"] = int(did.get("magic", 0)) + 1
				"boarded_raft":
					did["social"] = int(did.get("social", 0)) + 1   # (the traders' coracles: off to trade)
		for e in w.living_people():
			if e.id != w.pc and e.action != null and String(e.action.get("type", "")) == "work":
				var sk2 := String(defs.get_def("processes", String(e.action.process)).get("skill", ""))
				did[sk2] = int(did.get(sk2, 0)) + 1
		var own := 0
		for sk in did:
			if skills.has(sk) or (kid == "fishers" and sk in ["hunting", "cooking"]) or (kid == "traders") or (kid == "smiths" and sk in ["construction", "smithing"]):
				own += int(did[sk])
		if own == 0:
			return "%s: its folk did nothing of the kind's own (%s; the kind's skills %s)" % [kid, did, skills.keys()]
		if Vision.caption(kid) == "":
			return "%s has no words" % kid
		lines.append("%s %s" % [kid, did])
	for id in ids:
		if not id in Vision.LEAD and Vision._kind(defs, id).is_empty():
			return "a scene of a village kind the game doesn't have: %s" % id
	print("  " + "\n  ".join(lines))
	return ""


func the_vision_costs_nothing_outside() -> String:
	var r := real()
	var dir := "user://check_dream099_store"
	var abs_dir := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	var store := Store.new(dir)
	var most_build := 0
	var most_minute := 0.0
	var costliest := ""
	for id in Vision.ids(defs):
		Vision.build(defs, r, id, UTC)   # (once first: the scripts a scene needs loaded, as the dream's first nights have them)
	for id in Vision.ids(defs):
		var t0 := Time.get_ticks_usec()
		var sc := Vision.build(defs, r, id, UTC)
		most_build = maxi(most_build, Time.get_ticks_usec() - t0)
		var w = sc.world
		if store.save(w, defs, "check") != ERR_UNAVAILABLE:
			return "%s: Store.save didn't refuse the scene" % id
		var most_people := 16 if sc.has("fight") else 12   # (a bout: both sides, a band's raiders too; 1.0: the raiders' and the traders' second village)
		if w.map.width * w.map.height > 2600 or w.living_people().size() > most_people:   # (1.0: lands grown so the screen never shows past them)
			return "%s: a %dx%d map with %d people" % [id, w.map.width, w.map.height, w.living_people().size()]
		Sim.run(w, defs, 5 * 60)   # (the first minutes: settling in)
		var t1 := Time.get_ticks_usec()
		Sim.run(w, defs, 10 * 60)
		var per := float(Time.get_ticks_usec() - t1) / 10.0
		if per > most_minute:
			most_minute = per
			costliest = id
	if not DirAccess.get_files_at(abs_dir).is_empty():
		return "something was written"
	if Lazy.WARM.any(func(p): return String(p).contains("vision")):
		return "the Vision is loaded at start-up"
	# an ordinary world runs as it would without the hook: nobody in it carries `vision`
	for e in r.living_people():
		if e.ai.has(Vision.KEY):
			return "%s in the real world carries a vision" % e.name
	print("  the costliest scene built in %.1f ms; a scene's minute %.2f ms at most (%s; the dev PC)" % [most_build / 1000.0, most_minute / 1000.0, costliest])
	if most_build > 3000 * 1000:
		return "a scene took %d ms to build" % (most_build / 1000)
	return ""
