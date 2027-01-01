extends SceneTree
## The storyteller and petitions (0.39, sim/systems/story.gd, petitions.gd): the budget grows
## with prosperity; incidents fire under their conditions and not otherwise; quiet stretches
## follow; pay-off, refusal and lapse each come to something; ledger and invariants stay clean;
## a save mid-petition and mid-pursuit goes on exactly; nothing draws on world.rng when nothing
## can fire; a skip leaves nothing stale behind. tests/test_story.py runs it. Prints PASS/FAIL
## per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const News := preload("res://sim/systems/news.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const Help := preload("res://view/help.gd")
const Trouble := preload("res://sim/systems/trouble.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_budget_grows_with_prosperity", "no_draws_when_nothing_can_fire", "quiet_after_an_incident",
			"trouble_the_world_makes_buys_quiet", "a_comfortable_home_sees_trouble_every_week_or_two",
			"incidents_hold_to_their_conditions", "a_greedy_band_paid_off_goes", "a_greedy_band_refused_raids_then_goes", "a_refused_band_may_be_struck_first",
			"a_lapsed_demand_is_a_refusal", "tribute_paid_and_refused", "a_grain_plea_given_and_refused",
			"a_fugitive_taken_in_brings_pursuers", "a_fugitive_turned_away_moves_on", "an_outbreak_starts_at_a_neighbour",
			"a_save_mid_petition_goes_on_exactly", "a_save_mid_pursuit_goes_on_exactly", "a_skip_leaves_nothing_stale",
			"the_words_for_it"]:
		if OS.get_cmdline_user_args().has("--only") and OS.get_cmdline_user_args().find(name) < 0:
			continue   # (`-- --only <scenario>`: that one alone)
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time an hour at a time, keeping the player well. Stops early when `until` says so.
func _run(w: World, hours: int, until := Callable()) -> bool:
	var pc := w.pc_entity()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		pc.hp = pc.hp_max
		if until.is_valid() and until.call():
			return true
	return false


func _give_store(w: World, place: String, item: String, qty: int) -> void:
	var st = Places.stores(w, defs, Places.area(w, place))[0]
	Inventory.add(st.storage, item, qty)
	w.ledger_change(item, qty)


## The homestead made comfortable: coin and food in the store (band 2 for three people).
func _comfortable(w: World) -> void:
	_give_store(w, "homestead", "coin", 300)
	_give_store(w, "homestead", "dried_meat", 90)
	Prosperity._memo = {}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _band(w: World) -> Dictionary:
	for on in Story.state(w, "homestead").get("on", []):   # (0.50: the place's; after a skip the new character has no home)
		if on.has("g"):
			return on
	return {}


## The petition, once it has come (the next morning).
## The petition of `kind` ("" for any), somebody else's ask in the meantime (a hungry neighbour wanting to move in) set aside.
func _await_petition(w: World, kind := "") -> Dictionary:
	_run(w, 40, func():
		if kind != "" and w.pc_entity().ai.has("petition") and String(Petitions.pending(w).kind) != kind:
			w.pc_entity().ai.erase("petition")
		return w.pc_entity().ai.has("petition"))
	return Petitions.pending(w)


func _store_worth(w: World) -> float:
	var n := 0.0
	for st in Places.stores(w, defs, Places.area(w, "homestead")):
		for sk in st.storage:
			n += Prosperity.worth(defs, sk.item) * int(sk.qty)
	return n


func _far_place(w: World) -> Dictionary:
	return Story._tribute_place(w) if Story._tribute_place(w) != null else w.far.places[0]


# --- the budget, quiet, draws --------------------------------------------------------------

## 0.50: the accrual is Trouble.accrual, a continuous function of what the place is known to
## hold (and its people, its deterrents, the world's age), not of prosperity bands.
func the_budget_grows_with_prosperity() -> String:
	var Trouble = load("res://sim/systems/trouble.gd")
	var wp := _world()
	var poor: float = Trouble.accrual(wp, defs, "homestead", {"known": 200})
	var comfy: float = Trouble.accrual(wp, defs, "homestead", {"known": 8000})
	var rich: float = Trouble.accrual(wp, defs, "homestead", {"known": 80000})
	if not (comfy > poor * 2.0 and rich > comfy * 2.0):
		return "a place known to hold more should accrue more, without a ceiling (%.2f, %.2f, %.2f)" % [poor, comfy, rich]
	if comfy < 0.25 or comfy > 2.0:   # (0.50 release tuning: budget.base 0.04, per_sqrt_thousand 0.1: about a third of a point)
		return "a well-stocked homestead should accrue a third of a point to two a day (%.2f)" % comfy
	var w := _world()
	Story.day(w, defs)
	if Story.budget(w) != 0.0:
		return "no budget in a world's first days"
	w.time += 25 * Clock.DAY
	Story.day(w, defs)
	if Story.budget(w) <= 0.0:
		return "the budget should grow after the first days"
	return ""


func no_draws_when_nothing_can_fire() -> String:
	var w := _world()
	w.time += 25 * Clock.DAY
	var before := w.rng.state
	Story.day(w, defs)   # a little budget: nothing affordable
	if w.rng.state != before:
		return "a day with nothing affordable drew on the rng"
	var s := Story.state(w)
	s.b = 3000
	s.quiet = w.time + 10 * Clock.DAY
	Story.day(w, defs)
	if w.rng.state != before:
		return "a quiet day drew on the rng"
	s.quiet = 0
	for k in Story.ORDER:
		s.last[k] = w.time   # everything rested
	Story.day(w, defs)
	if w.rng.state != before:
		return "a day with nothing able to fire drew on the rng"
	Story.hour(w, defs)
	if w.rng.state != before:
		return "an hour with nothing under way drew on the rng"
	return ""


func quiet_after_an_incident() -> String:
	var w := _world()
	_comfortable(w)
	w.time += 25 * Clock.DAY
	var s := Story.state(w)
	s.b = 1500
	if not Story.fire(w, defs, "fugitive", "homestead"):
		return "an incident should have fired"
	var q: int = int(s.quiet) - w.time
	if q != roundi(Story.cost_of(defs, "fugitive") * float(defs.config.trouble.budget.quiet_per_point) * Clock.DAY) or q < 3 * Clock.DAY or q > 9 * Clock.DAY:
		return "the quiet stretch should be some days, by the cost (%.1f)" % (float(q) / Clock.DAY)
	s.b = 3000
	var before := w.rng.state
	Story.day(w, defs)
	if w.rng.state != before or Story.state(w).log.size() != 1:
		return "nothing should fire in a quiet stretch"
	return ""


func trouble_the_world_makes_buys_quiet() -> String:
	var w := _world()
	w.time += 25 * Clock.DAY
	Story.day(w, defs)
	var s := Story.state(w)
	s.quiet = 0
	w.time += Clock.HOUR
	w.record("raided", [w.pc_entity().id + 999], {"from": "homestead", "taken": {}})
	Story.day(w, defs)
	if int(s.quiet) <= w.time or int(s.get("trouble", 0)) != 1:
		return "a raid on the home store should buy a quiet stretch"
	return ""


## The scheduler alone, over 120 days: a comfortable home every week or two, a poor one rarely.
func a_comfortable_home_sees_trouble_every_week_or_two() -> String:
	var counts := []
	for comfy in [true, false]:
		var w := _world(11)
		if comfy:
			_comfortable(w)
		var pc := w.pc_entity()
		var n := 0
		for d in 120:
			w.time += Clock.DAY
			var before: int = Story.state(w).log.size()
			Story.day(w, defs)
			if Story.state(w).log.size() > before:
				n += 1
			# Resolved at once, whatever it was: the scheduler is what's measured here.
			for on in Story.state(w).on.duplicate():
				if on.has("g"):
					Story._end_band(w, defs, "homestead", on)
				else:
					Story.state(w).on.erase(on)
			Story.state(w).next = []
			pc.ai.erase("petition")
			for p in w.far.places:   # one far place always in a hard season, one always strong
				p.people = maxi(int(p.people), 6)
			w.far.places[0].cond = "drought"
			w.far.places[0].hungry = 1
			w.far.places[1].people = 20
			w.far.places[1].cond = ""
			w.far.places[1].hungry = 0
		counts.append(n)
	print("  (120 days: comfortable %d incidents, poor %d)" % counts)
	# 0.50: trouble by what a place is known to hold (Trouble.accrual), tuned so a century leaves
	# living villages: a comfortable homestead of three meets something every month or so.
	if counts[0] < 3 or counts[0] > 16:
		return "a comfortable home should see one every month or so (%d in 120 days)" % counts[0]
	if counts[0] <= counts[1]:
		return "a comfortable home should see more than a poor one (%s)" % [counts]
	if counts[1] > 4:
		return "a poor home should see few (%d in 120 days)" % counts[1]
	return ""


func incidents_hold_to_their_conditions() -> String:
	var w := _world()
	w.time += 25 * Clock.DAY
	var s := Story.state(w)
	s.b = 3000
	for p in w.far.places:   # no far place hard or strong
		p.cond = ""
		p.hungry = 0
		p.people = 8
	var can := Story.candidates(w, defs, "homestead")
	if "greedy" in can or "tribute" in can:
		return "a home scraping by draws no greedy band or reeve (%s)" % [can]
	if "plea" in can:
		return "no plea without a far place in hard times"
	_comfortable(w)
	can = Story.candidates(w, defs, "homestead")
	if not "greedy" in can:
		return "a comfortable home with food should be worth a greedy band (%s, %s)" % [can, Prosperity.of(w, defs, "homestead")]
	if "tribute" in can:
		return "no reeve without a strong far place"
	w.far.places[0].people = 20
	w.far.places[1].cond = "drought"
	can = Story.candidates(w, defs, "homestead")
	# 0.50 release: outbreaks are contagion's (trouble.weights.outbreak 0): weighed at nothing, never a candidate
	var ob_on: bool = float(defs.config.trouble.weights.get("outbreak", 1.0)) > 0.0
	if not ("tribute" in can and "plea" in can and "fugitive" in can and ("outbreak" in can) == ob_on):
		return "all should be open now, an outbreak only if it is weighed at all (%s)" % [can]
	for e in Raids.members(w, "brackenford") + Raids.members(w, "eastmere"):
		e.ai["immune"] = ["fever"]
	can = Story.candidates(w, defs, "homestead")
	if "outbreak" in can and Story._outbreak_at(w, defs, "homestead")[1] in ["brackenford", "eastmere"]:
		return "no outbreak where everyone is immune"
	return ""


# --- the greedy band ------------------------------------------------------------------------

func _greedy(w: World) -> String:
	_comfortable(w)
	if not Story.fire(w, defs, "greedy", "homestead"):
		return "the greedy band should have come"
	var on := _band(w)
	if on.is_empty() or on.k != "greedy" or on.members.size() < int(defs.config.trouble.band.least):
		return "a band of %d or more should be under way (%s)" % [int(defs.config.trouble.band.least), on]
	var g = w.entities.get(int(on.g))
	if g == null or not g.alive or g.pos == null:
		return "the band should have a camp"
	var heard := _events(w, "heard").filter(func(ev): return String(ev.data.k) == "greedy")
	if heard.is_empty() or not bool(heard[0].data.loud):
		return "word of the band should reach the player aloud"
	var p := _await_petition(w, "greedy")
	if p.is_empty() or p.kind != "greedy":
		return "the band's demand should come the next morning"
	if int(p.t) - int(on.since) < 6 * Clock.HOUR:
		return "word should come well before the demand"
	return ""


func a_greedy_band_paid_off_goes() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	var p := Petitions.pending(w)
	var worth_before := _store_worth(w)
	var r := _go(w, {"type": "petition", "choice": "pay"})
	if r != "":
		return "paying should work: " + r
	var paid := worth_before - _store_worth(w)
	if paid < float(p.want) or paid > float(p.want) + 60.0:
		return "the stores should have paid about %d (%.0f)" % [int(p.want), paid]
	var on := _band(w)
	if on.is_empty() or on.stage != "leaving":
		return "a paid band should be leaving"
	var lead = w.entities.get(int(p.from))
	if lead == null or Inventory.count(lead.inventory, "coin") <= 0:
		return "the leader should carry what was paid"
	var pc := w.pc_entity()
	pc.pos = Places.area(w, "brackenford").get_center()   # out of their sight
	_run(w, 3)
	if not _band(w).is_empty():
		return "the band should have gone once out of sight"
	if Story.state(w).log[-1].o != "paid":
		return "the log should say paid (%s)" % [Story.state(w).log[-1]]
	if not _events(w, "raided").filter(func(ev): return String(ev.data.get("from", "")) == "homestead").is_empty():
		return "a paid band doesn't raid"
	return _problems(w)


func a_greedy_band_refused_raids_then_goes() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "refusing should work"
	if _band(w).stage != "raid":
		return "refused, they should mean to raid"
	# (the band's own setting out: since 0.69 a village's head refused a tithe may go after the one
	# who refused, and that is a raid too)
	var members: Array = _band(w).get("members", [])
	var started := _run(w, 30, func(): return _events(w, "raid_set_out").any(func(ev): return members.has(int(ev.who[0]))))
	if not started:
		return "the band should set out on its raid within the day"
	var t := Clock.hour(w.time)
	var on0 := _band(w)
	# 0.67 (systems/strike.gd): when the leader meant to, by day or (a cautious one) by night
	if String(on0.get("by", "")) == "night" and not t in Raids.SET_OUT_HOURS:
		return "a cautious leader sets out at night, not at %d:00" % t
	if String(on0.get("by", "")) == "day" and (Clock.daylight(w.time, defs.config.calendar) <= 0.0 or w.time < int(on0.strike)):
		return "a day strike sets out in daylight, at its hour (%d:00, planned %d)" % [t, Clock.hour(int(on0.strike))]
	var pc := w.pc_entity()
	_run(w, 30, func(): return _band(w).is_empty() or _band(w).stage == "leaving")
	pc.pos = Places.area(w, "brackenford").get_center()
	_run(w, 3)
	if not _band(w).is_empty():
		return "the band should go after its raid"
	var o := String(Story.state(w, "homestead").log[-1].o)   # (the player may fall defending the place)
	if not (o.begins_with("refused, ") and o.split(", ")[1] in ["raided", "turned_back", "beaten"]):
		return "the log should say what came of it (%s)" % o
	print("  (refused: %s)" % o)
	return _problems(w)


## 0.64 (playtest: "is there a way for me to lead my villagers out and attack them
## preemptively?"): before the answer, going for one of the band is an unprovoked assault; once
## their demand is refused, it isn't (they are coming tonight), and nobody thinks less of you.
func a_refused_band_may_be_struck_first() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	var pc := w.pc_entity()
	var on := _band(w)
	var one = w.entities.get(int(on.members[0]))
	if one == null:
		return "the band should have a member"
	var Combat = load("res://sim/systems/combat.gd")
	if not Combat.unprovoked(w, pc, one):
		return "before the answer, striking one of the band should be unprovoked"
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "refusing should work"
	if Combat.unprovoked(w, pc, one):
		return "once refused, the band is coming: striking first is not unprovoked"
	var stranger = null
	for o in w.living_people():
		if o != pc and not on.members.has(int(o.id)) and Places.home_id(w, o) != Places.home_id(w, pc):
			stranger = o
			break
	if stranger != null and not Combat.unprovoked(w, pc, stranger):
		return "anyone not of the band is still unprovoked"
	return _problems(w)


func a_lapsed_demand_is_a_refusal() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	_run(w, Petitions.HOURS + 2, func(): return not w.pc_entity().ai.has("petition"))
	if w.pc_entity().ai.has("petition"):
		return "the petition should lapse"
	if _events(w, "petition_lapsed").is_empty():
		return "the lapse should be recorded"
	var on := _band(w)
	if on.is_empty() or not on.stage in ["raid", "raiding", "leaving"]:
		return "a lapse should count as refusal (%s)" % [on]
	if String(Story.state(w).log[-1].o) != "lapsed":
		return "the log should say lapsed"
	return _problems(w)


# --- tribute, pleas ------------------------------------------------------------------------

func tribute_paid_and_refused() -> String:
	for pay in [true, false]:
		var w := _world()
		_comfortable(w)
		var fp := _far_place(w)
		fp.people = 20
		fp.cond = ""
		fp.hungry = 0
		if not Story.fire(w, defs, "tribute", "homestead"):
			return "the reeve should come"
		var p := _await_petition(w, "tribute")
		if p.is_empty() or p.kind != "tribute":
			return "the reeve's petition should come"
		fp = Story._far(w, int(p.far))
		var regard := int(fp.get("regard", 0))
		var ledger_coin := int(w.ledger.get("coin", 0))
		if _go(w, {"type": "petition", "choice": "pay" if pay else "refuse"}) != "":
			return "answering should work"
		if pay:
			if int(fp.regard) <= regard:
				return "paying should raise the far place's standing"
			if int(w.ledger.get("coin", 0)) >= ledger_coin:
				return "paid dues leave the world through the ledger"
		else:
			if int(fp.regard) >= regard:
				return "refusing should lower the far place's standing"
			if Story._scheduled(w, "homestead", "enforcers").is_empty():
				return "refusing should bring enforcers later"
			var due: int = int(Story._scheduled(w, "homestead", "enforcers")[0].at)
			if due - w.time < 3 * Clock.DAY:
				return "enforcers should come days later"
			w.time = due - Clock.HOUR   # (jump to the eve of it: what happens in between is not the question)
			_run(w, 2)
			var on := _band(w)
			if on.is_empty() or int(on.get("far", -1)) != int(fp.id):
				return "the enforcers should camp near home (%s)" % [on]
		var msg := _problems(w)
		if msg != "":
			return msg
	return ""


func a_grain_plea_given_and_refused() -> String:
	for give in [true, false]:
		var w := _world()
		_comfortable(w)
		var fp: Dictionary = w.far.places[0]
		fp.cond = "drought"
		fp.people = 12
		var regard := int(fp.get("regard", 0))
		var food := int(fp.food)
		if not Story.fire(w, defs, "plea", "homestead"):
			return "the plea should come"
		var p := _await_petition(w, "plea")
		if p.is_empty() or p.kind != "plea":
			return "the plea's petition should come"
		var before := Places.food_at(w, defs, Places.area(w, "homestead"))
		if _go(w, {"type": "petition", "choice": "give" if give else "refuse"}) != "":
			return "answering should work"
		var after := Places.food_at(w, defs, Places.area(w, "homestead"))
		if give:
			if before - after < float(p.food) * 0.9:
				return "giving should take the food from the stores (%.0f of %d)" % [before - after, int(p.food)]
			if int(fp.food) <= food or int(fp.regard) <= regard:
				return "the far place should be fed and think better of the homestead"
			if Story._scheduled(w, "homestead", "gift").is_empty():
				return "a gift should follow, later"
		else:
			if int(fp.regard) >= regard or before - after > 40.0:
				return "refusing costs standing, not food"
		var msg := _problems(w)
		if msg != "":
			return msg
	return ""


# --- the fugitive --------------------------------------------------------------------------

func _fugitive(w: World) -> String:
	if not Story.fire(w, defs, "fugitive", "homestead"):
		return "the fugitive should come"
	var p := _await_petition(w, "fugitive")
	if p.is_empty() or p.kind != "fugitive":
		return "the fugitive's petition should come"
	return ""


func a_fugitive_taken_in_brings_pursuers() -> String:
	var w := _world()
	var msg := _fugitive(w)
	if msg != "":
		return msg
	var people := Raids.members(w, "homestead").size()
	if _go(w, {"type": "petition", "choice": "take_in"}) != "":
		return "taking them in should work"
	if Raids.members(w, "homestead").size() != people + 1:
		return "the fugitive should join the household"
	var f = null
	for e in Raids.members(w, "homestead"):
		if e.ai.has("fugitive"):
			f = e
	if f == null:
		return "the fugitive should be marked"
	var due := Story._scheduled(w, "homestead", "pursuers")
	if due.is_empty() or int(due[0].at) - w.time < 2 * Clock.DAY:
		return "pursuers should follow days later"
	w.time = int(due[0].at) - Clock.HOUR
	_run(w, 2)
	var on := _band(w)
	if on.is_empty() or on.k != "pursuers" or int(on.fid) != f.id:
		return "the pursuers should camp near home"
	if _events(w, "heard").filter(func(ev): return String(ev.data.k) == "pursuers").is_empty():
		return "word of the pursuers should come first"
	var p := _await_petition(w, "pursuers")
	if p.is_empty() or p.kind != "pursuers":
		return "the pursuers' demand should come"
	# Mid-pursuit: kept for the save check.
	var hale = null
	for e in Raids.members(w, "homestead"):
		if e.id != w.pc and e.id != f.id:
			hale = e
	var regard := Social.opinion(w, hale.id, w.pc)
	if _go(w, {"type": "petition", "choice": "hand_over"}) != "":
		return "handing over should work"
	if w.entities.has(f.id):
		return "the fugitive should be taken away"
	if Social.opinion(w, hale.id, w.pc) >= regard:
		return "the household should think less of the player for it"
	return _problems(w)


func a_fugitive_turned_away_moves_on() -> String:
	var w := _world()
	var msg := _fugitive(w)
	if msg != "":
		return msg
	var people := Raids.members(w, "homestead").size()
	if _go(w, {"type": "petition", "choice": "refuse"}) != "":
		return "turning them away should work"
	if Raids.members(w, "homestead").size() != people or not Story._scheduled(w, "homestead", "pursuers").is_empty():
		return "turned away, nobody joins and nobody follows"
	if String(Story.state(w).log[-1].o) != "turned_away":
		return "the log should say turned away"
	return _problems(w)


# --- the outbreak ---------------------------------------------------------------------------

func an_outbreak_starts_at_a_neighbour() -> String:
	var w := _world()
	if not Story.fire(w, defs, "outbreak", "homestead"):
		return "the outbreak should start"
	var on: Dictionary = Story._active(w, "homestead", ["outbreak"])[0]
	if on.place == "homestead":
		return "it starts at a neighbour's, not at home"
	var first = w.entities.get(int(on.first))
	if first == null or not Disease.has(first, String(on.disease)):
		return "someone there should be ill"
	if _events(w, "heard").filter(func(ev): return String(ev.data.k) == "outbreak").is_empty():
		return "word of it should reach the player"
	if Story._can(w, defs, "outbreak", "homestead"):
		return "one outbreak at a time"
	var at: int = int(on.since)
	w.time = at + Story.OUTBREAK_DAYS * Clock.DAY
	Story._follow_up(w, defs, Story.state(w))
	if not Story._active(w, "homestead", ["outbreak"]).is_empty() or _events(w, "outbreak_over").is_empty():
		return "its course should be told after %d days" % Story.OUTBREAK_DAYS
	return ""


# --- saves and skips -------------------------------------------------------------------------

## The save's text, less the wall clock it was written at (a second can tick over between two).
func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _same_after(w: World, hours: int) -> String:
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save should round-trip exactly"
	_run(w, hours)
	_run(w2, hours)
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly as the one that wasn't saved"
	return _problems(w2)


func a_save_mid_petition_goes_on_exactly() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	return _same_after(w, 40)   # through the lapse and into the night's raid


func a_save_mid_pursuit_goes_on_exactly() -> String:
	var w := _world()
	var msg := _fugitive(w)
	if msg != "":
		return msg
	_go(w, {"type": "petition", "choice": "take_in"})
	var due := Story._scheduled(w, "homestead", "pursuers")
	w.time = int(due[0].at) - 2 * Clock.HOUR
	_run(w, 1)
	return _same_after(w, 30)   # the pursuers camp, word, their demand


func a_skip_leaves_nothing_stale() -> String:
	var w := _world()
	var msg := _greedy(w)
	if msg != "":
		return msg
	Story.state(w).next.append({"do": "pursuers", "at": w.time + 2 * Clock.DAY, "fid": 999999})
	var log_size: int = Story.state(w, "homestead").log.size()
	Skip.skip_years(w, defs, 1)
	_run(w, 3)
	if w.pc_entity().ai.has("petition"):
		return "a new character inherits no petition"
	# 0.50: every place's trouble runs in the day step too, so the year brings some; what is
	# left scheduled must lie ahead, and no band of people is left from before.
	for pl in w.map.places:
		for it in Story.state(w, String(pl.id)).get("next", []):
			if int(it.at) < w.time - Clock.DAY:
				return "what a skip passed over should be dropped (%s at %s)" % [it, pl.id]
	if not _band(w).is_empty():
		var on := _band(w)
		var alive := Story._alive_members(w, on)
		return "the band should have moved on (%s, %d alive)" % [on.stage, alive.size()]
	print("  (a year skipped: %d incidents at the homestead)" % (Story.state(w, "homestead").log.size() - log_size))
	return _problems(w)


func the_words_for_it() -> String:
	var w := _world()
	_comfortable(w)
	var fp: Dictionary = w.far.places[0]
	fp.cond = "drought"
	fp.season = Clock.day(w.time) / int(defs.config.calendar.season_days)   # (or the day's turn rolls the season afresh)
	# (0.83.3: the player keeps out of the refused band's raid. Since 0.83.2 a Defensive player strikes a
	# foe in reach and goes to the help of a housemate set upon: in the greedy band's raid on the
	# homestead Wren engaged one of the two and was clubbed to death, and the plea went to the
	# homestead's next head, never to the player. The check is of the words, not the fight)
	w.pc_entity().stance = {"intent": "flee", "method": String(w.pc_entity().stance.get("method", "melee"))}
	var out := PackedStringArray()
	for kind in ["greedy", "plea", "fugitive"]:
		if not Story.fire(w, defs, kind, "homestead"):
			return "%s should fire" % kind
		var since := w.events.size()
		var p := _await_petition(w)
		if p.is_empty():
			var seen := PackedStringArray()
			for i in range(since, w.events.size()):
				if String(w.events[i].kind) in ["story", "decided", "petitioned", "petition_passed", "petition_answered", "plea_refused", "plea_given", "died"]:
					seen.append("%s%s%s" % [String(w.events[i].kind), w.events[i].who, w.events[i].data])
			return "no %s petition (still due: %s; the next %s; since: %s)" % [kind, Story.state(w, "homestead").get("next", []).map(func(it): return String(it.do)),
					Petitions.pending(w), " ".join(seen.slice(0, 60)) + "; deciding now: %d, the player %d" % [int(Trouble.decider(w, defs, "homestead").id) if Trouble.decider(w, defs, "homestead") != null else -1, w.pc]]
		var said := Petitions.words(w, defs, p)
		if said.length() < 20 or said.contains("%"):
			return "the %s petition's words: %s" % [kind, said]
		out.append(said)
		for o in Petitions.options(w, defs, p):
			if String(o.label) == "" or String(o.sub) == "":
				return "an option without words (%s)" % [o]
		_go(w, {"type": "petition", "choice": "refuse"})
	for ev in w.events:
		if ev.kind in ["petitioned", "petition_answered", "demand_refused", "plea_refused", "turned_away", "band_formed", "heard", "story"]:
			var t := EventText.sentence(ev, w, defs)
			if t.begins_with(ev.kind) or t.contains("%"):
				return "no words for %s: %s" % [ev.kind, t]
	for it in w.pc_entity().ai.get("news", []):
		var t := NewsText.words(w, defs, it, w.pc_entity())
		if t.begins_with("Word of"):
			return "no news words for %s" % it.k
	var help := Help.text("trouble", defs)
	if help.length() < 200 or help.contains("%d") or help.contains("%s") or not "trouble" in Help.TITLES or not help.contains("greedy band"):
		return "the help should have the topic, and say what a greedy band is"
	print("  " + "\n  ".join(out))
	return ""
