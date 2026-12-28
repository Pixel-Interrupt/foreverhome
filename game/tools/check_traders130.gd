extends SceneTree
## 1.3 (neighbour_traders; the designer: "When villagers from neighbouring villages (as opposed to
## off map) come to trade, more often than not I can never find them"): a village past the far radius
## (tier 3, lived a day at a time) but within a round's reach of the player's village sent its trader,
## and the round was settled at once from tier 3: called, traded, and home again in the same instant
## (every call in the designer's save had round_set, round_called, and round_back at one second).
## Now a far trader coming to the player's village is lifted to tier 2 (Rounds._on_the_road) and walks
## over, waits by the store, and walks home; every other far round, and any in the day step, is still
## settled at once.
## Lifted, they still left early: they wandered toward their own home while waiting (AI._idle walks
## one's home ground), and went home to their own bed at dusk (the night's sleep, 0.45, beat the
## wait's 0.44; out of the bubble the walk's end set them down there at once). Now the wait is
## the errand's word, scored as a promise (Rounds.STAY_SCORE 0.55): they keep their place by the store
## for the whole of it, awake; a need at its second stage still comes first, met where they are
## (AI.away: their pack, the stream, a fire near, never home's store, well, or bed); a reload carries on.
## tests/test_traders130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_traders130.gd [-- <name> ...] [--playtest <world.json>]
## `--playtest` (with no names, or `the_designers_world`): the designer's world (pull-1,
## "Mirandel of erivass in current save"): a neighbour's trader sent to the player's village turns up
## and waits.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

var defs: Defs
var far := ""    # a village past the far radius, within a round's reach of the player's
var other := ""  # another village within that village's reach
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--playtest" and i + 1 < args.size():
			playtest = args[i + 1]
			i += 2
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["a_far_trader_walks_to_the_player", "a_trader_in_need_sees_to_it_and_comes_back", "a_reload_mid_wait_carries_on",
			"the_player_away_mid_wait", "other_far_rounds_settle_at_once", "the_day_step_settles_at_once", "the_designers_world"]:
		if not only.is_empty() and not name in only:
			continue
		if playtest != "" and only.is_empty() and name != "the_designers_world":
			continue
		if playtest == "" and name == "the_designers_world":
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A made world with a village `far` past the far radius (and its hysteresis) from the player's
## village but within REACH of it, its people in tier 3; "" when the seed has none.
func _world(p_seed: int) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w.checks = true
	w._defs = defs
	far = ""
	other = ""
	var hm: Dictionary = Rounds.home_market(w, defs)
	if hm.is_empty():
		return w
	var least: float = Tier3.radius(defs) + float(defs.config.tiers.get("far_hysteresis", 0)) + 6.0
	var ms: Array = Rounds.markets(w, defs)
	for m in ms:
		var d: float = (m.mid as Vector2).distance_to(hm.mid)
		if d > least and d < Rounds.REACH - 6.0:
			for o in ms:
				if o.id != m.id and (o.mid as Vector2).distance_to(m.mid) <= Rounds.REACH:
					far = String(m.id)
					other = String(o.id)
					break
		if far != "":
			break
	if far != "":
		Sim.run(w, defs, 2 * Clock.HOUR)   # (the tiers settle)
	return w


func _found() -> World:
	for s in [5, 7, 11, 13, 17, 19, 23]:
		var w := _world(s)
		if far != "":
			var c = Rounds.carrier(w, defs, far)
			if c != null and c.tier >= 3:
				return w
	return null


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.slice(since).filter(func(ev): return String(ev.kind) == kind)


func _ok_world(w: World) -> String:
	var errs = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + str(Array(errs).slice(0, 3))


## Sends `far`'s trader from tier 3 to the player's village; "" and the carrier in `out.c`, else why not.
func _send(w: World, out: Dictionary) -> String:
	var hm: Dictionary = Rounds.home_market(w, defs)
	var c = Rounds.carrier(w, defs, far)
	if c == null:
		return "%s has nobody to send" % far
	if not Rounds._set_out(w, defs, c, far, String(hm.id), "sell"):
		return "%s's trader didn't set out for the player's village" % far
	Rounds._on_the_road(w, defs, c, String(hm.id), hm, false)
	if not c.ai.has("round"):
		return "the round was settled at once (%s)" % far
	if c.tier != 2:
		return "the trader is in tier %d, not walking" % c.tier
	out["c"] = c
	return ""


## The round followed an hour at a time until it is over (or 4 days): when they called, the spot they
## were sent to wait at (the market stall, else the fullest store's side) and when the wait ends
## (`leave`); of the wait's hours, how many they were by the spot and awake; the furthest they were
## from it (looked at `per` times an hour); when the round was over. `hook` (if valid) is called `per`
## times in each hour of the wait with (w, c, the wait's hours done, the part of this hour) and may
## return [w, c] to carry on with (a reload).
func _follow(w: World, c, since: int, hook := Callable(), per := 1) -> Dictionary:
	var hm: Dictionary = Rounds.home_market(w, defs)
	var st := {"start": c.pos, "t0": w.time, "called": -1, "at": Vector2i(hm.mid), "leave": 0, "waiting": 0, "near": 0, "awake": 0, "furthest": 0.0,
			"hours": 0, "w": w, "c": c, "after": -1}
	var hours := 0
	while c.ai.has("round") and hours < 4 * 24:
		for k in per:
			Sim.run(w, defs, Clock.HOUR / per)
			if int(st.called) >= 0 and c.ai.has("round") and w.time <= int(st.leave):
				st.furthest = maxf(float(st.furthest), Vector2(c.pos).distance_to(Vector2(st.at)))
				if hook.is_valid():
					var got = hook.call(w, c, int(st.waiting), k)
					if got is Array:
						w = got[0]
						c = got[1]
						st.w = w
						st.c = c
		hours += 1
		if int(st.called) < 0 and not _events(w, "round_called", since).is_empty():
			st.called = hours
			if c.ai.has("round"):
				st.at = Vector2i(int(c.ai.round.x), int(c.ai.round.y))
				st.leave = int(c.ai.round.get("leave", 0))
		if int(st.called) >= 0 and c.ai.has("round") and w.time <= int(st.leave):
			st.waiting = int(st.waiting) + 1
			if Vector2(c.pos).distance_to(Vector2(st.at)) <= 8.0:
				st.near = int(st.near) + 1
			if c.action == null or String(c.action.type) != "sleep":
				st.awake = int(st.awake) + 1
		elif int(st.called) >= 0 and int(st.after) < 0 and w.time > int(st.leave):
			st.after = hours
	st.hours = hours
	return st


func _say(st: Dictionary, label: String) -> void:
	print("   %s -> the player's (%s): %.0f tiles; called at hour %d, a wait of %d hours (%d by the store, %d awake, at most %.0f tiles off), over at hour %d" % [
			far, label, Vector2(st.start).distance_to(Vector2(st.at)), int(st.called), int(st.waiting), int(st.near), int(st.awake), float(st.furthest), int(st.hours)])


## What every followed round must show: it walked over, waited out its time, and went home after,
## inside the round's deadline.
func _walked_and_home(st: Dictionary) -> String:
	var w: World = st.w
	var c = st.c
	if int(st.called) < 0:
		return "never called at the player's village"
	if int(st.called) < 2:
		return "called %d hours after setting out from %.0f tiles off: it didn't walk" % [int(st.called), Vector2(st.start).distance_to(Vector2(st.at))]
	if c.ai.has("round"):
		return "still out after %d hours" % int(st.hours)
	if not w.events.any(func(ev): return String(ev.kind) == "round_back" and int(ev.t) >= int(st.t0) and not ev.who.is_empty() and int(ev.who[0]) == c.id):
		return "no round_back"   # (by the trader and time: a reload's world has its own log)
	if int(st.waiting) < Rounds.STAY_HOURS - 1:
		return "waited %d hours (STAY_HOURS %d)" % [int(st.waiting), Rounds.STAY_HOURS]
	if int(st.after) < 0 or int(st.hours) <= int(st.after):
		return "home in the hour the wait ended (at hour %d): it didn't walk back" % int(st.hours)
	if int(st.hours) * Clock.HOUR > Rounds.DEADLINE:
		return "took %d hours, past the deadline" % int(st.hours)
	return ""


## A far village's trader, sent to the player's village from tier 3, is lifted, walks over, calls
## (round_called) later than it set out, waits by the store for the whole of its wait (STAY_HOURS),
## awake, and goes home (round_back) after that, inside the round's deadline.
## (1.3: the wait is measured to its `leave`, as the trader is told it, and every hour of it must find
## them by the store and awake. It had counted every hour from the call to round_back, with
## three-quarters of them by the store: a night's sleep there after the wait counted as waiting.)
func a_far_trader_walks_to_the_player() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var since := w.events.size()
	var out := {}
	var why := _send(w, out)
	if why != "":
		return why
	var st := _follow(w, out.c, since)
	_say(st, "left alone")
	why = _walked_and_home(st)
	if why != "":
		return why
	if int(st.near) < int(st.waiting):
		return "by the store only %d of %d waiting hours" % [int(st.near), int(st.waiting)]
	if int(st.awake) < int(st.waiting):
		return "awake only %d of %d waiting hours: the player can't trade with them asleep" % [int(st.awake), int(st.waiting)]
	return _ok_world(w)


## A trader waiting by the player's store who falls weak with thirst (a need's second stage: over the
## wait's word) goes to drink where they are (not home's well, a day off), and comes back to the
## store to wait out the rest. Their pack has nothing to drink, so they must walk to water.
func a_trader_in_need_sees_to_it_and_comes_back() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var since := w.events.size()
	var out := {}
	var why := _send(w, out)
	if why != "":
		return why
	var c = out.c
	for st0 in c.inventory.duplicate():   # (nothing to drink in the pack)
		if float(defs.get_def("items", Inventory.key_item(String(st0.item))).get("properties", {}).get("hydration", 0.0)) > 0.0:
			var gone := Inventory.take(c.inventory, String(st0.item), int(st0.qty))
			w.ledger_change(String(st0.item), -int(gone.get("qty", 0)))
	var log := {"thirsty_at": -1, "drank_at": -1, "away": 0, "back_after": 0}
	var hook := func(_w, e, hour: int, part: int):
		var off: bool = Vector2(e.pos).distance_to(Vector2(int(e.ai.round.x), int(e.ai.round.y))) > 8.0
		if hour == 2 and part == 0 and int(log.thirsty_at) < 0:
			e.needs["water"] = 35.0   # (weak from thirst)
			log.thirsty_at = hour
		elif int(log.thirsty_at) >= 0:
			if int(log.drank_at) < 0 and float(e.needs.water) > 40.0:   # (out of weak: thirsty only, under the wait's word again)
				log.drank_at = hour
			if off:
				log.away = int(log.away) + 1
			elif int(log.drank_at) >= 0 and int(log.away) > 0:
				log.back_after = int(log.back_after) + 1
		return null
	var st := _follow(w, c, since, hook, 6)
	_say(st, "thirsty at the wait's hour 2")
	print("   drank by the wait's hour %d; %d ten-minute looks of the wait away from the store; %d back by it after" % [int(log.drank_at), int(log.away), int(log.back_after)])
	why = _walked_and_home(st)
	if why != "":
		return why
	if int(log.drank_at) < 0:
		return "never drank (water %.0f)" % float(c.needs.water)
	if float(st.furthest) > float(AI.FAR_NEAR):
		return "went %.0f tiles from the store to drink: home's well, not the water near" % float(st.furthest)
	if int(log.away) == 0:
		return "never left the store to drink (the pack had nothing to drink)"
	if int(log.back_after) < 12:
		return "back by the store only %d ten-minute looks after drinking" % int(log.back_after)
	if int(log.away) > 18:
		return "away from the store %d ten-minute looks of the wait" % int(log.away)
	if int(st.near) < int(st.waiting) - 1:
		return "by the store only %d of %d waiting hours" % [int(st.near), int(st.waiting)]
	return _ok_world(w)


## A save and load in the middle of the wait (its third hour): the trader is still waiting by the store
## with the same end to the wait, waits it out there, and walks home.
func a_reload_mid_wait_carries_on() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var since := w.events.size()
	var out := {}
	var why := _send(w, out)
	if why != "":
		return why
	var log := {"reloaded": false, "error": ""}
	var hook := func(w0, e, hour: int, _part: int):
		if hour != 3:
			return null
		var r0: Dictionary = e.ai.round.duplicate(true)
		var d := Codec.to_dict(w0, defs, "1.3-check")
		var res := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
		if res.get("world") == null:
			log.error = "didn't load: %s" % res.get("error", "")
			return null
		var w2: World = res.world
		w2.checks = true
		w2._defs = defs
		var e2 = w2.entities.get(e.id)
		if e2 == null or not e2.ai.has("round"):
			log.error = "the trader's round was lost in the save"
			return null
		for k in ["stage", "leave", "x", "y", "from", "to", "until"]:
			if str(e2.ai.round.get(k)) != str(r0.get(k)):
				log.error = "the round's %s changed in the save: %s, was %s" % [k, e2.ai.round.get(k), r0.get(k)]
		log.reloaded = true
		return [w2, e2]
	var st := _follow(w, out.c, since, hook)
	_say(st, "reloaded at the wait's hour 3")
	if log.error != "":
		return log.error
	if not log.reloaded:
		return "never reloaded"
	why = _walked_and_home(st)
	if why != "":
		return why
	if int(st.near) < int(st.waiting):
		return "by the store only %d of %d waiting hours" % [int(st.near), int(st.waiting)]
	if int(st.awake) < int(st.waiting):
		return "awake only %d of %d waiting hours" % [int(st.awake), int(st.waiting)]
	return _ok_world(st.w)


## The player walks off for two hours of the wait (out of the bubble: the trader waits on an hour at a
## time, as while the player sleeps and the bubble closes in) and comes back: the trader is still by
## the store, waiting.
func the_player_away_mid_wait() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var since := w.events.size()
	var out := {}
	var why := _send(w, out)
	if why != "":
		return why
	var log := {"was": Vector2i(-1, -1), "tier": 1, "error": "", "back_at": Vector2(-1, -1)}
	var hook := func(w0, e, hour: int, _part: int):
		var pc = w0.pc_entity()
		if hour == 2 and log.was.x < 0:
			log.was = pc.pos
			for off in [Vector2i(150, 0), Vector2i(-150, 0), Vector2i(0, 150), Vector2i(0, -150), Vector2i(110, 110), Vector2i(-110, -110)]:
				var p: Vector2i = pc.pos + off
				if w0.map.in_bounds(p) and w0.map.walkable(p) and Vector2(p).distance_to(Vector2(e.pos)) > 120.0:
					pc.pos = p
					break
			if pc.pos == log.was:
				log.error = "nowhere to walk off to"
		elif hour == 3:
			log.tier = maxi(int(log.tier), e.tier)
		elif hour == 4 and pc.pos != log.was and log.was.x >= 0:
			pc.pos = log.was
		elif hour == 5 and log.back_at.x < 0:
			log.back_at = Vector2(e.pos)
		return null
	var st := _follow(w, out.c, since, hook)
	_say(st, "the player away the wait's hours 2-4")
	if log.error != "":
		return log.error
	if int(log.tier) < 2:
		return "the trader stayed in the bubble with the player away (tier %d)" % int(log.tier)
	print("   in tier %d while the player was away; back in the bubble %.0f tiles from the store" % [int(log.tier), log.back_at.distance_to(Vector2(st.at))])
	why = _walked_and_home(st)
	if why != "":
		return why
	if int(st.near) < int(st.waiting):
		return "by the store only %d of %d waiting hours (back in the bubble %.0f tiles off)" % [int(st.near), int(st.waiting), log.back_at.distance_to(Vector2(st.at))]
	return _ok_world(st.w)


## A far trader sent anywhere but the player's village is still settled at once from tier 3.
func other_far_rounds_settle_at_once() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var c = Rounds.carrier(w, defs, far)
	if not Rounds._set_out(w, defs, c, far, other, "sell"):
		return "%s's trader didn't set out for %s" % [far, other]
	Rounds._on_the_road(w, defs, c, other, Rounds.home_market(w, defs), false)
	if c.ai.has("round"):
		return "a far round to %s wasn't settled at once (tier %d)" % [other, c.tier]
	return _ok_world(w)


## In the day step (`abstract`), even a round to the player's village is settled at once.
func the_day_step_settles_at_once() -> String:
	var w := _found()
	if w == null:
		return "no seed has a village in tier 3 within a round's reach of the player's"
	var hm: Dictionary = Rounds.home_market(w, defs)
	var c = Rounds.carrier(w, defs, far)
	if not Rounds._set_out(w, defs, c, far, String(hm.id), "sell"):
		return "%s's trader didn't set out" % far
	Rounds._on_the_road(w, defs, c, String(hm.id), hm, true)
	if c.ai.has("round"):
		return "a round in the day step wasn't settled at once"
	return _ok_world(w)


## `--playtest <world.json>`: the designer's world. Erivass (whose trader Mirandel the designer could
## never find), else the nearest village past the far radius within a round's reach of the player's,
## sends its trader to the player's village: they walk over, wait by the store, awake, and walk home.
func the_designers_world() -> String:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(playtest))
	if not raw is Dictionary:
		return "can't read %s" % playtest
	var d := Codec.from_dict(raw, defs)
	if d.get("world") == null:
		return "didn't load: %s" % d.get("error", "")
	var w: World = d.world
	w._defs = defs
	var hm: Dictionary = Rounds.home_market(w, defs)
	if hm.is_empty():
		return "the player's village isn't a market"
	far = ""
	var least: float = Tier3.radius(defs) + float(defs.config.tiers.get("far_hysteresis", 0))
	var best := 1e9
	var lines := []
	for m in Rounds.markets(w, defs):
		var dd: float = (m.mid as Vector2).distance_to(hm.mid)
		var cr = Rounds.carrier(w, defs, String(m.id))
		lines.append("%s %.0f tiles, carrier %s (tier %s)" % [m.id, dd, cr.name if cr != null else "none", str(cr.tier) if cr != null else "-"])
		if dd <= Rounds.REACH and cr != null and (String(m.id) == "erivass" or (far != "erivass" and dd > least and dd < best)):
			far = String(m.id)
			best = dd
	print("   the villages: %s" % "; ".join(lines))
	if far == "":
		return "no village with a trader in a round's reach of the player's"
	var c = Rounds.carrier(w, defs, far)
	print("   %s's trader: %s, tier %d, %s" % [far, c.name, c.tier, Clock.hour(w.time)])
	var since := w.events.size()
	var probs_before: int = Array(Invariants.check(w, defs)).size()
	if not Rounds._set_out(w, defs, c, far, String(hm.id), "sell"):
		return "%s's trader didn't set out for the player's village" % far
	Rounds._on_the_road(w, defs, c, String(hm.id), hm, false)
	if not c.ai.has("round"):
		return "the round was settled at once"
	var log := {"pc_was": -1.0, "tiers": {}}
	var hook := func(w0, e, _hour: int, _part: int):   # (the player at home by the store, looking for them, as the designer was)
		var pc = w0.pc_entity()
		var at := Vector2i(int(e.ai.round.x), int(e.ai.round.y))
		if float(log.pc_was) < 0.0:
			log.pc_was = Vector2(pc.pos).distance_to(Vector2(at))
			var p: Vector2i = Places.free_beside(w0, Rect2i(at + Vector2i(4, 0), Vector2i.ONE), at)
			if p.x >= 0:
				pc.pos = p
		log.tiers[e.tier] = int(log.tiers.get(e.tier, 0)) + 1
		return null
	var st := _follow(w, c, since, hook)
	_say(st, "the designer's world")
	print("   the player was %.0f tiles from the store at the call, put by it; the trader's tiers through the wait (hours): %s" % [float(log.pc_was), log.tiers])
	if not log.tiers.has(1):
		return "the trader was never in the bubble with the player by the store"
	var why := _walked_and_home(st)
	if why != "":
		return why
	if int(st.near) < int(st.waiting) or int(st.awake) < int(st.waiting):
		return "by the store %d and awake %d of %d waiting hours" % [int(st.near), int(st.awake), int(st.waiting)]
	var probs: Array = Invariants.check(w, defs)
	if probs.size() > probs_before:
		return "invariants after: %s" % [probs.slice(0, 3)]
	return ""
