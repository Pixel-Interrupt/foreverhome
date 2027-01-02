extends SceneTree
## 0.12's people notes: a night's sleep is a night; calling someone over (they come by
## opinion, or ignore you); offers from the people around you (a lesson, help, a hand with
## theirs) accepted or declined with a cost; the player's promise kept or broken; a torch
## lights and burns away. tests/test_offers.py runs it.
##   godot --headless --path game --script res://tools/check_offers.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Social := preload("res://sim/systems/social.gd")
const Args := preload("res://tools/args.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Light := preload("res://sim/systems/light.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const AI := preload("res://sim/systems/ai.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := String(Args.parse().get("only", ""))
	for name in ["a_night_is_a_night", "a_friend_comes_when_called", "a_stranger_ignores_the_call",
			"a_friend_comes_over_with_a_lesson", "declining_costs_a_little", "three_declines_put_a_lesson_to_rest", "a_hand_with_theirs_is_a_promise",
			"a_torch_lights_and_burns_away", "no_offer_mid_lesson_nor_straight_after_another", "one_comes_and_calls_from_outside", "nobody_follows_you_for_ever_to_ask",
			"lessons_turned_down_for_you", "nobody_asleep_is_asked"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})   # (0.97: the founded homestead and its bed: a joined village's hut rests faster)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _rest() -> String:
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake":
			return id
	return ""


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


# --- scenarios ------------------------------------------------------------------------

func a_night_is_a_night() -> String:
	var rest := _rest()
	var hours := []
	for level in [72.0, 50.0]:
		var w := _world()
		var pc := w.pc_entity()
		pc.pos = pc.bed if pc.bed != null else pc.pos
		pc.needs[rest] = level
		w.time += 16 * Clock.HOUR  # evening
		var err := Commands.apply(w, defs, {"type": "sleep"})
		if err != "":
			return "tired at %d, Wren should be able to sleep: %s" % [int(level), err]
		var woke := _events(w, "woke")
		if woke.is_empty():
			return "sleep should end with waking"
		hours.append(float(woke[-1].data.slept) / Clock.HOUR)
	print("  slept: %.1f h from rest 72, %.1f h from rest 50" % [hours[0], hours[1]])
	if hours[0] < 5.5 or hours[0] > 8.5:
		return "a tired evening should be a night's sleep, not %.1f h" % hours[0]
	return "" if hours[1] > hours[0] else "the more tired should sleep longer"


func a_friend_comes_when_called() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	hale.pos = pc.pos + Vector2i(8, 0)
	if not w.map.walkable(hale.pos):
		hale.pos = pc.pos + Vector2i(0, 8)
	var err := Commands.apply(w, defs, {"type": "call", "target": hale.id})
	if err != "":
		return err
	if hale.ai.get("commit", {}).get("kind", "") != "come":
		return "Hale (opinion 100) should set out: %s" % [hale.ai.get("commit", {})]
	var came := false
	for i in 6:  # ten minutes at a time: eight tiles is a short walk, and he wanders off once he's been
		Sim.run(w, defs, 10 * Clock.MINUTE)
		if _events(w, "kept_word").any(func(e): return e.who[0] == hale.id and e.data.get("kind", "") == "come"):
			came = true
			break
	if not came:
		return "within the hour Hale should have come to Wren's side and kept his word (at %s, Wren at %s, commit %s)" % [hale.pos, pc.pos, hale.ai.get("commit", {})]
	return "" if not hale.ai.has("commit") else "the promise should be done once beside her"


func a_stranger_ignores_the_call() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = -40.0
	hale.pos = pc.pos + Vector2i(8, 0)
	var err := Commands.apply(w, defs, {"type": "call", "target": hale.id})
	if err != "":
		return err
	var r := _events(w, "reply")
	if r.is_empty() or r[-1].data.kind != "declined" or r[-1].data.get("about", "") != "call":
		return "someone who dislikes you should ignore the call: %s" % [r]
	return "" if not hale.ai.has("commit") else "and not set out"


func a_friend_comes_over_with_a_lesson() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 60.0
	hale.pos = pc.pos + Vector2i(4, 0)
	hale.action = null
	hale.ai["next_think"] = 0
	hale.ai["idle_until"] = 0
	for n in defs.ids("needs"):
		hale.needs[n] = 100.0
	w.time += 3 * Clock.HOUR  # mid-morning
	var offer := Offers.candidate(w, defs, hale)
	if offer.is_empty():
		return "Hale, who likes Wren and knows more, should have something to offer"
	for i in 9:  # an offer lapses after an hour unanswered: look every ten minutes
		Sim.run(w, defs, 10 * Clock.MINUTE)
		if pc.ai.has("offer"):
			break
	if not pc.ai.has("offer"):
		return "within the morning Hale should have come over with it (goal %s, at %s; offered %d)" % [hale.ai.get("goal", ""), hale.pos, _events(w, "offered").size()]
	var o: Dictionary = pc.ai.offer
	var before := Social.opinion(w, hale.id, pc.id)
	var err := Commands.apply(w, defs, {"type": "answer", "accept": true})
	if err != "":
		return err
	if o.what == "teach" and hale.ai.get("commit", {}).get("kind", "") != "teach":
		return "accepting a lesson should make it Hale's promise: %s" % [hale.ai.get("commit", {})]
	if Social.opinion(w, hale.id, pc.id) <= before:
		return "accepting should warm him"
	print("  Hale offered: %s" % Offers.words(w, defs, o))
	return "" if Commands.apply(w, defs, {"type": "answer", "accept": true}).contains("no offer") else "a second answer has nothing to answer"


func declining_costs_a_little() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 60.0
	hale.pos = pc.pos + Vector2i(1, 0)
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	var before := Social.opinion(w, hale.id, pc.id)
	Commands.apply(w, defs, {"type": "answer", "accept": false})
	if Social.opinion(w, hale.id, pc.id) >= before:
		return "declining should cost a little regard"
	if hale.ai.has("commit"):
		return "and make no promise"
	# An unanswered offer lapses after an hour, costing nothing more.
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	w.time += 2 * Clock.HOUR
	Offers.hour(w, defs)
	return "" if not pc.ai.has("offer") and not _events(w, "offer_lapsed").is_empty() else "an unanswered offer should lapse"


## 1.0.1 (playtest: "Got a request to be taught ranged while I was learning social"; "I accepted
## the first one and the second one came in immediately"): nobody brings an offer while the
## player is being taught (or a teacher is on the way), nor within Offers.QUIET of the last
## offer's answer or lapse.
func no_offer_mid_lesson_nor_straight_after_another() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	for e in [hale, tamsin]:
		w.opinions[Vector2i(e.id, pc.id)] = 70.0
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
	hale.pos = pc.pos + Vector2i(4, 0)
	tamsin.pos = pc.pos + Vector2i(1, 0)
	w.time += 3 * Clock.HOUR
	if Offers.candidate(w, defs, hale).is_empty():
		return "Hale should have something to offer to begin with"
	tamsin.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "construction", "since": w.time, "until": w.time + 4 * Clock.HOUR}
	if not Offers.candidate(w, defs, hale).is_empty():
		return "while Tamsin teaches the player, Hale should bring no offer"
	tamsin.ai.erase("commit")
	Offers.make(w, defs, tamsin, {"what": "teach", "skill": "construction"})
	Commands.apply(w, defs, {"type": "answer", "accept": false})
	if not Offers.candidate(w, defs, hale).is_empty():
		return "straight after an offer is answered, Hale should wait"
	w.time += Offers.QUIET - Clock.MINUTE
	if not Offers.candidate(w, defs, hale).is_empty():
		return "a minute short of the quiet, still none"
	w.time += 2 * Clock.MINUTE
	if Offers.candidate(w, defs, hale).is_empty():
		return "after the quiet, Hale may offer again"
	Offers.make(w, defs, tamsin, {"what": "teach", "skill": "construction"})
	w.time += 2 * Clock.HOUR
	Offers.hour(w, defs)
	if not Offers.candidate(w, defs, hale).is_empty():
		return "an offer that lapsed unanswered brings the quiet too"
	return ""


## 0.62 (playtest: "If I decline someone teaching me something three times in a row they should
## stop offering incessantly"): the same lesson declined three times running is put to rest with
## that person (Offers.REST); other lessons they could give are still offered; one taken between
## breaks the run; asking them for it, or the rest running out, brings it back.
## 1.3.2 (playtest: "everyone's in a pile doing... something"): the player deep inside a storehouse, a
## plan of the village's laid: one villager comes, to its walls, and makes the offer; the rest don't.
func one_comes_and_calls_from_outside() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_area(w, pc)
	var at := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if at.x < 0 and Building.placement_problem(w, defs, "storehouse", Vector2i(x, y)) == "":
				at = Vector2i(x, y)
	if at.x < 0:
		return "room for a storehouse at home"
	var s: Dictionary = w.add_structure(defs, "storehouse", at, 0.0)
	w.index_structures(defs)
	pc.pos = at + Vector2i(1, 1)
	pc.action = null
	if Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), at - Vector2i(2, 2)).x >= 0:
		return "nobody can stand beside the player in there"
	w.time = Clock.DAY * 3 + 10 * Clock.HOUR
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	w.opinions[Vector2i(hale.id, pc.id)] = 90.0
	for e in [hale, tamsin]:
		e.action = null
		e.pos = Places.beside(w, defs, s, at - Vector2i(3, 0))
		e.ai["goal"] = ""
	if Offers.candidates(w, defs, hale).is_empty():
		return "Hale has something to offer"
	tamsin.ai["goal"] = "offer"
	if not Offers.candidates(w, defs, hale).is_empty():
		return "Tamsin is on the way with one: Hale stays at their own work"
	tamsin.ai["goal"] = ""
	hale.ai["goal"] = "offer"
	AI._act(w, defs, hale, {"name": "offer"})
	if int(pc.ai.get("offer", {}).get("from", -1)) != hale.id:
		return "from outside the walls, the offer is made: Hale at %s, %s" % [hale.pos, pc.ai.get("offer", {})]
	return ""


func three_declines_put_a_lesson_to_rest() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 80.0
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.action = null
	w.time += 3 * Clock.HOUR
	var lessons: Array = Offers.candidates(w, defs, hale).filter(func(o): return String(o.what) == "teach")
	if lessons.is_empty():
		return "Hale, who likes Wren and knows more, should have a lesson to offer"
	var o: Dictionary = lessons[0]
	var k := "teach:" + String(o.skill)
	var offer_and_answer := func(yes: bool) -> void:
		w.time += Offers.COOLDOWN
		Offers.make(w, defs, hale, o)
		Commands.apply(w, defs, {"type": "answer", "accept": yes})
	offer_and_answer.call(false)
	offer_and_answer.call(false)
	if Offers.resting(w, hale, k):
		return "two declines shouldn't put the lesson to rest"
	offer_and_answer.call(true)   # taken: the run starts again
	hale.ai.erase("commit")
	offer_and_answer.call(false)
	offer_and_answer.call(false)
	if Offers.resting(w, hale, k) or Offers.declined_row(w, pc.id, hale.id, k) != 2:
		return "a lesson taken between breaks the run (row %d)" % Offers.declined_row(w, pc.id, hale.id, k)
	offer_and_answer.call(false)
	if not Offers.resting(w, hale, k):
		return "three declines in a row should put the lesson to rest (row %d)" % Offers.declined_row(w, pc.id, hale.id, k)
	var said: Dictionary = w.events[-1]
	if String(said.kind) != "offer_declined" or int(said.data.get("rest", 0)) != 1 or String(said.data.get("skill", "")) != String(o.skill):
		return "the third decline should say so: %s" % [said]
	w.time += Offers.COOLDOWN
	var now: Array = Offers.candidates(w, defs, hale)
	if now.any(func(x): return String(x.what) == "teach" and String(x.skill) == String(o.skill)):
		return "a lesson at rest is not offered (%s)" % [now]
	if lessons.size() > 1 and not now.any(func(x): return String(x.what) == "teach"):
		return "the other lessons Hale could give are still offered (%s)" % [now]
	# asked for, it's wanted again
	Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": k})
	if Offers.resting(w, hale, k):
		return "asking Hale for the lesson should wake it"
	# put to rest again, it comes back once the rest has run out
	hale.ai.erase("commit")
	offer_and_answer.call(false)
	if not Offers.resting(w, hale, k):
		return "declined again after asking, the run goes on: at rest again"
	w.time += Offers.REST
	if Offers.resting(w, hale, k) or not Offers.candidates(w, defs, hale).any(func(x): return String(x.what) == "teach" and String(x.skill) == String(o.skill)):
		return "after %d days the lesson is offered again" % (Offers.REST / Clock.DAY)
	print("  %s's %s: put to rest after three declines, woken by asking, back after %d days" % [hale.name, String(o.skill), Offers.REST / Clock.DAY])
	return ""


func a_hand_with_theirs_is_a_promise() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	var home := Places.area(w, "homestead")
	# A rack planned at home with its materials in: Tamsin wants a hand with it.
	var spot := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if spot.x < 0 and Building.placement_problem(w, defs, "drying_rack", Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	Building.place(w, defs, "drying_rack", spot, tamsin.id)
	var plan: Dictionary = w.plans[-1]
	for inp in defs.get_def("structures", "drying_rack").build.inputs:
		plan.delivered[inp.item] = int(inp.qty)
		w.ledger_change(inp.item, int(inp.qty))
	w.opinions[Vector2i(tamsin.id, pc.id)] = 60.0
	var offer := {"what": "help_me", "plan": int(plan.id)}
	Offers.make(w, defs, tamsin, offer)
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	if not pc.ai.has("promise"):
		return "accepting a hand with theirs is the player's promise"
	# Broken: a day passes with no work on it.
	var before := Social.opinion(w, tamsin.id, pc.id)
	w.time += 25 * Clock.HOUR
	Offers.hour(w, defs)
	if pc.ai.has("promise") or Social.opinion(w, tamsin.id, pc.id) >= before:
		return "a day with no work should break the promise and cost regard"
	if not _events(w, "promise_broken").any(func(e): return e.who[0] == pc.id):
		return "the broken promise should be recorded"
	# Kept: work on it.
	Offers.make(w, defs, tamsin, offer)
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	before = Social.opinion(w, tamsin.id, pc.id)
	Building.add_labour(w, defs, pc, plan, Clock.HOUR)
	Offers.hour(w, defs)
	return "" if not pc.ai.has("promise") and Social.opinion(w, tamsin.id, pc.id) > before else "an hour's work on it keeps the word"


func a_torch_lights_and_burns_away() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if Commands.apply(w, defs, {"type": "light", "item": "torch"}) == "":
		return "no torch, no light"
	Inventory.add(pc.inventory, "torch", 2)
	w.ledger_change("torch", 2)
	var err := Commands.apply(w, defs, {"type": "light", "item": "torch"})
	if err != "":
		return err
	if Light.lit(w, pc).is_empty() or Inventory.count(pc.inventory, "torch") != 1:
		return "lighting a torch spends it and lights you: %s, %d left" % [Light.lit(w, pc), Inventory.count(pc.inventory, "torch")]
	var hours: float = defs.get_def("items", "torch").light.hours
	w.time += int(hours * Clock.HOUR) + 1
	if not Light.lit(w, pc).is_empty():
		return "a torch burns out after %s hours" % hours
	Commands.apply(w, defs, {"type": "light", "item": "torch"})
	if Commands.apply(w, defs, {"type": "douse"}) != "" or not Light.lit(w, pc).is_empty():
		return "dousing puts it out"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## 1.6 (ask_leash; the designer: "wendra has something to ask and is following us forever, that behaviour should leash"):
## the player walks on, always six tiles ahead: they give it up within Offers.CHASE and a bit, not far from where they
## set out, and nobody else takes it up for Offers.QUIET. Standing still again after that, they come and ask.
func nobody_follows_you_for_ever_to_ask() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 60.0
	hale.pos = pc.pos + Vector2i(4, 0)
	hale.action = null
	hale.ai["next_think"] = 0
	hale.ai["idle_until"] = 0
	w.time += 3 * Clock.HOUR
	var at := 0
	var from := Vector2i.ZERO
	var most := 0
	var far := 0
	for i in 150:
		for n in defs.ids("needs"):
			hale.needs[n] = 100.0
			pc.needs[n] = 100.0
		if String(hale.ai.get("goal", "")) == "offer":
			if at == 0:
				from = hale.pos
			at += 1
			most = maxi(most, at)
			far = maxi(far, maxi(absi(hale.pos.x - from.x), absi(hale.pos.y - from.y)))
			for d in [Vector2i(-6, 0), Vector2i(-6, 3), Vector2i(0, 6), Vector2i(0, -6), Vector2i(6, 0)]:   # on ahead of them, westward while there is ground
				if w.map.walkable(hale.pos + d) and w.structure_at(hale.pos + d) == null:
					pc.pos = hale.pos + d
					break
		Sim.run(w, defs, Clock.MINUTE)
		if pc.ai.has("offer"):
			return "(caught up with the player after %d minutes)" % at
	print("  Hale was after the player %d minutes, %d tiles" % [most, far])
	if most == 0:
		return "Hale should have set out to ask"
	if most > Offers.CHASE / Clock.MINUTE + 15:
		return "Hale should have given it up: %d minutes, %d tiles" % [most, far]
	if hale.ai.has("asking") or w.time >= int(pc.ai.get("offer_quiet", 0)) and most < 2:
		return "and it should be let go of: %s" % [hale.ai.get("asking")]
	w.time = int(pc.ai.offer_quiet) + 1
	return "" if not Offers.candidates(w, defs, hale).is_empty() or w.time % Clock.DAY > 18 * Clock.HOUR or maxi(absi(hale.pos.x - pc.pos.x), absi(hale.pos.y - pc.pos.y)) > Offers.NEAR else "later on Hale may ask again"


## 1.7 (no_lessons_toggle; the designer: "add a toggle to auto-reject offers of teaching ... toggle off by default. Make
## sure there's a toast, dont silently reject, and auto reject doesn't avoid the rep penalty"): off, an offer waits; on,
## a lesson is turned down at once, at the same cost and put to rest after three; any other offer still waits; a save
## keeps the switch.
func lessons_turned_down_for_you() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.opinions[Vector2i(hale.id, pc.id)] = 60.0
	hale.pos = pc.pos + Vector2i(1, 0)
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	if not pc.ai.has("offer"):
		return "off to begin with: the offer waits for an answer"
	Commands.apply(w, defs, {"type": "answer", "accept": false})
	var by_hand: float = 60.0 - Social.opinion(w, hale.id, pc.id)
	if int(w.events[-1].data.get("auto", 0)) != 0:
		return "turned down by hand isn't said to be the switch's"
	if Commands.apply(w, defs, {"type": "no_lessons", "on": true}) != "":
		return "the switch turns on"
	var was := Social.opinion(w, hale.id, pc.id)
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	if pc.ai.has("offer") or hale.ai.has("commit"):
		return "on: turned down at once (%s)" % [pc.ai.get("offer")]
	var said: Dictionary = w.events[-1]
	if String(said.kind) != "offer_declined" or int(said.data.get("auto", 0)) != 1 or String(said.data.skill) != "construction":
		return "and told, for the toast: %s" % [said]
	if not is_equal_approx(was - Social.opinion(w, hale.id, pc.id), by_hand) or by_hand <= 0.0:
		return "at the same cost: %s by hand, %s by the switch" % [by_hand, was - Social.opinion(w, hale.id, pc.id)]
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	if not Offers.resting(w, hale, "teach:construction"):
		return "the third time running, they let it be for a while"
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "2026-01-02T00:00:00Z"))), defs).world
	if not w2.pc_entity().ai.has("no_lessons"):
		return "a save keeps the switch"
	Offers.make(w, defs, hale, {"what": "learn", "skill": "construction", "key": "skill:construction"})
	if not pc.ai.has("offer"):
		return "any other offer still waits for an answer"
	Commands.apply(w, defs, {"type": "answer", "accept": false})
	Commands.apply(w, defs, {"type": "no_lessons", "on": false})
	Offers.make(w, defs, hale, {"what": "teach", "skill": "construction"})
	return "" if pc.ai.has("offer") else "off again: the offer waits"


## 1.7 (sleepers_not_asked): what's new, and keeping apart, asked of someone asleep: no; awake: as ever.
func nobody_asleep_is_asked() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.action = {"type": "sleep", "since": w.time, "forced": false}
	for cmd in [{"type": "ask_news", "of": hale.id}, {"type": "keep_apart", "of": hale.id}, {"type": "ask_lore", "of": hale.id}]:
		if Commands.apply(w, defs, cmd) != "Hale is asleep.":
			return "%s of a sleeper: \"%s\"" % [cmd.type, Commands.apply(w, defs, cmd)]
	hale.action = null
	var why: String = Commands.apply(w, defs, {"type": "ask_news", "of": hale.id})
	return "" if why == "" else "awake, asked what's new: \"%s\"" % why
