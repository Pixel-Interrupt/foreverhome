extends SceneTree
## 0.43: sharing out the work (sim/systems/claims.gd), help offers that mean something, asking
## a villager to help, and the chore board's Now and Later (sim/systems/chore_list.gd,
## view/chores.gd) with asking a housemate to see to a chore. tests/test_work043.py runs it.
##   godot --headless --path game --script res://tools/check_work043.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Claims := preload("res://sim/systems/claims.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Places := preload("res://sim/systems/places.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Social := preload("res://sim/systems/social.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Chores := preload("res://view/chores.gd")

const PEN_AT := Vector2i(52, 133)
const CHORES := ["milk_goat", "collect_eggs"]   # (0.79: no care, no feeding by hand)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["hands_by_hours", "one_milks_while_the_others_do_else", "a_long_build_gets_several_hands",
			"the_last_hours_of_a_build_take_one", "claims_expire_and_end_on_sleep", "the_players_job_counts",
			"the_settlement_tier_shares_out_too", "a_claim_survives_a_save",
			"no_help_offer_for_a_job_the_offerer_is_on", "one_help_offer_a_household", "asking_a_villager_to_help",
			"the_board_has_now_and_later", "fields_are_one_line_a_job", "no_outsider_on_the_board",
			"a_fire_shows_at_the_villagers_threshold", "asking_from_the_board"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

## The homestead with Orrin and Bree moved in (four villagers and the player), at 06:00 on a
## spring day, a pen and three goats.
func _home(goats := 3) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}   # no passer-by
	w.time = 3 * Clock.DAY + 6 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for n in ["Orrin", "Bree"]:
		Moving.move(w, defs, _who(w, n), "homestead", "a check")
		_who(w, n).pos = Places.area(w, "homestead").get_center() + Vector2i(1, 2)
		_who(w, n).tier = 1
	var pen := w.add_structure(defs, "pen", PEN_AT)
	for i in goats:
		Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, Vector2i(51, 134)))
	for p in _villagers(w):
		for id in defs.ids("needs"):
			p.needs[id] = 95.0
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _villagers(w: World) -> Array:
	return ["Hale", "Tamsin", "Orrin", "Bree"].map(func(n): return _who(w, n))


func _events(w: World, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(e): return e.kind == kind)


func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A plan of `type` laid out at home with all its materials in.
func _plan(w: World, type: String, by: int) -> Dictionary:
	var home := Places.area(w, "homestead")
	var spot := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if spot.x < 0 and Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	Building.place(w, defs, type, spot, by)
	var plan: Dictionary = w.plans[-1]
	for inp in defs.get_def("structures", type).build.inputs:
		plan.delivered[inp.item] = int(inp.qty)
		w.ledger_change(inp.item, int(inp.qty))
	return plan


func _texts(rows: Array) -> String:
	return "\n".join(rows.map(func(r): return "%s %s" % [r[0], r[1]]))


# --- the rule --------------------------------------------------------------------------------

func hands_by_hours() -> String:
	for c in [[0.25, 1], [2.0, 1], [3.0, 2], [6.0, 2], [10.0, 3], [60.0, 8], [90.0, 8]]:
		if Claims.hands_for(float(c[0])) != int(c[1]):
			return "%s hours should take %d hands, not %d" % [c[0], c[1], Claims.hands_for(float(c[0]))]
	return ""


func one_milks_while_the_others_do_else() -> String:
	var w := _home()
	var from := w.events.size()
	_run(w, 6 * Clock.HOUR)
	var wasted := _events(w, "work_stopped", from).filter(func(e): return String(e.data.get("process", "")) in CHORES)
	var milked := _events(w, "made", from).filter(func(e): return String(e.data.get("process", "")) == "milk_goat")
	if not wasted.is_empty():
		return "nobody should start a goat chore someone else has done: %s" % [wasted.map(func(e): return [EventTextless(w, e.who[0]), e.data.process, e.data.why])]
	if milked.size() != 1:
		return "the goats are milked once in the morning, not %d times" % milked.size()
	var doers := {}
	for e in milked:
		doers[int(e.who[0])] = true
	if doers.size() > 2:
		return "a short morning's chores for three goats took %d people" % doers.size()
	# And the claim itself: while Hale has the milking, Tamsin's next job isn't it.
	var x := _home()
	var hale = _who(x, "Hale")
	var tamsin = _who(x, "Tamsin")
	var home := Places.area(x, "homestead")
	var job := Livestock.next_job(x, defs, hale, home, Places.store(x, defs, hale, home))
	if String(job.get("kind", "")) != "yield":
		return "the morning's first goat job is milking: %s" % [job]
	Claims.take(x, hale, {"name": "tend_animals", "job": job})
	var other := Livestock.next_job(x, defs, tamsin, home, Places.store(x, defs, tamsin, home))
	if String(other.get("kind", "")) == "yield":
		return "with Hale milking, Tamsin looks to something else: %s" % [other]
	return _problems(w)


func EventTextless(w: World, id) -> String:
	return w.entities[int(id)].name if w.entities.has(int(id)) else str(id)


func a_long_build_gets_several_hands() -> String:
	var w := _home(0)
	var plan := _plan(w, "stone_house", _who(w, "Hale").id)
	w.time = 3 * Clock.DAY + 8 * Clock.HOUR
	var most := 0
	var who := {}
	for i in 36:   # six hours, ten minutes at a time
		_run(w, 10 * Clock.MINUTE)
		var n := 0
		for p in _villagers(w):
			if p.action != null and p.action.type == "build" and int(p.action.plan) == int(plan.id):
				n += 1
				who[p.id] = true
		most = maxi(most, n)
	print("  stone house: at most %d at once, %d hands in all, %.1f of %d hours done in six" % [most, who.size(), plan.labour / 3600.0, int(defs.get_def("structures", "stone_house").build.labour_hours)])
	if most < 3 or who.size() < 3:
		return "a 90-hour stone house should have most of the household on it: %d at once, %d in all" % [most, who.size()]
	return _problems(w)


func the_last_hours_of_a_build_take_one() -> String:
	var w := _home(0)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var plan := _plan(w, "stone_house", hale.id)
	plan.labour = (float(defs.get_def("structures", "stone_house").build.labour_hours) - 1.5) * Clock.HOUR
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	Claims.take(w, hale, {"name": "build", "plan": plan.id, "claim": "plan:%d" % int(plan.id)})
	var b := Claims.board(w, defs, tamsin)
	if not Claims.full(b, "plan:%d" % int(plan.id), Building.hours_left(defs, plan)):
		return "an hour and a half left with Hale on it: it has its hands"
	plan.labour = 30.0 * Clock.HOUR
	if Claims.full(Claims.board(w, defs, tamsin), "plan:%d" % int(plan.id), Building.hours_left(defs, plan)):
		return "sixty hours left: room for more than Hale"
	return ""


func claims_expire_and_end_on_sleep() -> String:
	var w := _home()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var k := "yield:homestead:goat"
	hale.ai["claim"] = {"k": k, "until": w.time + Claims.TTL}
	if Claims.on(Claims.board(w, defs, tamsin), k) != 1:
		return "Hale's claim should count"
	hale.action = {"type": "sleep", "since": w.time}
	if Claims.on(Claims.board(w, defs, tamsin), k) != 0:
		return "asleep, a claim doesn't hold"
	hale.action = null
	w.time += Claims.TTL + 1
	if Claims.on(Claims.board(w, defs, tamsin), k) != 0:
		return "a claim lapses at its time"
	# Choosing something else lets go of it.
	hale.ai["claim"] = {"k": k, "until": w.time + Claims.TTL}
	Claims.take(w, hale, {"name": "satisfy", "need": "food"})
	return "" if not hale.ai.has("claim") else "choosing to eat lets the milking go"


func the_players_job_counts() -> String:
	var w := _home()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	pc.action = {"type": "work", "process": "milk_goat", "repeat": false, "progress": 0, "done": 0}
	if Claims.job_of(w, defs, pc) != "yield:homestead:goat":
		return "the player milking is the homestead's milking: %s" % Claims.job_of(w, defs, pc)
	var job := Livestock.next_job(w, defs, hale, home, Places.store(w, defs, hale, home))
	if String(job.get("kind", "")) == "yield":
		return "with the player milking, Hale doesn't pile in"
	var plan := _plan(w, "drying_rack", pc.id)
	plan.labour = 3.0 * Clock.HOUR   # an hour of its four left
	pc.action = {"type": "build", "plan": plan.id}
	var b := Claims.board(w, defs, hale)
	if not Claims.full(b, "plan:%d" % int(plan.id), Building.hours_left(defs, plan)):
		return "a short build the player is at has its hands"
	return ""


func the_settlement_tier_shares_out_too() -> String:
	# Away from the player: Brackenford's people step an hour at a time through AI.choose,
	# and each one's hour's job is claimed for the others stepping after.
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.time = 3 * Clock.DAY + 5 * Clock.HOUR
	var from := w.events.size()
	_run(w, 6 * Clock.HOUR)
	var orrin = _who(w, "Orrin")
	if orrin.tier != 2:
		return "Brackenford should be away"
	var milked := _events(w, "made", from).filter(func(e): return String(e.data.get("process", "")) == "milk_goat")
	if milked.size() > 1:
		return "Brackenford's goats milked %d times in a morning" % milked.size()
	var any_claim := false
	for p in [orrin, _who(w, "Bree")]:
		if p.ai.has("claim"):
			any_claim = true
	if not any_claim and milked.is_empty():
		return "nothing was claimed or milked away from the player"
	return _problems(w)


func a_claim_survives_a_save() -> String:
	var w := _home()
	_run(w, 2 * Clock.HOUR)
	var d := Codec.to_dict(w, defs, "t")
	var r = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs)
	var x: World = r.world
	x._defs = defs
	_run(w, 3 * Clock.HOUR)
	_run(x, 3 * Clock.HOUR)
	var a := Codec.to_dict(w, defs, "t")
	var b := Codec.to_dict(x, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	return "" if Codec.to_json(a) == Codec.to_json(b) else "a reloaded world should carry on exactly, claims and all"


# --- help, offered and asked -----------------------------------------------------------------

func no_help_offer_for_a_job_the_offerer_is_on() -> String:
	var w := _home(0)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	w.opinions[Vector2i(hale.id, pc.id)] = 60.0
	var plan := _plan(w, "stone_house", pc.id)
	var fp: Array = defs.get_def("structures", "stone_house").footprint
	pc.pos = Places.free_beside(w, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), pc.pos)
	hale.pos = Places.free_beside(w, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), pc.pos + Vector2i(1, 0))
	pc.action = {"type": "build", "plan": plan.id}
	var helps := func(): return Offers.candidates(w, defs, hale).filter(func(o): return String(o.what) in ["help", "help_me"])
	if helps.call().is_empty():
		return "Hale, not on the stone house, offers a hand with the player's long job"
	Claims.take(w, hale, {"name": "build", "plan": plan.id, "claim": "plan:%d" % int(plan.id)})
	if not helps.call().is_empty():
		return "Hale, already building it, doesn't offer to help with it: %s" % [helps.call()]
	hale.ai.erase("claim")
	plan.labour = (float(defs.get_def("structures", "stone_house").build.labour_hours) - 1.0) * Clock.HOUR
	if not helps.call().filter(func(o): return String(o.what) == "help").is_empty():
		return "an hour left is one person's job: no offer of help with it"
	return ""


func one_help_offer_a_household() -> String:
	var w := _home(0)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	var plan := _plan(w, "stone_house", pc.id)
	var fp: Array = defs.get_def("structures", "stone_house").footprint
	pc.pos = Places.free_beside(w, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), pc.pos)
	for p in [hale, tamsin]:
		w.opinions[Vector2i(p.id, pc.id)] = 60.0
		p.pos = pc.pos + Vector2i(2, 0) if w.map.walkable(pc.pos + Vector2i(2, 0)) else pc.pos
		Social.form(w, "friend", p.id, pc.id) if Social.bonds_between(w, p.id, pc.id, "friend").is_empty() else null
	Offers.make(w, defs, hale, {"what": "help", "plan": int(plan.id)})
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	var t := Offers.candidates(w, defs, tamsin).filter(func(o): return String(o.what) in ["help", "help_me"])
	if not t.is_empty():
		return "with Hale's help offer taken up, Tamsin doesn't make another: %s" % [t]
	hale.ai.erase("commit")
	if not Offers.candidates(w, defs, tamsin).filter(func(o): return String(o.what) in ["help", "help_me"]).is_empty():
		return "nor within a day of Hale's offer"
	w.time += Offers.HELP_REST + 1
	tamsin.ai.erase("offered_at")
	return "" if not Offers.candidates(w, defs, tamsin).filter(func(o): return String(o.what) in ["help", "help_me"]).is_empty() else "after a day, Tamsin may offer"


func asking_a_villager_to_help() -> String:
	var w := _home(0)
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	var orrin = _who(w, "Orrin")
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	var plan := _plan(w, "stone_house", pc.id)
	var fp: Array = defs.get_def("structures", "stone_house").footprint
	pc.pos = Places.free_beside(w, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), pc.pos)
	hale.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	orrin.pos = hale.pos
	pc.action = {"type": "build", "plan": plan.id}
	var row: Array = Requests.options(w, defs, pc, hale).filter(func(o): return String(o[0]) == "help")
	if row.is_empty() or not String(row[0][1]).contains("stone house") or String(row[0][2]) != "":
		return "the Talk sheet has \"Help me with the stone house\" for Hale: %s" % [row]
	# Busy with something urgent: a polite no.
	hale.needs["food"] = 30.0
	Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "help"})
	if String(w.events[-1].data.get("kind", "")) != "declined" or hale.ai.has("commit"):
		return "Hale, weak from hunger, says not now: %s" % [w.events[-1]]
	hale.needs["food"] = 95.0
	# Agreed, by regard: the promise and the claim.
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	var agreed := false
	for i in 4:
		Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "help"})
		if hale.ai.has("commit"):
			agreed = true
			break
	if not agreed:
		return "Hale, thinking the world of you, agrees"
	if Claims.job_of(w, defs, hale) != "plan:%d" % int(plan.id):
		return "Hale's help is a claim on the plan: %s" % Claims.job_of(w, defs, hale)
	_run(w, 2 * Clock.HOUR)
	if not (hale.action != null and hale.action.type == "build"):
		return "and Hale goes to build: %s" % [hale.action]
	# Declined by regard: someone who thinks badly of you.
	w.opinions[Vector2i(orrin.id, pc.id)] = -60.0
	var said_no := 0
	for i in 6:
		Commands.apply(w, defs, {"type": "ask", "of": orrin.id, "request": "help"})
		if orrin.ai.has("commit"):
			break
		said_no += 1
	if said_no < 4:
		return "Orrin, at -60, mostly can't spare the time"
	# A one-person job: nothing to ask.
	pc.action = {"type": "work", "process": "milk_goat", "repeat": false, "progress": 0, "done": 0}
	pc.pos = Places.area(w, "homestead").get_center()
	var why: String = Requests.help_refusal(w, defs, pc, _who(w, "Tamsin"), Requests.help_job(w, defs, pc))
	return "" if why.contains("one person's job") else "milking is one person's: %s" % why


# --- the chore board ---------------------------------------------------------------------------

func the_board_has_now_and_later() -> String:
	var w := _home()
	var t := _texts(Chores.rows(w, defs, "homestead"))
	for want in ["head Now", "Milk the goats"]:
		if not want in t:
			return "the board should have %s:\n%s" % [want, t]
	for gone in ["Stores", "Food for about", "Firewood:", "nothing to sow until"]:
		if gone in t:
			return "the board is chores, not %s:\n%s" % [gone, t]
	w.pc_entity().action = {"type": "work", "process": "milk_goat", "repeat": false, "progress": 0, "done": 0}
	t = _texts(Chores.rows(w, defs, "homestead"))
	if not "You are milking" in t:
		return "who is at a chore now is on its line:\n%s" % t
	w.pc_entity().action = null
	for a in Livestock.owned(w, "homestead"):
		a.ai["yielded_day"] = Clock.day(w.time)
	t = _texts(Chores.rows(w, defs, "homestead"))
	return "" if "head Later" in t and "Milk the goats again" in t else "milked, it moves to Later:\n%s" % t


func fields_are_one_line_a_job() -> String:
	var w := _home(0)
	var spots := [Vector2i(42, 120), Vector2i(42, 124), Vector2i(42, 128)]
	for s in spots:
		w.add_structure(defs, "field", s)
	var t := _texts(Chores.rows(w, defs, "homestead"))   # spring: sowing
	if not "Sow 3 fields" in t or "Field 1" in t:
		return "three bare fields in spring are one line:\n%s" % t
	w.time = 3 * int(defs.config.calendar.season_days) * Clock.DAY + 10 * Clock.HOUR   # winter
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	t = _texts(Chores.rows(w, defs, "homestead"))
	if "Sow 3" in t or "nothing to sow" in t:
		return "in winter, no sowing now:\n%s" % t
	return "" if "Sowing opens in spring" in t else "and Later says when sowing opens:\n%s" % t


func no_outsider_on_the_board() -> String:
	var w := _home()
	var corbin = _who(w, "Corbin")
	w.record("made", [corbin.id], {"process": "milk_goat", "made": {"milk": 2}})
	var hale = _who(w, "Hale")
	for a in Livestock.owned(w, "homestead"):
		a.ai["yielded_day"] = Clock.day(w.time)
	w.time += Clock.HOUR
	w.record("made", [hale.id], {"process": "milk_goat", "made": {"milk": 3}})
	w.time += 3 * Clock.HOUR
	var t := _texts(Chores.rows(w, defs, "homestead"))
	if "Corbin" in t:
		return "someone of another place milking their own goats isn't on the homestead's board:\n%s" % t
	return "" if "Hale, 3 hours ago" in t else "the household's own milking is:\n%s" % t


func a_fire_shows_at_the_villagers_threshold() -> String:
	var w := _home(0)
	var fire = Places.fire(w, defs, Places.area(w, "homestead"))
	if fire == null:
		return "the homestead has a fire in use"
	var per_hour: float = float(defs.get_def("structures", fire.type).burns.fuel_per_hour)
	for f in Places.fires_in_use(w, defs, Places.area(w, "homestead")):
		f["fuel"] = 100.0 * float(defs.get_def("structures", f.type).burns.fuel_per_hour)
	fire["fuel"] = (AI.FIRE_LOW_HOURS + 0.5) * per_hour
	var t := _texts(Chores.rows(w, defs, "homestead"))
	if "Top up" in t.get_slice("head Later", 0):
		return "above the villagers' refuelling line, a fire isn't a chore now:\n%s" % t
	if not "Top up" in t:
		return "but Later says when:\n%s" % t
	fire["fuel"] = (AI.FIRE_LOW_HOURS - 0.5) * per_hour
	t = _texts(Chores.rows(w, defs, "homestead"))
	return "" if "Top up" in t.get_slice("head Later", 0) else "below it, it is:\n%s" % t


func asking_from_the_board() -> String:
	var w := _home()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	pc.pos = tamsin.pos + Vector2i(1, 0) if w.map.walkable(tamsin.pos + Vector2i(1, 0)) else tamsin.pos
	w.opinions[Vector2i(tamsin.id, pc.id)] = 100.0
	var cid := "yield:goat"   # (0.79: was the goats' care)
	if ChoreList.refusal(w, defs, pc, tamsin, "homestead", cid) != "":
		return "Tamsin could be asked: %s" % ChoreList.refusal(w, defs, pc, tamsin, "homestead", cid)
	var agreed := false
	for i in 4:
		Commands.apply(w, defs, {"type": "ask_chore", "of": tamsin.id, "chore": cid})
		if tamsin.ai.has("asked"):
			agreed = true
			break
	if not agreed:
		return "Tamsin agrees to see to the goats"
	var g := AI.choose(w, defs, tamsin)
	if String(g.name) != "tend_animals" or String(g.job.kind) != "yield" or float(g.score) < ChoreList.ASKED_SCORE:
		return "it's her priority now: %s" % [g]
	var from := w.events.size()
	for i in 12:
		_run(w, Clock.HOUR / 2)
		if not tamsin.ai.has("asked"):
			break
	if tamsin.ai.has("asked"):
		return "within six hours the goats are milked and her word kept: %s" % [tamsin.ai.asked]
	if _events(w, "kept_word", from).filter(func(e): return e.who[0] == tamsin.id and String(e.data.get("kind", "")) == "chore").is_empty():
		return "seen through, it's her word kept"
	# Someone too far off can't be asked from the board.
	var bree = _who(w, "Bree")
	bree.pos = Vector2i(200, 120)
	return "" if ChoreList.refusal(w, defs, pc, bree, "homestead", "want:food").contains("too far") else "Bree across the map can't be asked"
