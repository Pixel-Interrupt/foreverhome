extends SceneTree
## Comfort: expectations and feasts (0.39, systems/comfort.gd; docs/STORY_PLAN.md piece X).
## tests/test_comfort.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sim := preload("res://sim/sim.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Chores := preload("res://view/chores.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs
var c: Dictionary


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	c = Comfort.config(defs)
	var failed := 0
	for name in ["expectations_rise_with_the_band", "each_part_of_what_they_have", "variety_is_a_rolling_record",
			"a_feast_feeds_cheers_and_warms", "a_feast_is_refused_when_it_cant_be", "the_household_holds_one_when_due",
			"away_and_in_the_day_step", "comfort_is_felt_in_mood_and_moving", "the_board_and_the_words", "it_survives_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.time = 10 * Clock.DAY + 12 * Clock.HOUR   # summer is well away; noon
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _named(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _members(w: World, place: String) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(w, e) == place:
			out.append(e)
	return out


func _store(w: World, place: String):
	return Places.stores(w, defs, Places.area(w, place))[0]


## Puts coin in a store (through the ledger) until the place reaches `band`.
func _to_band(w: World, place: String, band: int) -> int:
	Prosperity._memo_hour = -1
	var p: Dictionary = Prosperity.of(w, defs, place)
	if band > 0 and int(p.band) < band:
		var want: float = float(Prosperity.BANDS[band - 1]) * maxi(1, int(p.people)) - float(p.wealth)
		var per: float = Prosperity.worth(defs, "coin")
		var n := int(ceil(want / per)) + 1
		Inventory.add(_store(w, place).storage, "coin", n)
		w.ledger_change("coin", n)
	Prosperity._memo_hour = -1
	return int(Prosperity.of(w, defs, place).band)


## Lights every hearth at a place.
func _light(w: World, place: String) -> void:
	var area := Places.area(w, place)
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns") and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			s.fuel = 40.0
	w.index_structures(defs)


## Stocks a store with plenty of several foods, through the ledger.
func _stock(w: World, place: String, foods := {"dried_berries": 60, "barley": 60, "turnip": 60, "dried_meat": 30}) -> void:
	var st = _store(w, place)
	for item in foods:
		Inventory.add(st.storage, item, int(foods[item]))
		w.ledger_change(item, int(foods[item]))


func _hut(w: World, place: String):
	var area := Places.area(w, place)
	for s in w.structures:
		if String(s.type) == "hut" and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			return s
	return null


func _clean(w: World) -> String:
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "invariants: %s" % "; ".join(problems)


# --- the tests ---------------------------------------------------------------------------------

func expectations_rise_with_the_band() -> String:
	var targets := []
	for band in 5:
		var w := _world()
		var got := _to_band(w, "homestead", band)
		if got != band:
			return "the homestead should reach band %d (got %d)" % [band, got]
		var hale = _named(w, "Hale")
		hale.bed = null
		hale.inventory = []   # (no invariants checked here: this is a what-if)
		targets.append(float(Comfort.parts(w, defs, hale, c).target))
	if float(targets[0]) != float(c.base):
		return "scraping by expects nothing: %s" % [targets]
	for i in range(1, 5):
		if float(targets[i]) > float(targets[i - 1]) or (i <= 2 and float(targets[i]) >= float(targets[i - 1])):
			return "each band expects more: %s" % [targets]
	if float(targets[4]) > 30.0:
		return "a rich home with nothing to show for it is discontent: %s" % [targets]
	# The player's day 86: a fresh homestead is band 0, and Comfort never falls there.
	var w := _world()
	if int(Prosperity.of(w, defs, "homestead").band) != 0:
		return "a fresh homestead scrapes by"
	return ""


func each_part_of_what_they_have() -> String:
	var w := _world()
	if _to_band(w, "homestead", 2) != 2:
		return "band 2"
	var hale = _named(w, "Hale")
	if hale.bed == null:
		return "Hale has a bed on the map"
	Inventory.add(hale.inventory, "hide_cloak", 1)
	w.ledger_change("hide_cloak", 1)
	var p: Dictionary = Comfort.parts(w, defs, hale, c)
	for k in ["bed", "roof", "clothes"]:
		if not p.have.has(k):
			return "Hale has %s: %s" % [k, p]
	if not p.has("feast") or float(p.feast) != -float(c.feast[2]):
		return "no feast yet costs %s at band 2: %s" % [c.feast[2], p]
	if not p.has("variety") or absf(float(p.variety) + float(c.variety[2])) > 0.01:
		return "nothing eaten lately costs all of variety: %s" % p
	var full: float = float(p.target)
	# Without a bed: no bed, and no roof over them.
	var bed = hale.bed
	hale.bed = null
	var nb: Dictionary = Comfort.parts(w, defs, hale, c)
	hale.bed = bed
	if absf(float(nb.target) - (full - float(c.bed[2]) - float(c.roof[2]))) > 0.01:
		return "no bed costs a bed and a roof: %s vs %s" % [nb.target, full]
	# Without clothes.
	var cloak = hale.inventory.duplicate(true)
	hale.inventory = []
	var nc: Dictionary = Comfort.parts(w, defs, hale, c)
	hale.inventory = cloak
	if absf(float(nc.target) - (full - float(c.clothes[2]))) > 0.01:
		return "no clothes costs %s: %s vs %s" % [c.clothes[2], nc.target, full]
	# Two foods of four wanted: half the variety cost.
	Comfort.ate(w, hale, "barley")
	Comfort.ate(w, hale, "turnip")
	var half: Dictionary = Comfort.parts(w, defs, hale, c)
	var want: float = float(c.variety_wanted[2])
	if absf(float(half.variety) + float(c.variety[2]) * (want - 2.0) / want) > 0.01:
		return "two of %d foods: %s" % [want, half]
	# A cooked dish counts double: porridge makes it four.
	Comfort.ate(w, hale, "porridge")
	if Comfort.parts(w, defs, hale, c).has("variety"):
		return "barley, turnip and porridge (double) are four kinds"
	# A feast within feast_days, and not after.
	hale.ai["feast"] = w.time - Clock.DAY
	if Comfort.parts(w, defs, hale, c).has("feast"):
		return "a feast yesterday is a feast"
	hale.ai["feast"] = w.time - int(float(c.feast_days) + 1.0) * Clock.DAY
	if not Comfort.parts(w, defs, hale, c).has("feast"):
		return "a feast long ago is wanted again"
	# Someone living alone (Maud at the hermitage) can't feast, so doesn't look for one.
	if _to_band(w, "hermitage", 2) != 2:
		return "the hermitage at band 2"
	var maud = _named(w, "Maud")
	var alone: Dictionary = Comfort.parts(w, defs, maud, c)
	if alone.has("feast") or int(alone.people) != 1:
		return "alone, no feast is wanted: %s" % alone
	# A roof that's no longer enough when rich: a hut under a stone-house expectation.
	_to_band(w, "homestead", 4)
	var rich: Dictionary = Comfort.parts(w, defs, hale, c)
	if not rich.has("roof"):
		return "rich, a hut's roof isn't enough: %s" % rich
	return ""


func variety_is_a_rolling_record() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["food"] = 50.0
	pc.inventory = pc.inventory.filter(func(s): return float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	Inventory.add(pc.inventory, "roots", 3)
	w.ledger_change("roots", 3)
	var why := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if why != "" or int(pc.ai.get("ate", {}).get("roots", -1)) != Clock.day(w.time):
		return "eating records what was eaten today: %s %s" % [why, pc.ai.get("ate", {})]
	if Comfort.variety(w, defs, pc, int(c.variety_days)) != 1.0:
		return "one food: variety 1"
	w.time += (int(c.variety_days)) * Clock.DAY
	if Comfort.variety(w, defs, pc, int(c.variety_days)) != 0.0:
		return "a food eaten %d days ago has dropped out" % int(c.variety_days)
	for i in Comfort.ATE_KEEP + 5:
		Comfort.ate(w, pc, defs.ids("items")[i])
	if pc.ai.ate.size() > Comfort.ATE_KEEP:
		return "the record is kept small: %d" % pc.ai.ate.size()
	# The day step records what a member eats.
	var w2 := _world()
	_stock(w2, "homestead")
	w2.skipping = true
	Chronicle.day(w2, defs)
	w2.skipping = false
	var hale = _named(w2, "Hale")
	if hale.ai.get("ate", {}).is_empty():
		return "the day step records what was eaten"
	return ""   # (the day step's invariants are check_skip's)


func a_feast_feeds_cheers_and_warms() -> String:
	var w := _world()
	_to_band(w, "homestead", 2)
	_light(w, "homestead")
	_stock(w, "homestead")
	var pc := w.pc_entity()
	var hut = _hut(w, "homestead")
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	var at: Array = Comfort.guests(w, defs, pc, "homestead", Places.area(w, "homestead"))
	if at.size() < 3:
		return "the household is about: %d" % at.size()
	var hale = _named(w, "Hale")
	var before_regard := Social.opinion(w, hale.id, pc.id)
	for g in at:
		g.needs["food"] = 40.0
	var why := Commands.apply(w, defs, {"type": "feast"})
	if why != "":
		return "the player holds a feast: %s" % why
	var spent := 0.0
	var used: Dictionary = w.events[-1].data.get("used", {})
	for item in used:
		spent += float(defs.get_def("items", item).properties.nutrition) * int(used[item])
	if spent < Comfort.FEAST_PER_HEAD * at.size() - 0.01 or spent > Comfort.FEAST_PER_HEAD * at.size() + 6.0:
		return "a day's food a head is eaten: %.1f for %d" % [spent, at.size()]
	var ev: Dictionary = w.events[-1]
	if String(ev.kind) != "feast" or ev.who.size() != at.size() or int(ev.data.kinds) < Comfort.FEAST_MIN_KINDS:
		return "the feast is recorded: %s" % ev
	if not w.events.any(func(h): return h.kind == "feast"):
		return "the player's feast goes in the history"
	for g in at:
		if not g.moodlets.any(func(m): return String(m.why) == "feast" and float(m.value) == Comfort.FEAST_MOOD):
			return "%s is glad of it" % g.name
		if int(g.ai.get("feast", -1)) != w.time:
			return "%s sat at a feast" % g.name
		if Comfort.variety(w, defs, g, int(c.variety_days)) < Comfort.FEAST_MIN_KINDS:
			return "%s ate every dish" % g.name
		if float(g.needs.food) <= 40.0 + Comfort.FEAST_PER_HEAD * 0.9:
			return "%s ate their fill: %s" % [g.name, g.needs.food]
	if absf(Social.opinion(w, hale.id, pc.id) - before_regard - Comfort.FEAST_REGARD) > 0.01:
		return "Hale thinks a little better of the player: %s -> %s" % [before_regard, Social.opinion(w, hale.id, pc.id)]
	if Comfort.last_feast(w, "homestead") != w.time:
		return "the home remembers it"
	if Comfort.parts(w, defs, hale, c).has("feast"):
		return "the expectation of a feast is met"
	return _clean(w)


func a_feast_is_refused_when_it_cant_be() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_light(w, "homestead")
	_stock(w, "homestead")
	var hut = _hut(w, "homestead")
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	Commands.apply(w, defs, {"type": "feast"})
	if String(w.events[-1].kind) != "feast":
		return "the first is held"
	var again := Commands.apply(w, defs, {"type": "feast"})
	if again == "" or not "lately" in again:
		return "not two feasts running: %s" % again
	w.time += Comfort.FEAST_REST_DAYS * Clock.DAY
	# Out of the home: no.
	pc.pos = Vector2i(203, 123)
	if not "home" in Comfort.refusal(w, defs, pc):
		return "a feast is at home: %s" % Comfort.refusal(w, defs, pc)
	# No lit hearth beside.
	var w2 := _world()
	var pc2 := w2.pc_entity()
	_stock(w2, "homestead")
	for s in w2.structures:
		if defs.get_def("structures", s.type).has("burns"):
			s.fuel = 0.0
	w2.index_structures(defs)
	pc2.pos = Places.beside(w2, defs, _hut(w2, "homestead"), pc2.pos)
	if not "hearth" in Comfort.refusal(w2, defs, pc2):
		return "a feast needs a lit hearth: %s" % Comfort.refusal(w2, defs, pc2)
	# One kind of food only.
	var w3 := _world()
	var pc3 := w3.pc_entity()
	_light(w3, "homestead")
	for s in Places.stores(w3, defs, Places.area(w3, "homestead")):
		for st in s.storage:
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w3.ledger_change(st.item, -int(st.qty))
				st.qty = 0
		s.storage = s.storage.filter(func(st): return int(st.qty) > 0)
	for st in pc3.inventory:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w3.ledger_change(st.item, -int(st.qty))
			st.qty = 0
	pc3.inventory = pc3.inventory.filter(func(st): return int(st.qty) > 0)
	_stock(w3, "homestead", {"roots": 100})
	pc3.pos = Places.beside(w3, defs, _hut(w3, "homestead"), pc3.pos)
	var one := Comfort.refusal(w3, defs, pc3)
	if not "kinds" in one:
		return "a feast wants kinds of food: %s" % one
	var ledger_roots: int = int(w3.ledger.get("roots", 0))
	if Commands.apply(w3, defs, {"type": "feast"}) == "" or int(w3.ledger.get("roots", 0)) != ledger_roots:
		return "a refused feast eats nothing"
	# Alone.
	var w4 := _world()
	var pc4 := w4.pc_entity()
	_light(w4, "homestead")
	_stock(w4, "homestead")
	pc4.pos = Places.beside(w4, defs, _hut(w4, "homestead"), pc4.pos)
	for m in _members(w4, "homestead"):
		if m.id != pc4.id:
			m.pos = Vector2i(203, 123)
	if not "Nobody" in Comfort.refusal(w4, defs, pc4):
		return "a feast wants company: %s" % Comfort.refusal(w4, defs, pc4)
	return _clean(w)


## The homestead's household at band 2 with plenty, its people wanting: Hale holds a feast in the evening.
func _due_world() -> World:
	var w := _world()
	_to_band(w, "homestead", 2)
	_light(w, "homestead")
	_stock(w, "homestead", {"dried_berries": 200, "barley": 200, "turnip": 150, "dried_meat": 80})
	for m in _members(w, "homestead"):
		m.needs["comfort"] = 30.0
	w.time = Clock.day(w.time) * Clock.DAY + 18 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func the_household_holds_one_when_due() -> String:
	var w := _due_world()
	var hale = _named(w, "Hale")
	if not Comfort.due(w, defs, hale):
		return "due: comfort low, food plentiful, evening, never feasted"
	var goal: Dictionary = AI.choose(w, defs, hale)
	if String(goal.name) != "feast":
		return "Hale chooses the feast: %s" % goal
	# Not in the morning; not with nobody wanting; not with little food.
	var morning := _due_world()
	morning.time -= 8 * Clock.HOUR
	if Comfort.due(morning, defs, _named(morning, "Hale")):
		return "a feast is of an evening"
	var content := _due_world()
	for m in _members(content, "homestead"):
		m.needs["comfort"] = 80.0
	if Comfort.due(content, defs, _named(content, "Hale")):
		return "nobody wanting, no feast"
	var poor := _world()
	_light(poor, "homestead")
	for m in _members(poor, "homestead"):
		m.needs["comfort"] = 30.0
	poor.time = Clock.day(poor.time) * Clock.DAY + 18 * Clock.HOUR
	if Comfort.due(poor, defs, _named(poor, "Hale")):
		return "not with little food in the stores: %s" % Places.food_days(poor, defs, "homestead", 12.5)
	# The bubble: run the evening with the player at home.
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, _hut(w, "homestead"), pc.pos)
	Tiers.update(w, defs)
	var seen := 0
	for h in 3:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			if n != "comfort":
				pc.needs[n] = 100.0
	for ev in w.events:
		if String(ev.kind) == "feast":
			seen += 1
	if seen != 1:
		return "one feast that evening: %d" % seen
	# Once a season at most.
	for m in _members(w, "homestead"):
		m.needs["comfort"] = 30.0
	w.time += 5 * Clock.DAY
	if Comfort.due(w, defs, hale):
		return "not again within %d days" % Comfort.AI_EVERY_DAYS
	w.time = (Clock.day(w.time) + Comfort.AI_EVERY_DAYS) * Clock.DAY + 18 * Clock.HOUR
	if not Comfort.due(w, defs, hale):
		return "due again a season on"
	return _clean(w)


func away_and_in_the_day_step() -> String:
	# Tier 2: Brackenford's household, away from the player.
	var w := _world()
	_to_band(w, "brackenford", 2)
	_light(w, "brackenford")
	_stock(w, "brackenford", {"dried_berries": 200, "barley": 200, "turnip": 150, "dried_meat": 80})
	for m in _members(w, "brackenford"):
		m.needs["comfort"] = 30.0
	w.time = Clock.day(w.time) * Clock.DAY + 18 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	Tiers.update(w, defs)
	var someone = _members(w, "brackenford")[0]
	if someone.tier != 2:
		return "Brackenford is away from the player"
	var before := w.events.size()
	for m in _members(w, "brackenford"):
		Tiers.step(w, defs, m)
	var feasts := w.events.slice(before).filter(func(ev): return String(ev.kind) == "feast")
	if feasts.size() != 1:
		return "one feast at Brackenford in the hour: %d" % feasts.size()
	if feasts[0].who.size() < 2:
		return "the household sat down together: %s" % feasts[0]
	var problems := _clean(w)
	if problems != "":
		return problems
	# The day step: a hundred days of a stocked, prosperous homestead hold a feast about once a season.
	var d := _due_world()
	d.skipping = true
	var n := 0
	for i in 60:
		for m in _members(d, "homestead"):
			if i % 5 == 0:
				m.needs["comfort"] = 30.0
		var st = _store(d, "homestead")
		if Inventory.count(st.storage, "barley") < 100:
			_stock(d, "homestead", {"dried_berries": 40, "barley": 60, "turnip": 40})
		var b := d.events.size()
		Chronicle.day(d, defs)
		n += d.events.slice(b).filter(func(ev): return String(ev.kind) == "feast" and String(ev.data.place) == "homestead").size()
	if n < 2 or n > 5:   # (0.50: a sickness through the house or a lean season may put one off; 1.7.1: whoever came since holds their own, and the village's own are counted here too)
		return "sixty days, a feast about every %d days: %d" % [Comfort.AI_EVERY_DAYS, n]
	return _clean(d)   # (still skipping: as the invariants are checked in a skip)


func comfort_is_felt_in_mood_and_moving() -> String:
	var w := _world()
	var hale = _named(w, "Hale")
	var base := Needs.mood(defs, hale)
	var was_well: bool = not Needs.well_of(defs, hale, "comfort").is_empty()
	hale.needs["comfort"] = 20.0
	hale._stages.erase("comfort")
	var low := Needs.mood(defs, hale)
	var worst: float = float(defs.get_def("needs", "comfort").stages[-1].effects.mood)
	# 0.88 changed it: comfort well met lifts mood (`well`), so falling from there to discontent also loses the lift
	var cw: Dictionary = defs.get_def("needs", "comfort").get("well", {})   # (fresh, everyone starts with every need at 100)
	if was_well:
		worst -= float(cw.mood)
	if absf(low - base - worst) > 0.01:
		return "discontent weighs on mood: %s -> %s" % [base, low]
	if Comfort.restless(defs, hale) != Comfort.RESTLESS * 2.0:
		return "discontent is restless"
	hale.needs["comfort"] = 80.0
	if Comfort.restless(defs, hale) != 0.0:
		return "content is not"
	# Needs.tick settles it toward the target.
	var w2 := _world()
	_to_band(w2, "homestead", 3)
	var tam = _named(w2, "Tamsin")
	tam.needs["comfort"] = 100.0
	var t: float = Comfort.target(w2, defs, tam, c)
	Needs.tick(w2, defs, tam, 10 * Clock.HOUR)
	if absf(float(tam.needs.comfort) - maxf(t, 100.0 - 10.0 * float(c.approach_per_hour))) > 0.01:
		return "it settles at %s an hour toward %s: %s" % [c.approach_per_hour, t, tam.needs.comfort]
	return ""


func the_board_and_the_words() -> String:
	var w := _world()
	_light(w, "homestead")
	_stock(w, "homestead")
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, _hut(w, "homestead"), pc.pos)
	Commands.apply(w, defs, {"type": "feast"})
	w.time += 3 * Clock.DAY
	var rows := Chores.rows(w, defs, "homestead")
	var t := "\n".join(rows.map(func(r): return String(r[1])))
	if not "Last feast: 3 days ago" in t:
		return "the board says when the last feast was:\n%s" % t
	var said := EventText.sentence(w.events.filter(func(ev): return String(ev.kind) == "feast")[0], w, defs)
	if not "held a feast at" in said:
		return "the feast in words: %s" % said
	return ""


func it_survives_a_save() -> String:
	var w := _due_world()
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, _hut(w, "homestead"), pc.pos)
	Commands.apply(w, defs, {"type": "feast"})
	var d1 := _canon(w)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	var d2 := _canon(again)
	if d1 != d2:
		return "the save round-trips exactly: %s" % _diff(d1, d2)
	if Comfort.last_feast(again, "homestead") != Comfort.last_feast(w, "homestead"):
		return "the home's last feast is kept"
	var hale = _named(again, "Hale")
	if hale.ai.get("ate", {}).is_empty() or int(hale.ai.get("feast", -1)) != w.time:
		return "what they ate and their feast are kept"
	# And they go on the same.
	again._defs = defs
	for h in 6:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(again, defs, Clock.HOUR)
	if _canon(w) != _canon(again):
		return "a loaded world goes on as the saved one: %s" % _diff(_canon(w), _canon(again))
	return _clean(again)


## The entities as the save has them, numbers read back as JSON reads them (a moodlet's 12.0
## is saved as 12 and loads as a whole number: the same value).
func _canon(w) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t").entities)))


func _diff(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "at %d: ...%s... vs ...%s..." % [i, a.substr(maxi(0, i - 120), 200), b.substr(maxi(0, i - 120), 200)]
