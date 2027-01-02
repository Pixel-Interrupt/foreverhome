extends SceneTree
## 0.78 Culture War: draw, borders, and a village taken in (sim/systems/culture.gd; docs/ROADMAP.md
## "## 0.78 Culture War"). A village's draw from each of its five parts; the border creeping out and
## falling back; a head choosing to take a village in or let it be (an enclave); the smaller one's
## head rebelling (a feud with no regard lost over it) or yielding (a quarter: each of its people
## stays or leaves, those at odds with the bigger one's ways leave); the player's own choices, both
## ways round, and the player's village taken in (parity); the warning news; breaking away (by draw,
## and by its people turning); the benefits (wolves and camps kept out, settlers' choice, traders,
## pacts, the land, renown); a save and a reload; and, with `--playtest <world.json>`, 30 days of the
## designer's world by the day step, with what each village's border did and what it cost.
## tests/test_culture078.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Social := preload("res://sim/systems/social.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Far := preload("res://sim/systems/far.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Land := preload("res://sim/systems/land.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-06T00:00:00Z"
const KINDS := ["border_near", "let_be", "eat_chosen", "rebelled", "rebellion_over", "absorbed", "left_quarter", "stayed_quarter", "broke_away", "border_grew"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["draw_from_each_factor", "reach_grows_and_shrinks", "let_be_is_an_enclave", "eaten_and_yielding_is_a_quarter",
			"misfits_leave_a_quarter", "rebelling_is_a_feud_without_regard_lost", "a_rebellion_ends", "the_player_chooses_as_head",
			"the_player_village_eaten", "warning_news", "breaking_away_by_draw", "breaking_away_when_turned", "wolves_kept_out",
			"camps_kept_out", "settlers_choose_the_draw", "traders_call_oftener", "pacts_land_and_renown", "save_and_load",
			"help_and_words", "on_the_playtest_world"]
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


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 60)
	w.time += (Culture.FIRST_DAYS + 1) * Clock.DAY   # (past a new world's grace: only the clock is read)
	return w


func _pe(w: World, pid: String):
	return Trouble.place_entity(w, pid)


func _st(w: World, pid: String) -> Dictionary:
	var pe = _pe(w, pid)
	if not pe.ai.has(Culture.KEY):
		pe.ai[Culture.KEY] = {}
	return pe.ai[Culture.KEY]


## A's draw and reach set, and B's: the pair's choices read these.
func _setdraw(w: World, pid: String, d: int, r: int) -> void:
	var st := _st(w, pid)
	st["d"] = d
	st["w"] = d
	st["r"] = r
	Culture.touch()


## The hermitage (Maud, an NPC) far the bigger, its border round the homestead; the homestead led by
## Hale (an NPC) unless `player_heads`.
func _pair(w: World, player_heads := false) -> void:
	_setdraw(w, "hermitage", 140, 70)
	_setdraw(w, "homestead", 20, 4)
	if not player_heads:
		_pe(w, "homestead").ai["head"] = _named(w, "Hale").id


func _named(w: World, n: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and String(e.name) == n:
			return e
	return null


func _nature(e, traits: Array) -> void:
	e.ai["traits"] = traits


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.slice(since).filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _lived(w: World) -> Dictionary:
	var out := {}
	for pl in w.map.places:
		var f := Culture.people(w, String(pl.id))
		if not f.is_empty():
			out[String(pl.id)] = f
	return out


func _answer(w: World, choice: String) -> String:
	return Commands.apply(w, defs, {"type": "petition", "choice": choice})


# --- the draw and the border ------------------------------------------------------------------------

func draw_from_each_factor() -> String:
	var w := _world()
	var pid := "homestead"
	var folk := Culture.people(w, pid)
	var base: Array = Culture.parts(w, defs, pid, folk)
	print("  homestead: %s (people, kinds, wealth, food, plantings)" % [base])
	var more: Array = Culture.parts(w, defs, pid, folk + [folk[0], folk[0]])
	if float(more[0]) != float(base[0]) + 2.0 * Culture.PER_HEAD:
		return "two more people add %d: %s -> %s" % [2 * Culture.PER_HEAD, base[0], more[0]]
	var area := Places.area(w, pid)
	var spot := Vector2i(-1, -1)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := Vector2i(x, y)
			if spot.x < 0 and w.map.walkable(p) and w.structure_at(p) == null and w.structure_at(p + Vector2i(1, 0)) == null and w.structure_at(p + Vector2i(0, 1)) == null and w.structure_at(p + Vector2i(1, 1)) == null:
				spot = p
	var kinds_before := float(base[1])
	var new_kind := ""
	for t in ["well", "forge", "drying_rack", "shrine", "standing_torch"]:
		var have := false
		for s in Places.in_area(w, area):
			if String(s.type) == t:
				have = true
		if not have and defs.has("structures", t):
			new_kind = t
			break
	w.add_structure(defs, new_kind, spot)
	var k2: Array = Culture.parts(w, defs, pid, folk)
	if float(k2[1]) <= kinds_before:
		return "a new kind of building (%s) adds to kinds: %s -> %s" % [new_kind, kinds_before, k2[1]]
	Culture.note_wealth(w, pid, 16000.0)
	var wl: Array = Culture.parts(w, defs, pid, folk)
	if float(wl[2]) <= float(k2[2]):
		return "wealth adds: %s -> %s" % [k2[2], wl[2]]
	var st = Places.fullest_store(w, defs, area)
	Inventory.add(st.storage, "dried_meat", 120)
	w.ledger_change("dried_meat", 120)
	var fd: Array = Culture.parts(w, defs, pid, folk)
	if float(fd[3]) <= float(wl[3]):
		return "food laid by adds: %s -> %s" % [wl[3], fd[3]]
	var field := ""
	for sid in defs.ids("structures"):
		if preload("res://sim/systems/farming.gd").is_field(defs, {"type": sid}):
			field = sid
			break
	var fspot := spot + Vector2i(3, 0)
	while w.structure_at(fspot) != null or not w.map.walkable(fspot):
		fspot += Vector2i(0, 1)
	w.add_structure(defs, field, fspot)
	var pl: Array = Culture.parts(w, defs, pid, folk)
	if float(pl[4]) != float(fd[4]) + Culture.PER_PLANTING:
		return "a field adds %.1f to plantings: %s -> %s" % [Culture.PER_PLANTING, fd[4], pl[4]]
	print("  after: %s; each part capped at %s; reach = round(%.2f x draw) tiles, at most %d" % [pl, Culture.MOSTS, Culture.REACH_PER_DRAW, Culture.REACH_MOST])
	for d in [0, 20, 50, 100, 140]:
		if Culture.target_reach(d) != mini(Culture.REACH_MOST, roundi(Culture.REACH_PER_DRAW * d)):
			return "the reach formula at %d" % d
	return _problems(w)


func reach_grows_and_shrinks() -> String:
	var w := _world()
	var pid := "homestead"
	Culture.note_wealth(w, pid, 64000.0)
	var st = Places.fullest_store(w, defs, Places.area(w, pid))
	Inventory.add(st.storage, "dried_meat", 300)
	w.ledger_change("dried_meat", 300)
	var rs := []
	for i in 12:
		Culture.day(w, defs)
		rs.append(Culture.reach(w, pid))
	var want := Culture.target_reach(Culture.draw(w, pid))
	print("  draw %d, wanting %d tiles: %s" % [Culture.draw(w, pid), want, rs])
	for i in rs.size():
		var was: int = 0 if i == 0 else int(rs[i - 1])
		if int(rs[i]) - was > Culture.GROW_A_DAY or int(rs[i]) > want:
			return "grows at most %d a day, to its draw's reach: %s" % [Culture.GROW_A_DAY, rs]
	if int(rs[-1]) != want:
		return "reaches its draw's reach in time: %s, want %d" % [rs, want]
	var b := Culture.border(w, pid)
	if b != Places.area(w, pid).grow(want).intersection(Rect2i(0, 0, w.map.width, w.map.height)):
		return "the border is the ground grown by the reach: %s" % b
	Inventory.take(st.storage, "dried_meat", 300)
	w.ledger_change("dried_meat", -300)
	Culture.note_wealth(w, pid, 0.0)
	# 1.7 (village_stutter): the draw is worked out once in DRAW_DAYS days, the border creeping between
	var had := Culture.draw(w, pid)
	while Clock.day(w.time + Clock.DAY) % Culture.DRAW_DAYS != 0:
		w.time += Clock.DAY
		Culture.day(w, defs)
		if Culture.draw(w, pid) != had or Culture.reach(w, pid) != int(rs[-1]):
			return "weighed between its days: draw %d, was %d" % [Culture.draw(w, pid), had]
	w.time += Clock.DAY
	var down := []
	for i in 4:
		Culture.day(w, defs)
		down.append(Culture.reach(w, pid))
	var low := Culture.target_reach(Culture.draw(w, pid))
	print("  stores emptied: draw %d, wanting %d: %s" % [Culture.draw(w, pid), low, down])
	if int(down[0]) != maxi(low, int(rs[-1]) - Culture.SHRINK_A_DAY):
		return "falls back %d a day: %s -> %s" % [Culture.SHRINK_A_DAY, rs[-1], down]
	if Culture.trend(w, pid) >= 0:
		return "the trend says falling"
	return _problems(w)


# --- eat or let be ----------------------------------------------------------------------------------

func let_be_is_an_enclave() -> String:
	var w := _world()
	_pair(w)
	var maud = Trouble.decider(w, defs, "hermitage")
	_nature(maud, ["caring", "timid"])
	var ew: Dictionary = Culture.eat_weigh(w, defs, "hermitage", "homestead")
	print("  cover %.2f; the hermitage's head weighs eating: %s" % [Culture.cover(w, "hermitage", "homestead"), ew])
	if bool(ew.yes):
		return "a caring, timid head lets them be"
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if _events(w, "let_be", n0).is_empty():
		return "let be: %s" % [w.events.slice(n0).map(func(e): return e.kind)]
	if Culture.enclave_in(w, "homestead") != "hermitage" or not Culture.status(w, "homestead").begins_with("Let be"):
		return "an enclave: %s" % Culture.status(w, "homestead")
	for i in 3:
		Culture.day(w, defs)
	if Culture.reach(w, "homestead") != 0 or Culture.border(w, "homestead") != Places.area(w, "homestead"):
		return "an enclave's border is tight round its own buildings: %d" % Culture.reach(w, "homestead")
	_setdraw(w, "hermitage", 140, 70)
	var n1: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if not _events(w, "eat_chosen", n1).is_empty() or not _events(w, "let_be", n1).is_empty():
		return "not asked again while let be"
	print("  " + EventText.sentence(_events(w, "let_be", n0)[0], w, defs))
	return _problems(w)


func eaten_and_yielding_is_a_quarter() -> String:
	var w := _world()
	_pair(w)
	var maud = Trouble.decider(w, defs, "hermitage")
	var hale = _named(w, "Hale")
	_nature(maud, ["ambitious", "bold"])
	_nature(hale, ["timid", "caring"])
	var yw: Dictionary = Culture.yield_weigh(w, defs, "hermitage", "homestead")
	print("  eat: %s; yield: %s" % [Culture.eat_weigh(w, defs, "hermitage", "homestead"), yw])
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if _events(w, "eat_chosen", n0).is_empty():
		return "an ambitious, bold head takes them in"
	if Culture.quarter_of(w, "homestead") != "hermitage":
		return "a timid head yields: %s" % [w.events.slice(n0).map(func(e): return e.kind)]
	if Trouble.decider(w, defs, "homestead") != maud:
		return "the quarter is led by the other village's head"
	if not Culture.status(w, "homestead").begins_with("A quarter of"):
		return "status: %s" % Culture.status(w, "homestead")
	if Culture.reach(w, "homestead") != 0 or Culture.border(w, "homestead") != Places.area(w, "homestead"):
		return "a quarter has no border of its own"
	# the player lived there: asked to stay or leave
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != "culture" or String(p.get("k", "")) != "stay":
		return "the player is asked to stay or leave: %s" % [p]
	var why := _answer(w, "stay")
	if why != "" or _events(w, "stayed_quarter", n0).is_empty():
		return "staying: %s" % why
	var bh = Trouble.decider(w, defs, "brackenford")
	var refusal: String = Pacts.ask_refusal(w, defs, bh, "ally", "homestead", 0)
	if not refusal.contains("quarter"):
		return "a quarter makes no pacts of its own: '%s' (asker %s of %s, quarter_of %s)" % [refusal, bh.name if bh else "-", Places.home_id(w, bh) if bh else "", Culture.quarter_of(w, "homestead")]
	print("  " + EventText.sentence(_events(w, "absorbed", n0)[0], w, defs))
	return _problems(w)


func misfits_leave_a_quarter() -> String:
	var w := _world()
	_pair(w)
	_nature(Trouble.decider(w, defs, "hermitage"), ["ambitious", "bold"])
	var hale = _named(w, "Hale")
	var tamsin = _named(w, "Tamsin")
	_nature(hale, ["timid", "caring"])
	_pe(w, "hermitage").ai[Bent.KEY] = {"magic": 2000}
	tamsin.ai[Bent.VIEW] = {"anti_magic": 2000}
	hale.ai[Bent.VIEW] = {"magic": 1500}
	Bent._rev += 1
	var ft := float(Bent.fit_to(w, defs, tamsin, "hermitage"))
	var fh := float(Bent.fit_to(w, defs, hale, "hermitage"))
	print("  fit to the hermitage's ways: Tamsin %.2f, Hale %.2f" % [ft, fh])
	if ft >= Culture.MISFIT_LEAVE or fh < Culture.MISFIT_LEAVE:
		return "the set-up: one at odds, one at home with them"
	var bed_at: String = Culture.leave_for(w, defs, tamsin, "hermitage", "homestead")
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if Culture.quarter_of(w, "homestead") != "hermitage":
		return "taken in"
	var left := _events(w, "left_quarter", n0)
	if bed_at == "":
		print("  (no village with a bed free: nobody can leave)")
		return _problems(w)
	if left.size() != 1 or int(left[0].who[0]) != tamsin.id or Places.home_id(w, tamsin) != bed_at:
		return "the misfit leaves for %s: %s" % [bed_at, left]
	if Places.home_id(w, hale) != "homestead":
		return "the one at home with their ways stays"
	print("  " + EventText.sentence(left[0], w, defs))
	return _problems(w)


func rebelling_is_a_feud_without_regard_lost() -> String:
	var w := _world()
	_pair(w)
	var maud = Trouble.decider(w, defs, "hermitage")
	var hale = _named(w, "Hale")
	_nature(maud, ["ambitious", "bold"])
	_nature(hale, ["bold", "ambitious"])
	print("  yield: %s" % [Culture.yield_weigh(w, defs, "hermitage", "homestead")])
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if Culture.rebelling(w, "homestead") != "hermitage" or _events(w, "rebelled", n0).is_empty():
		return "a bold head rebels: %s" % [w.events.slice(n0).map(func(e): return e.kind)]
	if not Culture.feuding(w, "hermitage", "homestead") or not Culture.feuding(w, "homestead", "hermitage"):
		return "a feud both ways"
	if Grudges.between(w, hale.id, maud.id).is_empty() or Grudges.between(w, maud.id, hale.id).is_empty():
		return "grudges both ways (Trouble's grudges carry the feud)"
	if not Culture.status(w, "homestead").begins_with("Rebelling"):
		return "status: %s" % Culture.status(w, "homestead")
	# a raid in the feud costs no regard; the same raid by someone else does
	var tamsin = _named(w, "Tamsin")
	var before := Social.opinion(w, tamsin.id, maud.id)
	Raids._robbed(w, defs, maud, "homestead", {"roots": 3})
	var after := Social.opinion(w, tamsin.id, maud.id)
	var bree = _named(w, "Bree")
	var b0 := Social.opinion(w, tamsin.id, bree.id)
	Raids._robbed(w, defs, bree, "homestead", {"roots": 3})
	var b1 := Social.opinion(w, tamsin.id, bree.id)
	print("  Tamsin of Maud, robbed in the feud: %.0f -> %.0f; of Bree, robbed outside it: %.0f -> %.0f" % [before, after, b0, b1])
	if after != before or b1 >= b0:
		return "no regard lost in the feud, lost outside it"
	return _problems(w)


func a_rebellion_ends() -> String:
	# won: the rebel's head, beaten, re-weighs and yields
	var w := _world()
	_pair(w)
	var maud = Trouble.decider(w, defs, "hermitage")
	var hale = _named(w, "Hale")
	_nature(maud, ["ambitious", "bold"])
	_nature(hale, ["bold", "ambitious"])
	Culture._pairs(w, defs, _lived(w))
	if Culture.rebelling(w, "homestead") == "":
		return "the set-up: rebelling"
	_nature(hale, ["timid", "caring"])   # (beaten, and the fight gone out of them)
	w.time += Clock.HOUR
	w.record("raided", [maud.id], {"place": "hermitage", "from": "homestead", "taken": {"roots": 2}}, false)
	var n0: int = w.events.size()
	Culture._rebellions(w, defs, _lived(w))
	var over := _events(w, "rebellion_over", n0)
	if over.is_empty() or String(over[0].data.why) != "won" or Culture.quarter_of(w, "homestead") != "hermitage":
		return "a fight won brings them to yield: %s" % [w.events.slice(n0).map(func(e): return [e.kind, e.data])]
	print("  " + EventText.sentence(over[0], w, defs))
	# a pact ends it
	var w2 := _world()
	_pair(w2)
	_nature(Trouble.decider(w2, defs, "hermitage"), ["ambitious", "bold"])
	_nature(_named(w2, "Hale"), ["bold", "ambitious"])
	Culture._pairs(w2, defs, _lived(w2))
	var home_e = w2.entities.get(int(w2.homestead))
	if not home_e.ai.has("pacts"):
		home_e.ai["pacts"] = []
	home_e.ai.pacts.append({"id": 99, "kind": "alliance", "a": "hermitage", "b": "homestead", "tithe": 0, "since": w2.time, "coerced": false, "next_due": 0, "standing": 0, "broken": 0, "how": "allied"})
	var n1: int = w2.events.size()
	Culture._rebellions(w2, defs, _lived(w2))
	var o2 := _events(w2, "rebellion_over", n1)
	if o2.is_empty() or String(o2[0].data.why) != "pact" or Culture.rebelling(w2, "homestead") != "":
		return "a pact ends it"
	# the draw shifting ends it
	var w3 := _world()
	_pair(w3)
	_nature(Trouble.decider(w3, defs, "hermitage"), ["ambitious", "bold"])
	_nature(_named(w3, "Hale"), ["bold", "ambitious"])
	Culture._pairs(w3, defs, _lived(w3))
	_setdraw(w3, "hermitage", 25, 70)
	var n2: int = w3.events.size()
	Culture._rebellions(w3, defs, _lived(w3))
	var o3 := _events(w3, "rebellion_over", n2)
	if o3.is_empty() or String(o3[0].data.why) != "draw":
		return "the draw shifting ends it"
	print("  " + EventText.sentence(o3[0], w3, defs))
	return _problems(w)


# --- the player ----------------------------------------------------------------------------------------

func the_player_chooses_as_head() -> String:
	var w := _world()
	_setdraw(w, "homestead", 140, 70)
	_setdraw(w, "hermitage", 20, 4)
	if not Trouble.player_decides(w, defs, "homestead"):
		return "the set-up: the player heads the homestead"
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != "culture" or String(p.get("k", "")) != "eat":
		return "the player is asked: %s" % [p]
	var opts := Petitions.options(w, defs, p).map(func(o): return String(o.id))
	if opts != ["eat", "let_be"]:
		return "take them in, or let them be: %s" % [opts]
	print("  " + Petitions.words(w, defs, p) + " / " + Petitions.lapse_words(p))
	if _answer(w, "let_be") != "" or Culture.enclave_in(w, "hermitage") != "homestead":
		return "let be: an enclave"
	# again, a fortnight on, taking them in: Maud answers (timid: yields)
	var w2 := _world()
	_setdraw(w2, "homestead", 140, 70)
	_setdraw(w2, "hermitage", 20, 4)
	_nature(Trouble.decider(w2, defs, "hermitage"), ["timid", "caring"])
	Culture._pairs(w2, defs, _lived(w2))
	if _answer(w2, "eat") != "":
		return "taking them in"
	if Culture.quarter_of(w2, "hermitage") != "homestead" or not Trouble.player_decides(w2, defs, "hermitage"):
		return "the hermitage a quarter of the player's village, led by the player"
	# unanswered: let be
	var w3 := _world()
	_setdraw(w3, "homestead", 140, 70)
	_setdraw(w3, "hermitage", 20, 4)
	Culture._pairs(w3, defs, _lived(w3))
	w3.time += (Culture.PETITION_HOURS + 1) * Clock.HOUR
	Petitions.hour(w3, defs)
	if Culture.enclave_in(w3, "hermitage") != "homestead":
		return "left unanswered, they're let be: %s" % Culture.status(w3, "hermitage")
	return _problems(w)


func the_player_village_eaten() -> String:
	var w := _world()
	_pair(w, true)
	var maud = Trouble.decider(w, defs, "hermitage")
	_nature(maud, ["ambitious", "bold"])
	if not Trouble.player_decides(w, defs, "homestead"):
		return "the set-up: the player heads the homestead"
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("k", "")) != "yield":
		return "the player is asked to yield or rebel: %s" % [p]
	print("  " + Petitions.words(w, defs, p))
	if _answer(w, "rebel") != "" or Culture.rebelling(w, "homestead") != "hermitage":
		return "rebelling"
	# beaten in the feud: asked again
	w.time += Clock.HOUR
	w.record("raided", [maud.id], {"place": "hermitage", "from": "homestead", "taken": {"roots": 2}}, false)
	Culture._rebellions(w, defs, _lived(w))
	var p2: Dictionary = Petitions.pending(w)
	if String(p2.get("k", "")) != "yield" or int(p2.get("beaten", 0)) != 1:
		return "beaten, asked again: %s" % [p2]
	print("  " + Petitions.words(w, defs, p2))
	if _answer(w, "accept") != "" or Culture.quarter_of(w, "homestead") != "hermitage":
		return "yielding"
	var p3: Dictionary = Petitions.pending(w)
	if String(p3.get("k", "")) != "stay":
		return "then asked to stay or leave: %s" % [p3]
	var opts := Petitions.options(w, defs, p3)
	print("  " + Petitions.words(w, defs, p3) + " " + str(opts.map(func(o): return String(o.label))))
	var to := Culture.leave_for(w, defs, w.pc_entity(), "hermitage", "homestead")
	if to != "":
		if _answer(w, "leave") != "" or Places.home_id(w, w.pc_entity()) != to:
			return "leaving for %s" % to
		if _events(w, "left_quarter", n0).is_empty():
			return "the leaving recorded"
	else:
		print("  (nowhere with a bed: leaving can't be chosen)")
	return _problems(w)


func warning_news() -> String:
	var w := _world()
	_setdraw(w, "homestead", 140, 0)
	_setdraw(w, "hermitage", 20, 4)
	var r := 0
	while r < 50:
		_st(w, "homestead")["r"] = r
		var d := Culture.closes_in(w, "homestead", "hermitage")
		if d >= 1 and d <= Culture.WARN_DAYS:
			break
		r += 1
	print("  the homestead's reach %d: closes round the hermitage in %d days" % [r, Culture.closes_in(w, "homestead", "hermitage")])
	var n0: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	var near := _events(w, "border_near", n0)
	if near.is_empty():
		return "word comes before the border closes in"
	var maud = Trouble.decider(w, defs, "hermitage")
	var got := false
	for it in maud.ai.get("news", []):
		if String(it.k) == "border":
			got = true
			print("  " + NewsText.words(w, defs, it, maud))
	if not got:
		return "the hermitage's people hear of it"
	if not _events(w, "eat_chosen", n0).is_empty():
		return "no choice before it has closed in"
	var n1: int = w.events.size()
	Culture._pairs(w, defs, _lived(w))
	if not _events(w, "border_near", n1).is_empty():
		return "told once, not every day"
	return _problems(w)


# --- breaking away -----------------------------------------------------------------------------------

func _quarter(w: World) -> void:
	_pair(w)
	_nature(Trouble.decider(w, defs, "hermitage"), ["ambitious", "bold"])
	_nature(_named(w, "Hale"), ["timid", "caring"])
	Culture._pairs(w, defs, _lived(w))
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("k", "")) == "stay":
		_answer(w, "stay")


func breaking_away_by_draw() -> String:
	var w := _world()
	_quarter(w)
	if Culture.quarter_of(w, "homestead") != "hermitage":
		return "the set-up: a quarter"
	_setdraw(w, "homestead", 30, 0)
	_setdraw(w, "hermitage", 25, 70)
	var n0: int = w.events.size()
	Culture._quarters(w, defs, _lived(w))
	var bk := _events(w, "broke_away", n0)
	if bk.is_empty() or String(bk[0].data.why) != "draw" or Culture.quarter_of(w, "homestead") != "":
		return "breaks away when the bigger village's draw falls below its own"
	var lead = Trouble.decider(w, defs, "homestead")
	var best = null
	var bs := -INF
	var grown: Array = Culture.people(w, "homestead").filter(func(m): return Trouble._grown(w, defs, m))
	for m in grown:
		var s := float(Groups.standing(w, m.id, grown))
		if s > bs:
			bs = s
			best = m
	if lead != best:
		return "the most respected leads it out: %s, not %s" % [lead.name if lead else "-", best.name if best else "-"]
	print("  " + EventText.sentence(bk[0], w, defs) + " Status: " + Culture.status(w, "homestead"))
	return _problems(w)


func breaking_away_when_turned() -> String:
	var w := _world()
	_quarter(w)
	if Culture.quarter_of(w, "homestead") != "hermitage":
		return "the set-up: a quarter"
	var maud = Trouble.decider(w, defs, "hermitage")
	var n0: int = w.events.size()
	Culture._quarters(w, defs, _lived(w))
	if not _events(w, "broke_away", n0).is_empty():
		return "nothing breaks it while they don't mind"
	for m in Culture.people(w, "homestead"):
		if m.id != w.pc:
			Social.shift(w, m.id, maud.id, -60.0)
	Culture._quarters(w, defs, _lived(w))
	var bk := _events(w, "broke_away", n0)
	if bk.is_empty() or String(bk[0].data.why) != "turned":
		return "its people turning against the head breaks it away"
	print("  " + EventText.sentence(bk[0], w, defs))
	return _problems(w)


# --- the benefits --------------------------------------------------------------------------------------

func wolves_kept_out() -> String:
	var counts := []
	for r in [0, 50]:
		var w := _world(11)
		_setdraw(w, "homestead", 140, r)
		var inner := Places.area(w, "homestead").grow(22)   # half the reach, less a pack's spread
		var n := 0
		var inside := 0
		for i in 60:
			for a in Animals.spawn_pack(w, defs, "wolf"):
				n += 1
				if inner.has_point(a.pos):
					inside += 1
				Animals.remove(w, a)
		counts.append([r, n, inside])
	print("  wolves spawned about the player at home, [reach, packs' wolves, inside the border's inner half]: %s" % [counts])
	if int(counts[0][2]) == 0:
		return "the set-up: without a border, wolves come up where it would be"
	if int(counts[1][2]) != 0:
		return "none in the inner half of a border"
	if int(counts[1][1]) == 0:
		return "wolves still come up in the outer half of a big border"
	return ""


func camps_kept_out() -> String:
	var w := _world()
	var at: Vector2i = Places.area(w, "homestead").get_center() + Vector2i(0, -38)
	var party := []
	for i in 3:
		party.append(Duel.person(w, defs, "Camper%d" % i, at, [], "aggressive", "melee"))
	for e in party:
		e.ai["wandering"] = {"since": w.time, "from": "homestead"}
	if not Groups.found_band(w, defs, party):
		return "a band camps"
	var g = Groups.group_of(w, party[0])
	for e in party:
		e.tier = 2
	g.pos = Places.area(w, "homestead").get_center() + Vector2i(0, -40)
	_setdraw(w, "homestead", 20, 0)
	var feet := Groups.footprints(w, defs)
	var far_enough := not Groups.too_near(feet, g.pos, Groups.berth(defs, Groups.leader(w, g)))
	var before: bool = Groups.too_near_to_stay(w, defs, g)
	_setdraw(w, "homestead", 140, 50)
	var after: bool = Groups.too_near_to_stay(w, defs, g)
	print("  a camp %s: clear of the berth %s; moves on with no border %s, inside a 50-tile border %s" % [g.pos, far_enough, before, after])
	if far_enough and before:
		return "the set-up"
	if not after:
		return "a border grown round a camp moves it on"
	var spot := Groups.camp_spot(w, defs, Places.area(w, "homestead").get_center(), Vector2i(-1, -1), Groups.BERTH_PLAIN, true)
	if spot.x >= 0 and Culture.inside(w, spot):
		return "a new camp isn't pitched inside a border: %s" % spot
	return ""


func settlers_choose_the_draw() -> String:
	var w := _world()
	_setdraw(w, "brackenford", 30, 10)
	_setdraw(w, "eastmere", 90, 30)
	var order: Array = Culture.by_draw(w, ["brackenford", "homestead", "eastmere"])
	if order[0] != "eastmere":
		return "the village with most draw first: %s" % [order]
	if Culture.settle_mult(w, "eastmere") <= Culture.settle_mult(w, "brackenford") or Culture.settle_mult(w, "brackenford") <= Culture.SETTLE_LEAST:
		return "settlers come oftener where the draw is"
	# Far's migrant: of two places with room and food, the drawing one
	for pid in ["brackenford", "eastmere"]:
		var st = Places.fullest_store(w, defs, Places.area(w, pid))
		Inventory.add(st.storage, "dried_meat", 400)
		w.ledger_change("dried_meat", 400)
	var p: Dictionary = w.far.places[0]
	var n0: int = w.events.size()
	Far._migrant(w, defs, p)
	var j := _events(w, "joined", n0)
	print("  order %s; settle x%.2f / x%.2f; a far migrant joined %s" % [order, Culture.settle_mult(w, "brackenford"), Culture.settle_mult(w, "eastmere"),
			String(j[0].data.place) if not j.is_empty() else "nowhere"])
	if not j.is_empty() and String(j[0].data.place) != "eastmere" and Places.free_bed(w, defs, Places.area(w, "eastmere")).x >= 0:
		return "a far migrant settles where the draw is, with a bed there"
	# Moving: the draw pulls
	var e = _named(w, "Bree")
	if Culture.pull(w, "eastmere") <= Culture.pull(w, "brackenford"):
		return "people weighing a move are drawn to it"
	print("  Bree's pull toward Eastmere %.3f, ties to Brackenford +%.3f" % [Culture.pull(w, "eastmere"), Culture.pull(w, "brackenford")])
	return _problems(w)


func traders_call_oftener() -> String:
	var counts := []
	for d in [0, 140]:
		var w := _world(5)
		var home := Places.home_id(w, w.pc_entity())
		_setdraw(w, home, d, 0)
		w.rng.seed = 1234
		var n := 0
		for i in 400:
			w.far.trader = {}
			w.far.due = {}
			Far.day(w, defs, false)
			if not w.far.due.is_empty():
				n += 1
		counts.append([d, Culture.trader_mult(w), n])
	print("  [home's draw, x, traders setting out in 400 days]: %s" % [counts])
	if float(counts[1][1]) <= 1.0 or int(counts[1][2]) <= int(counts[0][2]):
		return "traders call oftener at a home with draw"
	return ""


func pacts_land_and_renown() -> String:
	var w := _world()
	_setdraw(w, "hermitage", 20, 0)
	_setdraw(w, "homestead", 20, 0)
	var off: Dictionary = Pacts.weigh(w, defs, "homestead", "hermitage", "ally", 0)
	_setdraw(w, "homestead", 140, 70)
	var on: Dictionary = Pacts.weigh(w, defs, "homestead", "hermitage", "ally", 0)
	print("  an alliance weighed: %.2f apart, %.2f within the border" % [float(off.score), float(on.score)])
	if float(on.score) - float(off.score) < Culture.PACT_LEAN - 0.001:
		return "within one another's border, pacts come easier"
	if Culture.heal_mult(w, "homestead") <= 1.0:
		return "the land within a wide border heals faster"
	# worked ground inside a border rests
	var c := Land.cell_of(w, defs, Places.area(w, "homestead").get_center())
	var pid := ""
	for k in defs.ids("processes"):
		if Land.wild(defs, k):
			pid = k
			break
	Land.draw(w, defs, pid, c, 10.0)
	var p0: float = Land.pressure(w, defs, pid, c)
	Culture._rest_land(w, defs)
	var p1: float = Land.pressure(w, defs, pid, c)
	print("  worked ground at home: %.2f -> %.2f rounds" % [p0, p1])
	if p1 >= p0:
		return "worked ground inside a border rests"
	# the levy leans
	var call := {"k": "help", "p": "hermitage", "d": "homestead", "n": 3}
	if not Culture.in_reach(w, String(call.d), String(call.p)):
		return "in reach for a levy"
	# renown: a border's growth past ten tiles is a deed
	var w2 := _world()
	var st := _st(w2, "homestead")
	st["rm"] = 10
	st["r"] = 18
	Culture.note_wealth(w2, "homestead", 64000.0)
	var s = Places.fullest_store(w2, defs, Places.area(w2, "homestead"))
	Inventory.add(s.storage, "dried_meat", 2000)
	w2.ledger_change("dried_meat", 2000)
	var n0: int = w2.events.size()
	for i in 4:
		Culture.day(w2, defs)
	var grew := _events(w2, "border_grew", n0)
	if grew.is_empty():
		return "the border growing past a mark is recorded (draw %d, reach %d)" % [Culture.draw(w2, "homestead"), Culture.reach(w2, "homestead")]
	var sources: Array = defs.config.repute.sources.filter(func(x): return String(x.event) in ["border_grew", "absorbed"])
	if sources.size() != 2:
		return "both are deeds in the repute data"
	print("  " + EventText.sentence(grew[0], w2, defs))
	return _problems(w2)


func save_and_load() -> String:
	var w := _world()
	_pair(w)
	_nature(Trouble.decider(w, defs, "hermitage"), ["ambitious", "bold"])
	_nature(_named(w, "Hale"), ["bold", "ambitious"])
	Culture._pairs(w, defs, _lived(w))
	_setdraw(w, "brackenford", 60, 21)
	_st(w, "eastmere")["lb"] = {"brackenford": w.time}
	_st(w, "eastmere")["enc"] = "brackenford"
	var d := Codec.to_dict(w, defs, "check")
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	w2._defs = defs
	for pid in ["hermitage", "homestead", "brackenford", "eastmere"]:
		if JSON.stringify(_st(w, pid)) != JSON.stringify(_st(w2, pid)):
			return "%s's state survives a reload: %s / %s" % [pid, _st(w, pid), _st(w2, pid)]
	if not Culture.feuding(w2, "hermitage", "homestead") or Culture.enclave_in(w2, "eastmere") != "brackenford":
		return "the feud and the enclave stand after a reload"
	Culture.day(w, defs)
	Culture.day(w2, defs)
	for pid in ["hermitage", "homestead", "brackenford", "eastmere"]:
		if JSON.stringify(_st(w, pid)) != JSON.stringify(_st(w2, pid)):
			return "a day on, the same: %s %s / %s" % [pid, _st(w, pid), _st(w2, pid)]
	w2.checks = true
	Sim.run(w2, defs, 60)
	return _problems(w2)


func help_and_words() -> String:
	var t: String = Help.text("borders", defs)
	for want in ["Draw", "border", "quarter", "rebels", "Breaking away", "Realm", "wolves", "petition"]:
		if not t.contains(want):
			return "Help (borders) says %s" % want
	if Help.text("wolves", defs).find("border") < 0 or Help.text("groups", defs).find("border") < 0:
		return "the wolves' and the groups' pages say borders keep them out"
	var w := _world()
	for k in KINDS:
		var ev := {"kind": k, "who": [w.pc], "data": {"place": "hermitage", "by": "homestead", "against": "homestead", "into": "homestead", "from": "homestead", "to": "brackenford", "r": 20, "days": 3, "why": "draw"}, "t": w.time}
		var s := EventText.sentence(ev, w, defs)
		if s == "" or s.contains("%") or s.begins_with("Something"):
			return "words for %s: %s" % [k, s]
	return ""


# --- the designer's world ----------------------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world: skipped)")
		return ""
	var r: Dictionary = Store.read_world_file(playtest, defs)
	var w = r.world
	if w == null:
		return "didn't load: %s" % r.error
	w._defs = defs
	var home := Places.home_id(w, w.pc_entity())
	print("  day %d, home %s (%s), headed by %s" % [Clock.day(w.time), Places.label(w, home), home, Trouble.decider(w, defs, home).name])
	Culture.STATS.us = 0
	Culture.STATS.days = 0
	Culture.STATS.most = 0
	Skip.begin(w, defs)
	var t_start: int = w.time
	var t0 := Time.get_ticks_msec()
	var marks := {}
	Skip.run(w, defs, 30, func(_d = 0):
		var day := Clock.day(w.time)
		if day % 10 == 0:
			marks[day] = w.map.places.map(func(p): return "%s %d/%d" % [String(p.id).left(5), Culture.draw(w, String(p.id)), Culture.reach(w, String(p.id))]))
	var ms := Time.get_ticks_msec() - t0
	for d in marks:
		print("    day %d: %s" % [d, ", ".join(marks[d])])
	print("  30 days by the day step in %.1f s; the culture day: %d days, mean %.2f ms, worst %.1f ms (the first: a cold start)" % [ms / 1000.0,
			int(Culture.STATS.days), float(Culture.STATS.us) / maxf(1.0, float(Culture.STATS.days)) / 1000.0, float(Culture.STATS.most) / 1000.0])
	var bad := []
	for pl in w.map.places:
		var pid := String(pl.id)
		var st := Culture.state(w, pid)
		print("    %-14s draw %3d (%s), border %2d tiles%s%s" % [Places.label(w, pid), Culture.draw(w, pid), ", ".join(Culture.reasons(w, pid).map(func(x): return "%s %d" % [x[0], x[1]])),
				Culture.reach(w, pid), (" · " + Culture.status(w, pid)) if Culture.status(w, pid) != "" else "", " (no one lives here)" if Culture.people(w, pid).is_empty() else ""])
		if Culture.reach(w, pid) > Culture.REACH_MOST or Culture.draw(w, pid) > int(Culture.DRAW_MOST):
			bad.append(pid)
	var told := []
	for ev in w.events:
		if ev.kind in KINDS and int(ev.t) >= t_start:
			told.append("day %d: %s" % [Clock.day(int(ev.t)), EventText.sentence(ev, w, defs)])
	print("  what happened: " + ("nothing" if told.is_empty() else ""))
	for s in told:
		print("    " + s)
	var absorbed: Array = w.events.filter(func(ev): return ev.kind == "absorbed" and int(ev.t) >= t_start)
	if absorbed.size() > 2 or not bad.is_empty():
		return "nothing absurd in 30 days: %d absorbed, out of range %s" % [absorbed.size(), bad]
	# what the hermitage's alliance holds back: the choice its absence would bring
	if not Pacts.between(w, home, "hermitage").is_empty():
		print("  the hermitage lies %.0f%% inside %s's border; their alliance keeps it its own. Without it, %s would weigh taking it in: %s; and the hermitage's head yielding: %s" % [
				100.0 * Culture.cover(w, home, "hermitage"), Places.label(w, home), Trouble.decider(w, defs, home).name,
				Culture.eat_weigh(w, defs, home, "hermitage"), Culture.yield_weigh(w, defs, home, "hermitage")])
	return ""
