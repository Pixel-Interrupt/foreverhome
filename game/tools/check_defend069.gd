extends SceneTree
## Defending pact partners, and levies (0.69 "Fealty": sim/systems/defend.gd, read through
## pacts.gd). A village under a pact refuses a band: each village bound to it is called on (its
## protector, its allies, the villages it protects: a levy). An NPC head answers by nature, regard,
## duty, the odds and the walk, and really sends people (a trip band of kind "defend"); they walk
## there and count: in the clash off the player's eyes, in the live fight in the bubble. The player
## is petitioned when they head a village called on: "I'll come" there in time is a live fight
## (a band only told of is made people), late is a broken word; a levy refused is a broken word at
## once, and twice ends the pact. A save mid-march goes on exactly; the player's world loads and
## answers.
##   godot --headless --path game --script res://tools/check_defend069.gd -- [--playtest /abs/world18.json] [--only name]
## tests/test_defend069.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Social := preload("res://sim/systems/social.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Defend := preload("res://sim/systems/defend.gd")
const Link := preload("res://sim/systems/pacts.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const PLAIN := ["steady", "curious"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["no_pacts_no_calls", "an_ally_attacked_sends_and_they_count_off_screen", "fighters_sent_arrive_and_fight_live",
			"ill_come_in_time_is_a_live_fight", "just_visiting_the_band_is_real_and_fights", "ill_come_late_is_a_broken_word", "a_levy_refused_breaks_the_word_twice_ends_it",
			"an_npc_levy_is_answered_by_nature", "npc_heads_answer_by_nature", "a_band_gone_first_breaks_no_word",
			"a_save_mid_march_goes_on_exactly", "the_words", "on_the_playtest_world"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 5 * 60)   # (the tiers worked out once)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _run(w: World, hours: int, until := Callable(), also := []) -> bool:
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well([w.pc_entity()] + also)
		if until.is_valid() and until.call():
			return true
	return false


func _run_minutes(w: World, minutes: int, until := Callable()) -> bool:
	for m in minutes:
		Sim.run(w, defs, 60)
		if until.is_valid() and until.call():
			return true
	return false


func _problems(w: World, known := []) -> String:
	var p := []
	for x in Invariants.check(w, defs):
		p.append(x)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	p = p.filter(func(x): return not known.has(x))
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _band(w: World, place: String) -> Dictionary:
	for on in Story.state(w, place).get("on", []):
		if on.has("g") or on.has("told"):
			return on
	return {}


func _head(w: World, place: String):
	return Trouble.decider(w, defs, place)


## The head of `place` given a nature and a regard for `of`'s head.
func _lean(w: World, place: String, traits: Array, regard: float, of: String) -> void:
	var h = _head(w, place)
	var o = _head(w, of)
	h.ai["traits"] = traits.duplicate()
	if o != null and o != h:
		Social.shift(w, h.id, o.id, regard - Social.opinion(w, h.id, o.id))


## Worth a band to `place`, a band of `n` camped against it.
func _camp(w: World, place: String, n := 3) -> Dictionary:
	var st = Places.stores(w, defs, Places.area(w, place))[0]
	Inventory.add(st.storage, "coin", 200)
	w.ledger_change("coin", 200)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, place, "greedy", {"n": n}):
		return {}
	var on := _band(w, place)
	on["nature"] = PLAIN.duplicate()
	return on


## The band's demand refused by the place's own head (not the player's: Story.answered as a head
## does), the strike put `hours` after: [on] or [why].
func _refuse_away(w: World, place: String, hours := 10, n := 3) -> Array:
	var on := _camp(w, place, n)
	if on.is_empty():
		return ["a band should come to %s" % place]
	var s := Story.state(w, place)
	var p := {}
	for it in s.next.duplicate():
		if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
			p = it.p
			s.next.erase(it)
	if p.is_empty():
		return ["the band's demand should be on its way"]
	p["place"] = place
	Story.answered(w, defs, p, "refuse")
	_later(w, place, on, hours)
	return [on]


## The strike moved to `hours` from now (and the calls' warning with it): the check's own clock.
func _later(w: World, place: String, on: Dictionary, hours: int) -> void:
	on["strike"] = (w.time / Clock.HOUR + hours) * Clock.HOUR
	for c in Defend.calls_for(w, place, int(on.id)):
		c["at"] = int(on.strike)


func _call(w: World, place: String, on: Dictionary, d: String) -> Dictionary:
	for c in Defend.calls_for(w, place, int(on.id)):
		if String(c.d) == d:
			return c
	return {}


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


# --- scenarios --------------------------------------------------------------------------------

func no_pacts_no_calls() -> String:
	var w := _world()
	var r := _refuse_away(w, "eastmere")
	if r.size() == 1 and r[0] is String:
		return r[0]
	if not Defend.calls(w).is_empty():
		return "no pacts, nobody called: %s" % [Defend.calls(w)]
	if not Link.all(w).is_empty():
		return "no pacts in a fresh world"
	return _problems(w)


func an_ally_attacked_sends_and_they_count_off_screen() -> String:
	var w := _world()
	var pact := Link.make(w, defs, "alliance", "brackenford", "eastmere", 0, false, "check")
	if pact.is_empty():
		return "an alliance should be made"
	_lean(w, "brackenford", ["bold", "caring"], 60.0, "eastmere")
	_head(w, "eastmere").ai["traits"] = ["timid", "curious"]   # (stays home: the clash is the point)
	var t0 := w.time
	var r := _refuse_away(w, "eastmere")
	if r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var c := _call(w, "eastmere", on, "brackenford")
	if c.is_empty():
		return "the ally should be called on (%s)" % [Defend.calls(w)]
	if String(c.k) != "ally" or not String(c.ans) in ["send", "come"] or c.ids.is_empty():
		return "a bold friendly head answers and sends people: %s" % [c]
	var sent: Array = c.ids.duplicate()
	var g = w.entities.get(int(c.tg))
	if not Trip.is_trip(g) or String(Trip.state(g).k) != "defend" or String(Trip.state(g).stage) != "out":
		return "they set out as a band (%s)" % [Trip.state(g) if g != null else null]
	print("  (%s answered %s: %d going, about %dh; they strike in %dh)" % [_head(w, "brackenford").name, c.ans, sent.size(),
			Defend.hours_away(w, defs, "brackenford", "eastmere", sent.map(func(id): return w.entities[id])), Defend.hours_left(w, c)])
	if not _run(w, 9, func(): return int(c.there) == 1):
		return "they should be there before the strike (%s)" % [Trip.state(g)]
	for id in sent:
		var e = w.entities[id]
		if e.tier == 1 or Combat_dist(e.pos, Defend.spot(w, defs, "eastmere")) > 12:
			return "%s should stand at eastmere, off the eyes (tier %d, %s)" % [e.name, e.tier, e.pos]
	if _events(w, "defend_there", t0).is_empty():
		return "word that they're there"
	var clash := [{}]
	_run(w, 12, func():
		var cs := _events(w, "clash", t0).filter(func(ev): return String(ev.data.place) == "eastmere")
		if not cs.is_empty():
			clash[0] = cs[0]
			return true
		return false)
	if clash[0].is_empty():
		return "the band should strike eastmere"
	print("  (the clash: %s)" % [EventText.told(clash[0], w, defs)])
	if int(clash[0].data.help) < sent.size():
		return "the clash counts those sent (help %d of %d)" % [int(clash[0].data.help), sent.size()]
	if _events(w, "defend_kept", t0).is_empty() or _events(w, "word_kept", t0).is_empty():
		return "a word kept (%s)" % [_events(w, "defend_failed", t0)]
	if int(pact.standing) <= 0:
		return "the pact stands the better for it (%d)" % int(pact.standing)
	_run(w, 2)
	if not Defend.calls(w).is_empty():
		return "the band gone, the calls close"
	if Trip.is_trip(g) and g.alive:
		return "the band sent goes home"
	var over := _events(w, "trip_over", t0).filter(func(ev): return String(ev.data.get("k", "")) == "defend")
	if over.is_empty() or String(over[0].data.outcome) != "kept":
		return "the trip's end says they kept their word (%s)" % [over]
	return _problems(w)


func Combat_dist(a, b) -> int:
	if a == null or b == null:
		return 1 << 20
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func fighters_sent_arrive_and_fight_live() -> String:
	var w := _world()
	Link.make(w, defs, "alliance", "homestead", "brackenford", 0, false, "check")
	_lean(w, "brackenford", ["bold", "caring"], 70.0, "homestead")
	var on := _camp(w, "homestead")
	if on.is_empty() or not on.has("g"):
		return "a band seen at home"
	if not _run(w, 40, func(): return w.pc_entity().ai.has("petition")):
		return "the band's demand should come"
	var t0 := w.time
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "refusing should work"
	var c := _call(w, "homestead", on, "brackenford")
	if c.is_empty() or c.ids.is_empty():
		return "the ally answers and sends (%s)" % [c]
	_later(w, "homestead", on, 10)
	var sent: Array = c.ids.duplicate()
	if not _run(w, 9, func(): return int(c.there) == 1):
		return "they should reach home before the strike (%s)" % [Trip.state(w.entities.get(int(c.tg)))]
	for id in sent:
		if w.entities[id].tier != 1:
			return "those come to home stand in the bubble"
	var band: Array = on.members.duplicate()
	var fought := [false]
	_run(w, 12, func(): return String(on.get("stage", "")) == "raiding" or not Story.state(w, "homestead").on.has(on))
	_run_minutes(w, 240, func():
		for id in sent:
			var e = w.entities[id]
			if e.alive and not e.combat.is_empty() and int(e.combat.get("target", -1)) in band:
				fought[0] = true
				return true
		return false)
	if not fought[0]:
		return "a sent fighter should fight the band live"
	if _events(w, "defend_kept", t0).is_empty():
		return "a word kept"
	return _problems(w)


## Brackenford (an ally of the player's home) refuses a band told of; the player is called on.
func _called_away(w: World, k: String) -> Array:
	if k == "levy":
		Link.make(w, defs, "protection", "brackenford", "homestead", 10, false, "check")
	else:
		Link.make(w, defs, "alliance", "homestead", "brackenford", 0, false, "check")
	_head(w, "brackenford").ai["traits"] = ["timid", "curious"]
	var r := _refuse_away(w, "brackenford", 8)
	if r[0] is String:
		return r
	var on: Dictionary = r[0]
	if not bool(on.get("told", false)):
		return ["off the player's eyes, a band told of"]
	var pet: Dictionary = w.pc_entity().ai.get("petition", {})
	if String(pet.get("kind", "")) != "defend":
		return ["the player heads home: the call comes as a petition (%s)" % [pet]]
	var c := Defend.by_id(w, int(pet.call))
	if String(c.k) != k:
		return ["called %s (%s)" % [k, c.k]]
	var opts: Array = Petitions.options(w, defs, pet)
	if opts.map(func(o): return String(o.id)) != ["send", "come", "refuse"]:
		return ["the card's answers: %s" % [opts]]
	return [on, c]


func ill_come_in_time_is_a_live_fight() -> String:
	var w := _world()
	var r := _called_away(w, "ally")
	if r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var c: Dictionary = r[1]
	var t0 := w.time
	if _go(w, {"type": "defend", "call": int(c.id), "choice": "come", "ids": []}) != "":
		return "I'll come should be answered"
	if w.pc_entity().ai.has("petition"):
		return "answered, the card comes down"
	var pc := w.pc_entity()
	pc.pos = Defend.spot(w, defs, "brackenford")   # (the walk there, quickly: the check's own legs)
	pc.action = null
	_run_minutes(w, 2)
	if int(c.pct) != 1:
		return "there in time"
	if on.has("told") or not on.has("g"):
		return "the band told of is people now (%s)" % [on.keys()]
	var band: Array = on.members.duplicate()
	# (the band may still be on the bubble's edge, 40 tiles out: give it the walk in, an hour at most,
	# or till an hour past its strike when its camp lies further out: it sets off at the strike)
	var walk := maxi(60, (int(on.get("strike", w.time)) - w.time) / Clock.MINUTE + 60)
	_run_minutes(w, walk, func(): return band.all(func(id): return w.entities[id].tier == 1))
	if band.any(func(id): return w.entities[id].tier != 1):
		return "the band in sight"
	_run(w, 12, func(): return String(on.get("stage", "")) == "raiding" or not Story.state(w, "brackenford").on.has(on), [])
	if String(on.get("stage", "")) != "raiding" and Story.state(w, "brackenford").on.has(on):
		return "the band should strike (%s)" % [on.stage]
	var kept := _events(w, "defend_kept", t0)
	if kept.is_empty() or not kept[0].who.has(w.pc):
		return "the player there: a word kept (%s)" % [kept]
	var raiding := band.filter(func(id): return w.entities[id].alive and w.entities[id].ai.has("raid") and w.entities[id].tier == 1)
	if raiding.is_empty() and Story.state(w, "brackenford").on.has(on):
		return "a live raid in sight"
	return _problems(w)


## 1.5 (told_band_seen; the designer, at an ally's village): an ally's fighters wait at a village a told band has come for,
## and the player walks in, called on by nobody: the band is people within the hour, and its strike is a fight.
func just_visiting_the_band_is_real_and_fights() -> String:
	var w := _world()
	Link.make(w, defs, "alliance", "brackenford", "eastmere", 0, false, "check")
	_lean(w, "brackenford", ["bold", "caring"], 60.0, "eastmere")
	_head(w, "eastmere").ai["traits"] = ["timid", "curious"]
	var t0 := w.time
	var r := _refuse_away(w, "eastmere")
	if r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var c := _call(w, "eastmere", on, "brackenford")
	if c.is_empty() or c.ids.is_empty():
		return "the ally answers and sends (%s)" % [c]
	var sent: Array = c.ids.duplicate()
	if not _run(w, 9, func(): return int(c.there) == 1):
		return "they should be there before the strike"
	if not bool(on.get("told", false)):
		return "nobody there to see: still told of"
	for id in sent:   # (a new world's people have no weapons, and the unarmed run)
		Inventory.add(w.entities[id].inventory, "club", 1)
		w.ledger_change("club", 1)
	_later(w, "eastmere", on, 5)
	var n: int = int(on.n)
	var pc := w.pc_entity()
	pc.pos = Defend.spot(w, defs, "eastmere")
	pc.action = null
	_run_minutes(w, 61, func(): return not on.has("told"))
	if on.has("told") or on.get("members", []).size() != n:
		return "within the hour the band is people (%s)" % [on]
	var band: Array = on.members.duplicate()
	for id in band:
		if Combat_dist(w.entities[id].pos, pc.pos) < 12:
			return "its camp stands off from the village, not at the player's feet"
	var fought := [false]
	_run(w, 12, func(): return String(on.get("stage", "")) != "raid")
	_run_minutes(w, 240, func():
		for id in sent:
			var e = w.entities[id]
			if e.alive and not e.combat.is_empty() and int(e.combat.get("target", -1)) in band:
				fought[0] = true
				return true
		return false)
	if not _events(w, "clash", t0).is_empty():
		return "nothing settled by the numbers with the player there: %s" % [_events(w, "clash", t0)]
	if not fought[0]:
		return "those sent fight the band before the player's eyes (%s)" % [on]
	return _problems(w)


func ill_come_late_is_a_broken_word() -> String:
	var w := _world()
	var r := _called_away(w, "ally")
	if r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var c: Dictionary = r[1]
	var pact: Dictionary = Link.between(w, "homestead", "brackenford")
	var t0 := w.time
	if _go(w, {"type": "defend", "call": int(c.id), "choice": "come", "ids": []}) != "":
		return "I'll come should be answered"
	_run(w, 12, func(): return not _events(w, "clash", t0).is_empty())   # (the player stays home)
	var failed := _events(w, "defend_failed", t0)
	if failed.is_empty() or String(failed[0].data.why) != "late":
		return "said they'd come and didn't: late (%s)" % [failed]
	if _events(w, "word_broken", t0).is_empty() or int(pact.get("broken", 0)) != 1:
		return "the word broken on the pact (%s)" % [pact]
	if not EventText.told(failed[0], w, defs).contains("too late"):
		return "words: %s" % EventText.told(failed[0], w, defs)
	return _problems(w)


func a_levy_refused_breaks_the_word_twice_ends_it() -> String:
	var w := _world()
	var r := _called_away(w, "levy")
	if r[0] is String:
		return r[0]
	var c: Dictionary = r[1]
	var pact: Dictionary = Link.between(w, "homestead", "brackenford")
	var opts: Array = Petitions.options(w, defs, w.pc_entity().ai.petition)
	if String(opts[2].label) != "Refuse the levy":
		return "the levy's own words (%s)" % [opts[2]]
	var t0 := w.time
	if _go(w, {"type": "defend", "call": int(c.id), "choice": "refuse", "ids": []}) != "":
		return "refusing should work"
	var failed := _events(w, "defend_failed", t0)
	if failed.is_empty() or String(failed[0].data.why) != "refused" or String(failed[0].data.k) != "levy":
		return "a levy refused is a word broken at once (%s)" % [failed]
	if int(pact.get("broken", 0)) != 1 or not Link.all(w).has(pact):
		return "once broken, the pact holds (%s)" % [pact]
	_run(w, 14, func(): return Story.state(w, "brackenford").on.is_empty())
	_run(w, 2)
	var t1 := w.time
	var r2 := _refuse_away(w, "brackenford", 8)
	if r2[0] is String:
		return r2[0]
	var pet: Dictionary = w.pc_entity().ai.get("petition", {})
	if String(pet.get("kind", "")) != "defend":
		return "called again (%s)" % [pet]
	_go(w, {"type": "defend", "call": int(pet.call), "choice": "refuse", "ids": []})
	# (only this pact: the villages' heads make pacts of their own among themselves meanwhile)
	if Link.all(w).has(pact) or not Link.between(w, "homestead", "brackenford").is_empty():
		return "twice broken ends the pact (%s)" % [Link.all(w)]
	var ended := _events(w, "pact_ended", t1).filter(func(ev): return int(ev.data.pact) == int(pact.id))
	if ended.is_empty() or String(ended[0].data.why) != "broken":
		return "ended broken (%s)" % [ended]
	if Grudges.between(w, _head(w, "brackenford").id, w.pc).is_empty():
		return "the wronged head holds it against them (a grudge)"
	return _problems(w)


func an_npc_levy_is_answered_by_nature() -> String:
	for traits in [["bold", "caring"], ["timid", "lazy"]]:
		var w := _world()
		Link.make(w, defs, "protection", "brackenford", "eastmere", 10, false, "check")
		_lean(w, "eastmere", traits, 60.0 if traits[0] == "bold" else -30.0, "brackenford")
		_head(w, "brackenford").ai["traits"] = ["timid", "curious"]
		var t0 := w.time
		var r := _refuse_away(w, "brackenford", 8)
		if r[0] is String:
			return r[0]
		var c := _call(w, "brackenford", r[0], "eastmere")
		if c.is_empty() or String(c.k) != "levy":
			return "the protected village owes its protector a levy (%s)" % [Defend.calls(w)]
		print("  (%s, %s: %s, %d going)" % [_head(w, "eastmere").name, traits[0], c.ans, c.ids.size()])
		if traits[0] == "bold":
			if not String(c.ans) in ["send", "come"] or c.ids.is_empty() or not Trip.is_trip(w.entities.get(int(c.tg))):
				return "a bold head who thinks well of its protector sends the levy (%s)" % [c]
		else:
			if String(c.ans) != "refuse" or _events(w, "word_broken", t0).is_empty():
				return "a timid head who thinks ill of its protector refuses, and the word is broken (%s)" % [c]
		var msg := _problems(w)
		if msg != "":
			return msg
	return ""


func npc_heads_answer_by_nature() -> String:
	var w := _world()
	Link.make(w, defs, "alliance", "brackenford", "eastmere", 0, false, "check")
	_head(w, "eastmere").ai["traits"] = ["timid", "curious"]
	var on := _camp(w, "eastmere")
	on["strike"] = w.time + 10 * Clock.HOUR
	var c := {"id": 999, "p": "eastmere", "on": int(on.id), "nm": "a band", "n": 3, "t": w.time, "at": int(on.strike), "d": "brackenford",
			"k": "ally", "pact": 1, "ans": "", "hd": -1, "ids": [], "tg": -1, "there": 0, "pc": 0, "pct": 0, "res": ""}
	var h = _head(w, "brackenford")
	var spare: Array = Defend.sendable(w, defs, "brackenford").filter(func(e): return e != h)
	var ws := {}
	for t in [["bold", "curious"], ["steady", "curious"], ["timid", "curious"]]:
		h.ai["traits"] = t
		ws[t[0]] = Defend.will(w, defs, c, h, spare)
	print("  (will: bold %.2f, steady %.2f, timid %.2f)" % [ws.bold, ws.steady, ws.timid])
	if not (ws.bold > ws.steady and ws.steady > ws.timid):
		return "the bold readier than the steady, the steady than the timid (%s)" % [ws]
	h.ai["traits"] = ["steady", "curious"]
	var o = _head(w, "eastmere")
	var base := Defend.will(w, defs, c, h, spare)
	Social.shift(w, h.id, o.id, 50.0)
	if Defend.will(w, defs, c, h, spare) <= base:
		return "regard for the head under attack makes them readier"
	var c_late := c.duplicate(true)
	c_late["at"] = w.time + Clock.HOUR
	if Defend.will(w, defs, c_late, h, spare) >= Defend.will(w, defs, c, h, spare):
		return "a call they can't reach in time weighs less"
	var c_levy := c.duplicate(true)
	c_levy["k"] = "protector"
	if Defend.will(w, defs, c_levy, h, spare) <= Defend.will(w, defs, c, h, spare):
		return "a protector's duty weighs more than an ally's"
	if Defend.will(w, defs, c, h, []) > -99.0:
		return "nobody to send: no going"
	# their choices, with the draw: the timid and ill-disposed refuse; the bold come themselves
	h.ai["traits"] = ["timid", "lazy"]
	Social.shift(w, h.id, o.id, -100.0)
	if String(Defend.npc_choice(w, defs, c, h).choice) != "refuse":
		return "a timid head who thinks ill of them refuses"
	h.ai["traits"] = ["bold", "caring"]
	Social.shift(w, h.id, o.id, 160.0)
	var pick := Defend.npc_choice(w, defs, c, h)
	if not String(pick.choice) in ["come", "send"] or pick.ids.is_empty():
		return "a bold head who thinks well of them goes, with people (%s)" % [pick]
	return ""


func a_band_gone_first_breaks_no_word() -> String:
	var w := _world()
	var r := _called_away(w, "ally")
	if r[0] is String:
		return r[0]
	var on: Dictionary = r[0]
	var c: Dictionary = r[1]
	var t0 := w.time
	_go(w, {"type": "defend", "call": int(c.id), "choice": "come", "ids": []})
	Story.broken_by_day(w, defs, "brackenford", on, "scattered")   # (beaten by day before it struck)
	_run(w, 2)
	if not _events(w, "defend_failed", t0).is_empty() or not _events(w, "word_broken", t0).is_empty():
		return "a band that never struck breaks nobody's word"
	if not Defend.calls(w).is_empty():
		return "the calls close"
	return _problems(w)


func a_save_mid_march_goes_on_exactly() -> String:
	var w := _world()
	Link.make(w, defs, "alliance", "brackenford", "eastmere", 0, false, "check")
	_lean(w, "brackenford", ["bold", "caring"], 60.0, "eastmere")
	_head(w, "eastmere").ai["traits"] = ["timid", "curious"]
	var r := _refuse_away(w, "eastmere")
	if r[0] is String:
		return r[0]
	var c := _call(w, "eastmere", r[0], "brackenford")
	if c.is_empty() or c.ids.is_empty():
		return "the ally sends"
	_run(w, 1)
	var g = w.entities.get(int(c.tg))
	if not Trip.is_trip(g) or String(Trip.state(g).stage) != "out":
		return "mid-march (%s)" % [Trip.state(g) if g != null else null]
	var w2 := _reload(w)
	if w2 == null:
		return "the save should load"
	if _json(w) != _json(w2):
		return "the loaded world is the saved one"
	for i in 14:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	if _json(w) != _json(w2):
		return "the loaded world goes on exactly as the saved one"
	if _events(w, "defend_kept").is_empty():
		return "and they get there and keep their word"
	return _problems(w2)


func the_words() -> String:
	var w := _world()
	var r := _called_away(w, "levy")
	if r[0] is String:
		return r[0]
	var pet: Dictionary = w.pc_entity().ai.petition
	var words := Petitions.words(w, defs, pet)
	print("  (%s)" % words)
	if not words.contains("levy") or not words.contains("strike in"):
		return "the card says the levy and the time left: %s" % words
	var page := Help.text("pacts", defs)
	if not page.contains("Send fighters") or not page.contains("I'll come"):
		return "Help: pacts"
	for ev in [{"kind": "defend_called", "who": [], "t": 0, "data": {"p": "brackenford", "d": "homestead", "k": "levy", "nm": "a band", "n": 3}},
			{"kind": "defend_answered", "who": [w.pc], "t": 0, "data": {"p": "brackenford", "d": "homestead", "choice": "send", "n": 2, "h": 3}},
			{"kind": "defend_kept", "who": [w.pc], "t": 0, "data": {"p": "brackenford", "d": "homestead", "nm": "a band"}},
			{"kind": "defend_failed", "who": [w.pc], "t": 0, "data": {"p": "brackenford", "d": "homestead", "k": "levy", "why": "refused"}}]:
		var t := EventText.told(ev, w, defs)
		if t == "" or t.contains("defend_"):
			return "words for %s: %s" % [ev.kind, t]
	return ""


func on_the_playtest_world() -> String:
	var path := playtest if playtest != "" else ProjectSettings.globalize_path("res://").path_join("../build/logs/phone/world18.json")
	if not FileAccess.file_exists(path):
		print("  (no playtest world at %s: skipped)" % path)
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "the player's world should load"
	var w: World = r.world
	w._defs = defs
	w.checks = true
	var known := Invariants.check(w, defs)
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	if not Link.all(w).is_empty():
		return "an older world has no pacts"
	var near := ""
	var best := 1 << 30
	for p in w.map.places:
		var pid := String(p.id)
		if pid == home or Places.is_group_home(pid) or Places.members(w, pid).size() < 2 or Places.stores(w, defs, Places.area(w, pid)).is_empty():
			continue
		var d := Combat_dist(Places.area(w, pid).get_center(), Places.area(w, home).get_center())
		if d < best:
			best = d
			near = pid
	if near == "" or home == "":
		return "a neighbour to the player's home"
	Link.make(w, defs, "alliance", home, near, 0, false, "check")
	var r2 := _refuse_away(w, near, 8)
	if r2[0] is String:
		return r2[0]
	var c := _call(w, near, r2[0], home)
	if c.is_empty():
		return "the player's home is called on (%s)" % [Defend.calls(w)]
	var head = _head(w, home)
	print("  (world18: %s heads %s; %s called; %s)" % [head.name if head != null else "-", home, near,
			("a card to the player: " + Petitions.words(w, defs, pc.ai.petition)) if pc.ai.has("petition") else "answered: %s" % c.ans])
	if head == pc and String(pc.ai.get("petition", {}).get("kind", "")) != "defend":
		return "the player heads home: a card"
	if pc.ai.has("petition"):
		_go(w, {"type": "defend", "call": int(c.id), "choice": "send", "ids": Defend.default_picks(w, defs, c)})
	_run(w, 12)
	var w2 := _reload(w)
	if w2 == null:
		return "saves and loads"
	return _problems(w, known)
