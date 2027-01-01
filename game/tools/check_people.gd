extends SceneTree
## People and bonds (M4): the map's cast, the AI keeping them alive and the homestead
## going, requests (chat, help, teach, work and wages), obligations honoured and broken,
## mental breaks. tests/test_people.py runs it.
##   godot --headless --path game --script res://tools/check_people.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_cast_is_placed", "they_look_after_themselves", "the_homestead_fire_is_kept",
			"chat_warms_both", "help_with_a_plan", "teaching_unlocks_a_gated_skill", "teaching_by_doing", "a_round_of_practice_is_lesson_time", "a_lesson_is_half_as_long_and_teaches_as_much", "the_teacher_stays_the_round_out", "one_teacher_at_a_time", "asked_to_come_and_live_at_home", "a_new_lesson_replaces_the_old", "work_and_wages",
			"unpaid_when_disliked", "overdue_work_is_a_broken_obligation", "breaks_take_over_and_end",
			"a_break_breaks_promises", "opinions_drift", "asking_needs_to_be_near", "same_world_after_a_reload",
			"v4_world_gains_its_neighbours"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## Keeps the player character fed and watered, standing where they are.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


func _beside(w: World, a, b) -> void:
	a.pos = b.pos + Vector2i(1, 0) if w.map.walkable(b.pos + Vector2i(1, 0)) else b.pos + Vector2i(-1, 0)
	a.action = null
	b.action = null


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _ask(w: World, of, request: String) -> String:
	var err := Commands.apply(w, defs, {"type": "ask", "of": of.id, "request": request})
	if err != "":
		return err
	return w.events[-1].data.text if w.events[-1].kind == "reply" else ""


## 0.48: asked again while they say "another time" (even at full regard there's a 3% chance a
## day: Social.honour_chance), a few times at most. The draws moved when worlds gained their
## feral herds, and two scenarios here met that 3% on the second asking.
func _ask_again(w: World, of, request: String) -> String:
	var said := ""
	for i in 4:
		said = _ask(w, of, request)
		if not "another time" in said:
			break
	return said


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- scenarios ------------------------------------------------------------------------

func the_cast_is_placed() -> String:
	var w := _world()
	var names := []
	var east := []  # slice 7: Eastmere's people are a second village, counted apart
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person":
			continue
		if Places.home_id(w, e) == "eastmere":
			east.append(e.name)
		else:
			names.append(e.name)
	if names.size() != 6:
		return "expected Wren and five others (the hermit since slice 4), got %s" % [names]
	if east.is_empty():
		return "Eastmere should have its people"
	if not w.place_ids.has("brackenford"):
		return "Brackenford should be a place"
	var hale = _who(w, "Hale")
	if Social.bonds_between(w, w.pc, hale.id, "friend").is_empty() or Social.opinion(w, hale.id, w.pc) != 55.0:
		return "Hale should be Wren's friend, at 55"
	var hut: Dictionary = w.structures.filter(func(s): return s.type == "hut")[0]
	return "" if Inventory.count(hut.storage, "dried_berries") == 24 else "the homestead's store should be stocked"


func they_look_after_themselves() -> String:
	var w := _world()
	_run(w, 5 * Clock.DAY)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or id == w.pc:
			continue
		if not e.alive:
			return "%s died of %s" % [e.name, e.cause]
		for n in ["food", "water"]:
			if Needs.stage_of(defs, e, n).get("effects", {}).has("kills_after_hours"):
				return "%s is %s" % [e.name, Needs.stage_of(defs, e, n).id]
	return ""


func the_homestead_fire_is_kept() -> String:
	var w := _world()
	# 0.37: the hearth they sleep by (the yard campfire is nobody's to keep while the hut has a bed free)
	var fire = load("res://sim/systems/places.gd").fire(w, defs, load("res://sim/systems/places.gd").area(w, "homestead"))
	var out_hours := 0
	for h in 48:
		_run(w, Clock.HOUR)
		if not Fire.lit(fire):
			out_hours += 1
	return "" if out_hours <= 8 else "the homestead fire was out %d of 48 hours" % out_hours


func chat_warms_both() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	_beside(w, pc, tamsin)
	var before := Social.opinion(w, tamsin.id, pc.id)
	var reply := _ask(w, tamsin, "chat")
	if pc.action == null or pc.action.type != "chat":
		return "asking to chat should start one: %s" % reply
	Sim.run(w, defs, int(defs.config.person.chat_minutes) * 60 + 60)
	return "" if Social.opinion(w, tamsin.id, pc.id) > before and Social.opinion(w, pc.id, tamsin.id) > 30.0 else "chatting didn't warm them"


func help_with_a_plan() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var site: Vector2i = w.map.spawn + Vector2i(0, 3)
	Commands.apply(w, defs, {"type": "place_plan", "structure": "drying_rack", "x": site.x, "y": site.y})
	var plan: Dictionary = w.plans[0]
	plan.delivered = {"poles": 4, "thatch": 2}
	pc.pos = site + Vector2i(0, -1)
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	var reply := _ask(w, hale, "help")
	if not hale.ai.has("commit"):
		return "Hale should agree to help: %s" % reply
	_run(w, 3 * Clock.HOUR)
	return "" if plan.labour > 0.0 or w.plans.is_empty() else "Hale didn't work on the plan (goal %s)" % hale.ai.get("goal")


func teaching_unlocks_a_gated_skill() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	var opts: Array = Requests.options(w, defs, pc, hale).map(func(o): return o[0])
	if not "teach:medicine" in opts:
		return "Hale should offer to teach medicine: %s" % opts
	_ask(w, hale, "teach:medicine")
	_run(w, 4 * Clock.HOUR)
	var hours: float = pc.learning.get("medicine", 0.0)
	if hours < 3.0:
		return "four hours of teaching gave %.1f h" % hours
	pc.learning["medicine"] = defs.get_def("skills", "medicine").teaching_hours_to_unlock - 0.05
	hale.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "medicine", "until": w.time + Clock.HOUR}
	_run(w, Clock.HOUR)
	return "" if pc.skills.has("medicine") else "medicine wasn't unlocked (learning %s)" % pc.learning


## 0.25: the lesson's minigame. A round's score becomes hours of the lesson at once.
func a_round_of_practice_is_lesson_time() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	if _go(w, {"type": "practise", "score": 1.0}) == "":
		return "with nobody teaching, there's nothing to practise"
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	_ask(w, hale, "teach:medicine")
	_run(w, 10 * 60)  # until he has come over and begun
	if hale.action == null or hale.action.type != "teach":
		return "Hale should be teaching: %s" % [hale.action]
	var before: float = pc.learning.get("medicine", 0.0)
	if _go(w, {"type": "practise", "score": 0.0}) != "" or float(pc.learning.get("medicine", 0.0)) != before:
		return "a round that went nowhere should be taken and teach nothing"
	var why := _go(w, {"type": "practise", "score": 0.5})
	if why != "":
		return why
	var gained: float = float(pc.learning.get("medicine", 0.0)) - before
	# 0.30: a teacher who thinks the world of the student (100) gives a quarter more.
	if absf(gained - Sim.PRACTICE_HOURS * 0.5 * 1.25 * Requests.LESSON_PACE) > 0.001:   # (1.0: a lesson half as long teaches as much)
		return "half a good round from a devoted teacher should be %s hours of the lesson, was %s" % [Sim.PRACTICE_HOURS * 0.5 * 1.25 * Requests.LESSON_PACE, gained]
	if _go(w, {"type": "practise", "score": 7.0}) != "":
		return "a score out of range should be taken as the best"
	if absf(float(pc.learning.get("medicine", 0.0)) - before - Sim.PRACTICE_HOURS * 1.5 * 1.25 * Requests.LESSON_PACE) > 0.001:
		return "and count as one whole round, no more"
	# 0.30: a teacher with no regard gives a quarter less, and a round done well pleases them
	# (three times a day at most).
	w.opinions[Vector2i(hale.id, pc.id)] = 0.0
	hale.ai.erase("pleased")
	var at: float = float(pc.learning.get("medicine", 0.0))
	for i in 5:
		if _go(w, {"type": "practise", "score": 1.0}) != "":
			break
	var first: float = w.events.filter(func(ev): return ev.kind == "practised")[3].data.hours
	if absf(first - Sim.PRACTICE_HOURS * 0.75 * Requests.LESSON_PACE) > 0.001:
		return "a teacher with no regard for the student gives three quarters of a round, gave %s" % first
	if absf(Social.opinion(w, hale.id, pc.id) - Sim.PRACTICE_REGARD * Sim.PRACTICE_REGARD_A_DAY) > 0.001:
		return "good rounds should please the teacher, three times a day at most: regard %s" % Social.opinion(w, hale.id, pc.id)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	if float(pc.learning.get("medicine", 0.0)) <= at and not pc.skills.has("medicine"):   # (1.0: at the lesson's pace they may teach it outright)
		return "those rounds should have taught something"
	if w.events.filter(func(ev): return ev.kind == "practised").size() < 4:
		return "each round should be in the record"
	# A skill the student already has grows instead.
	var said := _ask_again(w, hale, "teach:construction")
	_run(w, 10 * 60)
	if hale.action == null or hale.action.type != "teach" or hale.action.skill != "construction":
		return "Hale should be teaching construction now: %s (%s)" % [hale.action, said]
	var level: float = float(pc.skills.get("construction", 0.0))
	_go(w, {"type": "practise", "score": 1.0})
	if float(pc.skills.get("construction", 0.0)) <= level:
		return "a round at a skill you have should raise it"
	pc.pos = hale.pos + Vector2i(6, 0)
	return "" if _go(w, {"type": "practise", "score": 1.0}).contains("beside") else "from across the yard there's no lesson to practise"


## 1.0 (designer: "Halve lesson length, the minigames get boring when I have to do like ten in a
## row"): the promise is half the hours, and what it teaches is as much as the whole was.
func a_lesson_is_half_as_long_and_teaches_as_much() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	_ask(w, hale, "teach:medicine")
	var c = hale.ai.get("commit")
	var half := Requests.lesson_seconds(Requests.PROMISE_HOURS)
	if c == null or int(c.get("of", 0)) != half or int(c.get("left", 0)) != half or half * 2 != int(Requests.PROMISE_HOURS * Clock.HOUR):
		return "the lesson promised is half the hours: %s (half %d)" % [c, half]
	var before: float = float(pc.learning.get("medicine", 0.0))
	for m in 6 * 60:
		_run(w, 60)
		var cc = hale.ai.get("commit")
		if cc == null or String(cc.get("kind", "")) != "teach":
			break
	var gained: float = float(pc.learning.get("medicine", 0.0)) - before
	var mult: float = load("res://sim/systems/leanings.gd").mult(pc, "medicine")
	if absf(gained - Requests.PROMISE_HOURS * mult) > 0.2:
		return "the half-length lesson teaches the whole: %.2f hours, wanted %.2f" % [gained, Requests.PROMISE_HOURS * mult]
	return ""


## 0.51.2 (playtest: "trainers walk off while I'm doing the minigame, they should stay"): a
## round begun with minutes of the promise left is seen out, its half hour whole; then the
## lesson is over and the teacher goes.
func the_teacher_stays_the_round_out() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	_ask(w, hale, "teach:medicine")
	_run(w, 10 * 60)
	if hale.action == null or hale.action.type != "teach":
		return "Hale should be teaching: %s" % [hale.action]
	hale.ai.commit["left"] = 5 * 60   # five minutes of the promise to go
	var why := _go(w, {"type": "practise", "score": 1.0})
	if why != "":
		return why
	_run(w, Sim.PRACTICE_SECONDS - 60)
	if hale.action == null or hale.action.type != "teach" or int(hale.action.student) != pc.id:
		return "Hale walked off mid-round: %s (%s)" % [hale.action, hale.ai.get("goal", "")]
	_run(w, 60)
	if _go(w, {"type": "practise", "score": 1.0}) == "":
		return "a spent lesson gives no more rounds once the round is out"
	_run(w, 30 * 60)
	if hale.action != null and hale.action.type == "teach":
		return "the round over, the spent lesson should end"
	if w.events.filter(func(ev): return ev.kind == "kept_word" and ev.who == [hale.id, pc.id]).is_empty():
		return "a lesson seen out is a promise kept"
	return ""


## 0.28: asking a second person for a lesson while the first is still teaching: the first stops.
func one_teacher_at_a_time() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	_beside(w, hale, pc)
	tamsin.pos = pc.pos + Vector2i(0, 1) if w.map.walkable(pc.pos + Vector2i(0, 1)) else pc.pos + Vector2i(0, -1)
	for t in [hale, tamsin]:
		w.opinions[Vector2i(t.id, pc.id)] = 100.0
		t.action = null
	tamsin.skills["cooking"] = 8.0
	if Social.bonds_between(w, pc.id, tamsin.id, "friend").is_empty():
		Social.form(w, "friend", pc.id, tamsin.id)
	_ask(w, hale, "teach:construction")
	_run(w, 10 * 60)
	if hale.action == null or hale.action.type != "teach":
		return "Hale should be teaching: %s" % [hale.action]
	if not "teach:cooking" in Requests.options(w, defs, pc, tamsin).map(func(o): return o[0]):
		return "Tamsin should be able to teach cooking"
	tamsin.pos = pc.pos + Vector2i(0, 1) if w.map.walkable(pc.pos + Vector2i(0, 1)) else pc.pos + Vector2i(0, -1)   # (she had wandered off)
	tamsin.action = null
	_ask(w, tamsin, "teach:cooking")
	_run(w, 20 * 60)
	var teaching := []
	for t in [hale, tamsin]:
		if t.action != null and t.action.type == "teach" and int(t.action.student) == pc.id:
			teaching.append(t.name)
	if teaching != ["Tamsin"]:
		return "only the one asked last should be teaching: %s" % [teaching]
	return "" if not hale.ai.has("commit") else "and Hale's promise is let go"


## 0.28: someone from another place asked to come and live at the player's home.
func asked_to_come_and_live_at_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	pc.pos = orrin.pos + Vector2i(1, 0)
	orrin.action = null
	w.opinions[Vector2i(orrin.id, pc.id)] = 20.0
	var row: Array = Requests.options(w, defs, pc, orrin).filter(func(o): return o[0] == "move_in")
	if row.is_empty():
		return "someone who lives elsewhere should be askable"
	if not String(row[0][2]).contains("regard 20, needs %d" % int(Requests.MOVE_IN_OPINION)):
		return "the row should say the regard it has and needs: '%s'" % row[0][2]
	if Places.home_id(w, _who(w, "Hale")) == Places.home_id(w, pc) and not Requests.options(w, defs, pc, _who(w, "Hale")).filter(func(o): return o[0] == "move_in").is_empty():
		return "someone who lives with you isn't asked"
	w.opinions[Vector2i(orrin.id, pc.id)] = 100.0
	# Fill the beds: the row then says so.
	var home := Places.home_area(w, pc)
	var spare := []
	while Places.free_bed(w, defs, home).x >= 0 and spare.size() < 12:
		var e = _who(w, "Maud") if spare.is_empty() else null
		var bed := Places.free_bed(w, defs, home)
		var holder = w.entities[w.entity_ids().filter(func(id): return w.entities[id].kind == "person" and w.entities[id].bed == null or id == orrin.id)[0]] if e == null else e
		if holder == orrin:
			break
		spare.append([holder, holder.bed])
		holder.bed = bed
	if Places.free_bed(w, defs, home).x < 0:
		if not String(Requests.move_in_refusal(w, defs, pc, orrin)).contains("no bed"):
			return "with no bed free it should say so"
	for sp in spare:
		sp[0].bed = sp[1]
	if Places.free_bed(w, defs, home).x < 0:
		return ""  # (no spare bed in this data to go further)
	var from := Places.home_id(w, orrin)
	var said := ""
	for i in 12:  # (a roll at 100 regard: nearly always yes; the rest clears a "not yet")
		orrin.ai.erase("asked_move")
		pc.pos = orrin.pos + Vector2i(1, 0)
		said = _ask(w, orrin, "move_in")
		if Places.home_id(w, orrin) == Places.home_id(w, pc):
			break
	if Places.home_id(w, orrin) != Places.home_id(w, pc):
		return "Orrin should have come to live at the homestead: '%s'" % said
	if orrin.bed == null or not home.has_point(orrin.bed):
		return "with a bed there"
	if w.events.filter(func(ev): return ev.kind == "moved_in").size() != 1 or from == Places.home_id(w, orrin):
		return "and it should be in the record"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## Asking for a second lesson mid-way through the first: the teacher switches (0.8.2 bug).
func a_new_lesson_replaces_the_old() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	_ask(w, hale, "teach:construction")
	Sim.run(w, defs, 10 * Clock.MINUTE)
	if hale.action == null or hale.action.type != "teach" or hale.action.skill != "construction":
		return "Hale should be teaching construction: %s" % [hale.action]
	var said := _ask_again(w, hale, "teach:medicine")
	if hale.ai.get("commit", {}).get("skill", "") != "medicine":
		return "Hale should now have promised medicine (%s)" % said
	Sim.run(w, defs, 10 * Clock.MINUTE)
	if hale.action == null or hale.action.type != "teach" or hale.action.skill != "medicine":
		return "Hale should be teaching medicine now, not %s" % [hale.action]
	return "" if pc.learning.get("medicine", 0.0) > 0.0 else "the medicine lesson should be counting"


## Foraging with the teacher alongside counts; chopping wood doesn't; the teacher follows.
func teaching_by_doing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	_beside(w, hale, pc)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	_ask(w, hale, "teach:construction")  # Hale 8, Wren 2
	if not hale.ai.has("commit"):
		return "Hale should agree to teach construction"
	# Walk off to the woods; Hale should follow, and building there should count.
	var spot := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if w.map.walkable(p) and w.map.has_tag(p + Vector2i(1, 0), "forest") and w.structure_at(p) == null:
					spot = p
					break
			if spot.x >= 0:
				break
		if spot.x >= 0:
			break
	pc.pos = spot
	var before: float = pc.skills.construction
	# (1.6: chopping is forestry's; a hut's walls are construction's)
	pc.inventory.append({"item": "timber", "qty": 40, "spoil": 0.0})
	pc.inventory.append({"item": "poles", "qty": 40, "spoil": 0.0})
	pc.inventory.append({"item": "thatch", "qty": 60, "spoil": 0.0})
	var why := "no room"
	for off in [Vector2i(1, 1), Vector2i(-3, 1), Vector2i(1, -3), Vector2i(-3, -3), Vector2i(-1, 1), Vector2i(-1, -3)]:
		why = Commands.apply(w, defs, {"type": "place_plan", "structure": "hut", "x": pc.pos.x + off.x, "y": pc.pos.y + off.y})
		if why == "":
			break
	if why == "":
		why = Commands.apply(w, defs, {"type": "build"})
	if why != "":
		return "a hut to build: %s" % why
	for i in 60:
		Sim.run(w, defs, 60)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
	if (hale.pos - pc.pos).length() > 1.5:
		return "Hale should have followed to the woods (he's %s away)" % (hale.pos - pc.pos).length()
	var by_doing: float = 1.0 * defs.config.skills.xp_per_hour  # an hour of building alone
	if pc.skills.construction - before < by_doing * 2.0:
		return "building with the teacher beside should teach faster than alone: +%.3f" % (pc.skills.construction - before)
	# Foraging is no construction lesson.
	var gained: float = pc.skills.construction
	pc.action = {"type": "work", "process": "forage_mushrooms", "progress": 0, "repeat": true, "done": 0}
	for i in 30:
		Sim.run(w, defs, 60)
	return "" if pc.skills.construction == gained else "foraging counted as a construction lesson"


func work_and_wages() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	w.opinions[Vector2i(orrin.id, pc.id)] = 100.0
	var reply := _ask(w, orrin, "work")
	if Social.bonds_between(w, orrin.id, pc.id, "employer").is_empty():
		return "asking Orrin for work should make him Wren's employer: %s" % reply
	if not reply.contains("8 firewood"):
		return "the task should be 8 firewood: %s" % reply
	Inventory.add(pc.inventory, "firewood", 8)
	var before := Inventory.count(pc.inventory, "dried_berries")
	reply = _ask(w, orrin, "hand_over")
	if Inventory.count(pc.inventory, "dried_berries") != before + 8 or Inventory.count(pc.inventory, "firewood") != 0:
		return "handing over should pay 8 dried berries: %s" % reply
	return ""


func unpaid_when_disliked() -> String:
	var unpaid := 0
	for s in 20:
		var w := _world(s)
		var pc := w.pc_entity()
		var orrin = _who(w, "Orrin")
		_beside(w, pc, orrin)
		w.opinions[Vector2i(orrin.id, pc.id)] = -19.0
		_ask(w, orrin, "work")
		Inventory.add(pc.inventory, "firewood", 8)
		if _ask(w, orrin, "hand_over").contains("doesn't pay"):
			unpaid += 1
	return "" if unpaid >= 6 else "an employer who dislikes you should often not pay: unpaid %d of 20" % unpaid


func overdue_work_is_a_broken_obligation() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	_ask(w, orrin, "work")
	var before := Social.opinion(w, orrin.id, pc.id)
	_run(w, 2 * Clock.DAY)
	if not w.events.any(func(e): return e.kind == "obligation_broken" and e.data.action == "work_assigned_task"):
		return "an overdue task should be a broken obligation"
	return "" if Social.opinion(w, orrin.id, pc.id) < before - 10.0 else "Orrin should think less of Wren"


func breaks_take_over_and_end() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Breaks.start(w, defs, pc, 5.0)
	if Commands.apply(w, defs, {"type": "walk_to", "x": pc.pos.x + 3, "y": pc.pos.y}).contains("isn't listening") == false:
		return "the player can't command someone in a break"
	if Commands.apply(w, defs, {"type": "advance", "seconds": 60}) != "":
		return "time should still run during a break"
	_run(w, 12 * Clock.HOUR)
	if pc.in_break:
		return "the break should be over after 12 hours with needs met"
	return "" if pc.moodlets.any(func(m): return m.why == "the break has passed") else "no relief after the break"


func a_break_breaks_promises() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.ai["commit"] = {"kind": "help", "for": pc.id, "plan": -1, "until": w.time + Clock.HOUR * 4}
	var before := Social.opinion(w, pc.id, hale.id)
	Breaks.start(w, defs, hale, 5.0)
	if hale.ai.has("commit") or Social.opinion(w, pc.id, hale.id) >= before:
		return "a break should drop the promise and cost Hale Wren's good opinion"
	return ""


func opinions_drift() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var key := Vector2i(hale.id, w.pc)
	var before: float = w.opinions[key]
	w.opinions[key] = before  # no contact
	Social.drift(w, defs)
	return "" if absf(w.opinions[key] - (before - defs.config.person.opinion_drift_per_day)) < 0.001 else "opinion didn't fade toward neutral"


func asking_needs_to_be_near() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var msg := Commands.apply(w, defs, {"type": "ask", "of": orrin.id, "request": "chat"})
	return "" if msg.begins_with("Go up to") else "asking from across the map: '%s'" % msg


func same_world_after_a_reload() -> String:
	var dir := ProjectSettings.globalize_path("user://check_people_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(11)
	Sim.run(w, defs, 3 * Clock.HOUR)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	for x in [w, w2]:
		Sim.run(x, defs, 6 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "people behaved differently after a reload"


func v4_world_gains_its_neighbours() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v4_day1_production.json"), defs)
	if r.world == null:
		return r.error
	if _who(r.world, "Hale") == null or not r.world.people_placed:
		return "an older world should gain the map's people"
	Sim.run(r.world, defs, Clock.HOUR)
	return ""
