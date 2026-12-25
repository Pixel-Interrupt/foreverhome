extends SceneTree
## 0.63: the simulation's findings from the overnight phone playtest of 0.61 (the world, world14:
## day 204). tests/test_sim063.py runs it; `--playtest /abs/world14.json` adds the player's world.
##  14/24. A band starving at a poor camp: game is sought only where the trees still stand (the
##      spot searches asked what Work.check refuses, so tier 2's hours went on cut-over woods and
##      `land_left` read game that wasn't there); hunted meat is cooked at the camp fire away from
##      the player; a band lean for days moves camp with land left about it (by water if it can),
##      and one lean for longer sends its hungriest, one a day, to a village that can take them in.
##      On world14 the Blackmere band is driven hour by hour, as tier 2 lives it.
##  20. A hand promised with a plan is kept only by the player's own work on it; the plan finished
##      by someone else first, the promise lapses: nothing owed, nothing earned.
##  21. The household's young plantings are tended before they count neglect.
##  25. Water drawn goes to the hut with the least of it, and a hut run low is a want of its own;
##      the thirst hint says where home keeps water. 9: Eat says what each piece gives when it is little (0.68: "+3 food each").
##  23. On world14, the lessons turned down day after day are put to rest and stay so.
##   godot --headless --path game --script res://tools/check_sim063.gd -- [--playtest /abs/world14.json]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Building := preload("res://sim/systems/building.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact days
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	BAND_DAYS = int(args.get("band-days", str(BAND_DAYS)))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	var failed := 0
	var names := ["a_field_promise_lapses_when_others_tend", "game_is_sought_where_the_trees_stand", "a_band_cooks_its_meat_away", "a_lean_band_moves_on_with_land_left",
			"a_starving_band_seeks_refuge", "a_lone_wanderer_seeks_refuge", "a_promise_lapses_when_others_finish", "a_promise_is_kept_by_the_players_hand",
			"plantings_are_tended_before_neglect", "water_goes_to_the_hut_short_of_it", "the_screen_says_where_and_why",
			"playtest_the_far_band_does_not_waste_away", "playtest_the_last_of_the_band_is_taken_in", "playtest_lessons_turned_down_stay_at_rest"]
	if args.has("only"):
		names = String(args.only).split(",")
	for n in names:
		var why: String = call(n)
		print("%s %s%s" % ["PASS" if why == "" else "FAIL", n, "" if why == "" else ": " + why])
		if why != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _playtest() -> World:
	if playtest == "" or not FileAccess.file_exists(playtest):
		return null
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	if w != null:
		w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _events(w: World, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(e): return e.kind == kind)


func _empty_food(w: World, stacks: Array) -> void:
	for s in stacks.duplicate():
		if float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(s.item, -int(s.qty))
			stacks.erase(s)


func _stock(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


## A band of three camped in the wild in summer (the land in season), formed from wanderers who
## left Brackenford; the player away at home.
func _summer_band(p_seed := 7) -> Dictionary:
	var w := _world(p_seed)
	w.time = (int(defs.config.calendar.season_days) * 3 / 2) * Clock.DAY + 6 * Clock.HOUR   # mid-summer
	var born: int = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	var party := []
	for nm in ["Jory", "Nell", "Wat"]:
		var e = Chronicle._new_adult(w, defs, nm, born, "brackenford")
		Groups.leave(w, e, "brackenford")
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return {"error": "no camp for the band"}
	var g = Groups.group_of(w, party[0])
	return {"world": w, "band": g, "party": party}


# --- 14 and 24: the band -----------------------------------------------------------------------

## Woods cut over for firewood all about: a spot for small game is one Work.check takes (or none),
## never a stump; the band's spots likewise.
func game_is_sought_where_the_trees_stand() -> String:
	var w := _world()
	var home := Places.area(w, "homestead")
	var from := home.get_center()
	var first := AI._nearest_tag_spot(w, defs, from, "forest", "hunt_small_game")
	if first.x < 0:
		return "no forest about the homestead to start from"
	# cut over every forest tile within 20 of the first spot but a few at the far side
	if not w.depleted.has("chop_firewood"):
		w.depleted["chop_firewood"] = {}
	var cut := 0
	for dy in range(-20, 21):
		for dx in range(-20, 21):
			var q := first + Vector2i(dx, dy)
			if w.map.in_bounds(q) and w.map.has_tag(q, "forest") and (q - first).length() < 16.0:
				w.depleted["chop_firewood"][q] = w.time + 60 * Clock.DAY
				cut += 1
	var spot := AI._nearest_tag_spot(w, defs, from, "forest", "hunt_small_game")
	print("  %d forest tiles cut over; small game sought at %s (was %s)" % [cut, spot, first])
	if spot.x >= 0:
		var hunter = _who(w, "Hale")
		hunter.pos = spot
		if Inventory.count(hunter.inventory, "sling") == 0:   # 0.96: hunting needs a sling or a bow in hand (here: where, not with what; 0.91: a snare)
			Inventory.add(hunter.inventory, "sling", 1)
			w.ledger_change("sling", 1)
		var c := Work.check(w, defs, hunter, "hunt_small_game")
		if c.why != "":
			return "the search sent them to %s, where the work is refused: %s" % [spot, c.why]
	for q in Groups._spots(w, defs, first, "hunt_small_game", 400):
		if Work.bare(w, Work.standing_of(defs, "hunt_small_game"), q):
			return "a band's spot %s is cut over" % q
	return ""


## Away from the player (tier 2), a band member with raw meat in the pack and the camp fire lit
## cooks it and eats, rather than going hungry beside it.
func a_band_cooks_its_meat_away() -> String:
	var r := _summer_band()
	if r.has("error"):
		return r.error
	var w: World = r.world
	var e = r.party[0]
	var fire = Groups.camp_fire(w, r.band)
	if fire == null:
		return "the camp has no lean-to"
	fire["fuel"] = 10.0
	_empty_food(w, e.inventory)
	_stock(w, e.inventory, "raw_meat", 4)
	e.needs["food"] = 40.0
	e.tier = 2
	e.action = null
	Tiers._satisfy(w, defs, e, "food", Places.home_area(w, e))
	print("  food %.1f, raw meat %d, cooked %d" % [e.needs.food, Inventory.count(e.inventory, "raw_meat"), Inventory.count(e.inventory, "cooked_meat")])
	if Inventory.count(e.inventory, "raw_meat") >= 4 or e.needs.food <= 40.0:
		return "the raw meat should be cooked at the camp fire and eaten (food %.1f)" % e.needs.food
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## Lean three days running with land still about the camp (summer): the band moves on.
func a_lean_band_moves_on_with_land_left() -> String:
	var r := _summer_band()
	if r.has("error"):
		return r.error
	var w: World = r.world
	var g = r.band
	if not Groups.land_left(w, defs, g):
		return "the summer camp should have land left about it (the case this is for)"
	var old: Vector2i = g.pos
	g.ai["moved"] = w.time - (Groups.MIN_MOVE_DAYS + 1) * Clock.DAY
	for e in Groups.members(w, g):
		e.needs["food"] = 30.0
	for d in Groups.LEAN_MOVE_DAYS - 1:
		Groups._camp_day(w, defs, g)
		if g.pos != old:
			return "a band lean %d days shouldn't move yet" % (d + 1)
	Groups._camp_day(w, defs, g)
	if g.pos == old:
		return "lean %d days running, the band should move on (lean %s)" % [Groups.LEAN_MOVE_DAYS, g.ai.get("lean")]
	print("  camp %s -> %s, water near: %s" % [old, g.pos, Groups._water_near(w, g.pos, Groups.CAMP_WATER)])
	# fed again, the count starts over
	for e in Groups.members(w, g):
		e.needs["food"] = 90.0
	Groups._camp_day(w, defs, g)
	if int(g.ai.get("lean", -1)) != 0:
		return "a band fed again isn't lean (%s)" % g.ai.get("lean")
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## Lean REFUGE_DAYS: the hungriest goes to Brackenford (a bed and food to spare), one a day; never
## to the player's home; nowhere to go, they stay.
func a_starving_band_seeks_refuge() -> String:
	var r := _summer_band()
	if r.has("error"):
		return r.error
	var w: World = r.world
	var g = r.band
	var people: Array = Groups.members(w, g)
	for e in people:
		e.needs["food"] = 30.0
	people[1].needs["food"] = 10.0
	g.ai["moved"] = w.time   # (not moving camp: this is the refuge)
	# Nowhere has food to spare: they stay.
	for s in w.structures:
		if s.has("storage"):
			_empty_food(w, s.storage)
	g.ai["lean"] = Groups.REFUGE_DAYS
	var n0 := w.events.size()
	Groups._camp_day(w, defs, g)
	if not _events(w, "took_refuge", n0).is_empty():
		return "with no village able to feed one more, nobody is taken in"
	# Brackenford's store stocked: the hungriest goes there.
	var bstore = Places.store(w, defs, Places.members(w, "brackenford")[0], Places.area(w, "brackenford"))
	_stock(w, bstore.storage, "dried_berries", 400)
	var hstore = Places.store(w, defs, w.pc_entity(), Places.area(w, "homestead"))
	_stock(w, hstore.storage, "dried_berries", 400)
	Groups._camp_day(w, defs, g)
	var took := _events(w, "took_refuge", n0)
	if took.size() != 1:
		return "one a day should take refuge (%d)" % took.size()
	var who = w.entities[int(took[0].who[0])]
	var at := Places.home_id(w, who)
	print("  %s (food %.0f) -> %s: %s" % [who.name, who.needs.food, at, EventText.sentence(took[0], w, defs)])
	if who != people[1]:
		return "the hungriest should go first, not %s" % who.name
	if at == "homestead" or at == "" or at.begins_with(Places.GROUP_HOME):
		return "taken in at a village, not the player's home: %s" % at
	if Groups.group_of(w, who) != null or Groups.members(w, g).size() != people.size() - 1:
		return "they leave the band"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## A wanderer alone (nobody within reach to band with), going hungry: taken in where a village can
## feed one more; with nowhere, they wander on (not forgotten before the season is out).
func a_lone_wanderer_seeks_refuge() -> String:
	var w := _world()
	w.time = (int(defs.config.calendar.season_days) * 3 / 2) * Clock.DAY + 6 * Clock.HOUR
	var born: int = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	var e = Chronicle._new_adult(w, defs, "Doran", born, "brackenford")
	Groups.leave(w, e, "brackenford")
	e.tier = 2
	e.needs["food"] = 20.0
	for s in w.structures:
		if s.has("storage"):
			_empty_food(w, s.storage)
	var n0 := w.events.size()
	Groups._wanderers(w, defs)
	if not _events(w, "took_refuge", n0).is_empty() or not e.ai.has("wandering") or not w.entities.has(e.id):
		return "with no village able to feed one more, they wander on"
	var bstore = Places.store(w, defs, Places.members(w, "brackenford")[0], Places.area(w, "brackenford"))
	_stock(w, bstore.storage, "dried_berries", 400)
	Groups._wanderers(w, defs)
	var took := _events(w, "took_refuge", n0)
	if took.size() != 1 or Places.home_id(w, e) != "brackenford" or e.ai.has("wandering") or e.bed == null:
		return "hungry and alone, Doran should be taken in at Brackenford (%s, home '%s')" % [took.size(), Places.home_id(w, e)]
	print("  %s" % EventText.sentence(took[0], w, defs))
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


# --- 20: a promised hand -----------------------------------------------------------------------

func _promise_world() -> Dictionary:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	var home := Places.area(w, "homestead")
	var spot := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if spot.x < 0 and Building.placement_problem(w, defs, "drying_rack", Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	Building.place(w, defs, "drying_rack", spot, tamsin.id)
	var plan: Dictionary = w.plans[-1]
	w.opinions[Vector2i(tamsin.id, pc.id)] = 60.0
	Offers.make(w, defs, tamsin, {"what": "help_me", "plan": int(plan.id)})
	Commands.apply(w, defs, {"type": "answer", "accept": true})
	return {"world": w, "plan": plan, "tamsin": tamsin}


func _finish(w: World, e, plan: Dictionary) -> void:
	for inp in defs.get_def("structures", plan.type).build.inputs:
		var short := int(inp.qty) - int(plan.delivered.get(inp.item, 0))
		if short > 0:
			plan.delivered[inp.item] = int(inp.qty)
			w.ledger_change(inp.item, short)
	Building.add_labour(w, defs, e, plan, int(Building.labour_of(defs, plan) * Clock.HOUR) + 60)


## Tamsin finishes the rack herself before the player lifts a hand: the promise lapses (no
## kept_word, no regard either way).
func a_promise_lapses_when_others_finish() -> String:
	var r := _promise_world()
	var w: World = r.world
	var pc := w.pc_entity()
	if not pc.ai.has("promise"):
		return "accepting should be a promise"
	var before := Social.opinion(w, r.tamsin.id, pc.id)
	var n0 := w.events.size()
	_finish(w, r.tamsin, r.plan)
	Offers.hour(w, defs)
	if pc.ai.has("promise"):
		return "the plan built, the promise is over"
	if not _events(w, "kept_word", n0).is_empty():
		return "Tamsin built it: the player kept no word"
	var lapsed := _events(w, "promise_lapsed", n0)
	if lapsed.is_empty():
		return "it should lapse"
	print("  %s" % EventText.sentence(lapsed[0], w, defs))
	if absf(Social.opinion(w, r.tamsin.id, pc.id) - before) > 0.01:
		return "a lapse moves no regard (%.1f -> %.1f)" % [before, Social.opinion(w, r.tamsin.id, pc.id)]
	return ""


## 0.99 (field_promise_lapses; the designer: Mabel asked for a hand tending a field, then tended it herself,
## and the flag stayed): a field promised a hand whose work someone else did since lapses, as a plan does.
func a_field_promise_lapses_when_others_tend() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var tamsin = _who(w, "Tamsin")
	var field = null
	for st in w.structures:
		if String(st.type) == "field":
			field = st
			break
	if field == null:
		return "no field on the map"
	pc.ai["promise"] = {"kind": "help", "for": tamsin.id, "field": int(field.id), "work": "tend", "since": w.time, "until": w.time + Clock.DAY}
	var before := Social.opinion(w, tamsin.id, pc.id)
	Offers.hour(w, defs)
	if not pc.ai.has("promise") or Offers.promise_rect(w, defs, pc).size == Vector2i.ZERO:
		return "the promise should stand, flagged, while the field wants its tending"
	w.time += 600
	var n0 := w.events.size()
	w.record("tended", [tamsin.id], {"field": int(field.id)})
	Offers.hour(w, defs)
	if pc.ai.has("promise"):
		return "Tamsin tended it: the promise (and its flag) should be over"
	if _events(w, "promise_lapsed", n0).is_empty() or not _events(w, "kept_word", n0).is_empty():
		return "it should lapse, not be kept"
	if absf(Social.opinion(w, tamsin.id, pc.id) - before) > 0.01:
		return "a lapse moves no regard"
	pc.ai["promise"] = {"kind": "help", "for": tamsin.id, "field": int(field.id), "work": "tend", "since": w.time + 1, "until": w.time + Clock.DAY}
	w.time += 600
	n0 = w.events.size()
	w.record("tended", [pc.id], {"field": int(field.id)})
	Offers.hour(w, defs)
	if _events(w, "kept_word", n0).is_empty():
		return "the player's own tending still keeps it"
	return ""


## The player's own hand keeps it: an hour on the plan, or materials brought, or a share of the
## work before Tamsin finished it.
func a_promise_is_kept_by_the_players_hand() -> String:
	for how in ["labour", "brought", "share"]:
		var r := _promise_world()
		var w: World = r.world
		var pc := w.pc_entity()
		var before := Social.opinion(w, r.tamsin.id, pc.id)
		var n0 := w.events.size()
		match how:
			"labour", "share":
				for inp in defs.get_def("structures", r.plan.type).build.inputs:
					r.plan.delivered[inp.item] = int(inp.qty)
					w.ledger_change(inp.item, int(inp.qty))
				Building.add_labour(w, defs, pc, r.plan, Clock.HOUR / 4)
				if how == "share":
					_finish(w, r.tamsin, r.plan)
			"brought":
				var inp: Dictionary = defs.get_def("structures", r.plan.type).build.inputs[0]
				_stock(w, pc.inventory, String(inp.item), 1)
				pc.pos = Places.beside(w, defs, r.plan, pc.pos) if r.plan.has("pos") else pc.pos
				Building.deliver(w, defs, pc, r.plan)
		Offers.hour(w, defs)
		if pc.ai.has("promise") or _events(w, "kept_word", n0).is_empty():
			return "%s: the player's hand keeps the word (%s)" % [how, pc.ai.get("promise")]
		if Social.opinion(w, r.tamsin.id, pc.id) <= before:
			return "%s: and Tamsin thinks the better of them" % how
	return ""


# --- 21: plantings ----------------------------------------------------------------------------

## Young berry bushes about home, all due: the household tends each before it counts a day of
## neglect, with the hours it has away (tier 2), several a day.
func plantings_are_tended_before_neglect() -> String:
	var w := _world()
	w.time = (int(defs.config.calendar.season_days) * 3 / 2) * Clock.DAY + 10 * Clock.HOUR   # a summer morning
	var home := Places.area(w, "homestead")
	var spots := []
	for y in range(home.position.y - 4, home.end.y + 4):
		for x in range(home.position.x - 4, home.end.x + 4):
			var q := Vector2i(x, y)
			if spots.size() < 12 and not home.has_point(q) and w.map.walkable(q) and w.structure_at(q) == null \
					and String(w.map.terrain_at(q)) in defs.get_def("structures", "young_bush").build.get("on", []):
				spots.append(q)
	if spots.size() < 12:
		return "no room for twelve bushes about home"
	var bushes := []
	for q in spots:
		var b: Dictionary = w.add_structure(defs, "young_bush", q)
		b["planted"] = w.time - 10 * Clock.DAY
		b["tended"] = w.time - 7 * Clock.DAY   # a day and more overdue
		bushes.append(b)
	w.index_structures(defs)
	if Saplings.due_count(w, defs, "homestead") != 12:
		return "twelve bushes should want tending (%d)" % Saplings.due_count(w, defs, "homestead")
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	for e in [hale, tamsin]:
		e.ai.erase("goal")
	var c: Dictionary = Saplings.tend_chore(w, defs, hale)
	if c.is_empty():
		return "Hale should go and tend them"
	print("  overdue: tending scores %.3f" % float(c.score))
	if float(c.score) < Saplings.TEND_SCORE + Saplings.TEND_LATE - 1e-6:
		return "overdue, the chore should be at its most (%.3f)" % float(c.score)
	# due in half a day: half-way up, above the household's plainer wants (0.27-0.31) before neglect counts
	var due0: int = Saplings.due_at(w, defs, bushes[0])
	var keep: Array = bushes.map(func(b): return b.tended)
	for b in bushes:
		b["tended"] = int(b.tended) + (w.time + Clock.DAY / 2 - due0)
	var half: Dictionary = Saplings.tend_chore(w, defs, hale)
	print("  due in half a day: %.3f" % float(half.get("score", 0.0)))
	if half.is_empty() or absf(float(half.score) - (Saplings.TEND_SCORE + Saplings.TEND_LATE / 2.0)) > 0.01:
		return "due in half a day, the chore should be half-way up (%s)" % [half]
	for i in bushes.size():
		bushes[i]["tended"] = keep[i]
	hale.ai["goal"] = "tend_planting"
	if Saplings.tend_chore(w, defs, tamsin).is_empty():
		return "with twelve due and only Hale at them, Tamsin should lend a hand"
	for b in bushes.slice(3):
		b["tended"] = w.time
	if not Saplings.tend_chore(w, defs, tamsin).is_empty():
		return "three due and Hale at them: nobody else is wanted"
	# beside a cluster, one trip tends each that wants it
	for b in bushes:
		b["tended"] = w.time - 7 * Clock.DAY
	hale.pos = Places.beside(w, defs, bushes[0], hale.pos)
	hale.action = null
	Saplings.tend_act(w, defs, hale, c)
	if hale.action == null or String(hale.action.get("type", "")) != "work" or not bool(hale.action.get("repeat", false)):
		return "beside them, Hale should tend each one there in a run (%s)" % [hale.action]
	return ""


# --- 25 and 9: water and words ------------------------------------------------------------------

func water_goes_to_the_hut_short_of_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.area(w, "homestead")
	var item: String = Priorities._water_item(defs)
	var huts := Places.stores(w, defs, home).filter(func(s): return Places.dwelling(defs, s))
	if huts.size() < 2:
		var at := Vector2i(-1, -1)
		for y in range(home.position.y, home.end.y):
			for x in range(home.position.x, home.end.x):
				if at.x < 0 and Building.placement_problem(w, defs, "hut", Vector2i(x, y)) == "":
					at = Vector2i(x, y)
		if at.x < 0:
			return "no room at home for a second hut"
		w.add_structure(defs, "hut", at)
		w.index_structures(defs)
		huts = Places.stores(w, defs, home).filter(func(s): return Places.dwelling(defs, s))
	var full = huts[0]
	var dry = huts[1]
	for s in huts:
		var n := Inventory.count(s.storage, item)
		if n > 0:
			Inventory.take(s.storage, item, n)
			w.ledger_change(item, -n)
	_stock(w, full.storage, item, 60)
	Priorities._cache = {}
	var pri: Dictionary = Priorities._work_out(w, defs, "homestead")
	if not pri.has("water"):
		return "a hut with no water while another has plenty should be a want"
	var hale = _who(w, "Hale")
	var into = Places.water_into(w, defs, hale, home, item)
	if into != dry:
		return "water drawn should go to the hut without (%s, not %s)" % [into.id if into != null else null, dry.id]
	# away: an hour's water drawn goes there
	hale.tier = 2
	hale.action = null
	hale.pos = Places.beside(w, defs, dry, hale.pos)
	for h in 3:
		Tiers._water_hour(w, defs, hale, item, home)
	print("  water: %d in hut %d, %d in hut %d" % [Inventory.count(full.storage, item), int(full.id), Inventory.count(dry.storage, item), int(dry.id)])
	if Inventory.count(dry.storage, item) == 0:
		return "the hours drawing water should fill the dry hut"
	# both stocked: no want
	_stock(w, dry.storage, item, 20)
	Priorities._cache = {}
	if Priorities._work_out(w, defs, "homestead").has("water"):
		return "with water in both huts there is nothing wanted"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## The screen's words (main.gd, not in the tree): Eat with ten turnips says each is a mouthful,
## one cooked meat says nothing more; the thirst hint by an empty store says which hut has water.
func the_screen_says_where_and_why() -> String:
	var w := _world()
	var m = load("res://view/main.gd").new()
	m.defs = defs
	m.world = w
	var a: String = m._little_words("nutrition", {"turnip": 10})
	var b: String = m._little_words("nutrition", {"cooked_meat": 2})
	var c: String = m._little_words("nutrition", {"roots": 2})
	print("  10 turnips: '%s'; 2 cooked meat: '%s'; 2 roots: '%s'" % [a, b, c])
	if a != ": +%s food each" % m._num(float(defs.get_def("items", "turnip").properties.nutrition)) or b != "" or c != "":   # (0.68: the number, not "a mouthful")
		return "only a handful of weak food is explained"
	var pc := w.pc_entity()
	var home := Places.area(w, "homestead")
	var item: String = Priorities._water_item(defs)
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, item)
		if n > 0:
			Inventory.take(s.storage, item, n)
			w.ledger_change(item, -n)
	var hut = Places.stores(w, defs, home).filter(func(s): return Places.dwelling(defs, s))[0]
	_stock(w, hut.storage, item, 12)
	var words: String = m._water_kept_words(pc)
	print("  thirst: %s" % words)
	m.free()
	if not words.contains("12") or not words.contains(String(defs.get_def("structures", hut.type).label).to_lower()):
		return "the hint should say which store at home keeps the water and how much"
	return ""


# --- the player's world ---------------------------------------------------------------------

## world14: the Blackmere band at the east-edge lean-to (761,508), seven of them, starving since
## day 195, lived hour by hour as tier 2 lives them (Tiers.step for each, Groups.hour for the band's
## midnights) for 24 days, into the first days of winter. Before 0.63 their hours went on cut-over
## woods and their meat lay raw: hungry for days on end, then two dead as winter came. Now they are
## fed through the autumn and lose nobody; further on (`--band-days 50`) the winter makes them lean,
## the camp moves, and they are taken in by villages one a day.
var BAND_DAYS := 24   # (--band-days N to look further)
func playtest_the_far_band_does_not_waste_away() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var g = null
	for x in Groups.groups(w):
		if String(x.name) == "the Blackmere band":
			g = x
	if g == null:
		print("  (no Blackmere band in this world)")
		return ""
	var first: Array = Groups.members(w, g)
	var camp0: Vector2i = g.pos
	var n0 := w.events.size()
	var ids := first.map(func(e): return e.id)
	var low_days := 0
	for d in BAND_DAYS:
		var fed := 0.0
		var n := 0
		for h in 24:
			for e in Groups.members(w, g) if g.alive else []:
				if e.tier != 1:
					Tiers.step(w, defs, e)
			for id in ids:   # those taken in live on in their village's hours
				var o = w.entities.get(id)
				if o != null and o.alive and Groups.group_of(w, o) == null and Places.home_id(w, o) != "":
					Tiers.step(w, defs, o)
			w.time += Clock.HOUR
			Groups.hour(w, defs)
		for id in ids:
			var o = w.entities.get(id)
			if o != null and o.alive:
				fed += float(o.needs.food)
				n += 1
		var mean := fed / maxf(1.0, n)
		if mean < 40.0:
			low_days += 1
		if d % 4 == 3 or d == BAND_DAYS - 1:
			print("  day %d: %d alive, food %.0f a head, band %s at %s (%d), lean %s" % [d + 1, n, mean, "alive" if g.alive else "gone",
					g.pos, Groups.members(w, g).size() if g.alive else 0, g.ai.get("lean", 0)])
	var moved := _events(w, "camp_moved", n0).filter(func(e): return int(e.who[0]) == int(g.id)).size()
	var refuge := _events(w, "took_refuge", n0).size()
	var died := _events(w, "died", n0).filter(func(e): return int(e.who[0]) in ids).size()
	print("  %d days: camp moved %d times, %d took refuge, %d died, %d of %d days under 40 food a head" % [BAND_DAYS, moved, refuge, died, low_days, BAND_DAYS])
	for ev in _events(w, "took_refuge", n0) + _events(w, "camp_moved", n0) + _events(w, "died", n0).filter(func(e): return int(e.who[0]) in ids):
		print("    %.1f %s %s" % [ev.t / 86400.0, EventText.sentence(ev, w, defs), ev.data])
	var stuck: bool = g.alive and g.pos == camp0 and moved == 0 and refuge == 0
	if stuck:
		return "the band stayed at its camp %s for %d days with nothing changed" % [camp0, BAND_DAYS]
	# before 0.63 (the 0.62 tree, this run): food 24 a head on day 4, 5 days of 24 under 40, two dead
	# by day 24 as winter came; now 63-68 through the autumn and nobody lost in the 24 days
	if BAND_DAYS <= 24 and (low_days > 2 or died > 0):
		return "they went hungry %d of %d days (under 40 a head) and %d died" % [low_days, BAND_DAYS, died]
	if low_days > BAND_DAYS / 2:
		return "they starved most of the time (%d of %d days under 40 a head)" % [low_days, BAND_DAYS]
	var names: Array = first.map(func(e): return String(e.name)) + [String(g.name)]
	var p := Array(Invariants.check(w, defs)).filter(func(x): return names.any(func(nm): return String(x).contains(nm)))   # (the world's own, from before: not theirs)
	return "" if p.is_empty() else "%s" % [p.slice(0, 4)]


## world14, the phone's day 239 rebuilt: the band down to Doran (the rest gone), it breaks up at
## midnight and he wanders alone at the east edge, starving and in a break. Before 0.63's wanderer
## rule he sat there until the season was out; now the next midnight he is taken in somewhere.
func playtest_the_last_of_the_band_is_taken_in() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var doran = w.entities.get(1809)
	var g = w.entities.get(1815)
	if doran == null or g == null or not doran.alive or Groups.group_of(w, doran) != g:
		print("  (Doran of the Blackmere band isn't in this world)")
		return ""
	for e in Groups.members(w, g):
		if e != doran:
			e.alive = false
			e.died = w.time
			e.cause = "food"
	doran.needs["food"] = 0.0
	doran.needs["rest"] = 5.0
	var n0 := w.events.size()
	var gone_at := -1
	for h in 72:
		if doran.alive and doran.tier != 1:
			Tiers.step(w, defs, doran)
		w.time += Clock.HOUR
		Groups.hour(w, defs)
		if gone_at < 0 and not g.alive:
			gone_at = h
		if not _events(w, "took_refuge", n0).is_empty():
			break
	var took := _events(w, "took_refuge", n0)
	print("  band broke up: %s; %s" % [not g.alive, EventText.sentence(took[0], w, defs) if not took.is_empty() else "nobody took him in"])
	if g.alive:
		return "the band down to one should break up"
	if took.is_empty() or int(took[0].who[0]) != 1809:
		return "alone and starving, Doran should be taken in within two midnights (alive %s, wandering %s)" % [doran.alive, doran.ai.has("wandering")]
	var at := Places.home_id(w, doran)
	if at == "" or at == Places.home_id(w, w.pc_entity()):
		return "taken in at a village, not the player's home: '%s'" % at
	return ""


## world14: Tamsin, Hale and Bree had offered their lessons nearly every day for a week, all turned
## down. Every villager who could make an offer is put beside the player once an hour for eight
## days, every offer turned down: once the 0.62 rule has three refusals in a row of a lesson, that
## lesson is not offered again; nobody offers lessons day after day.
const LESSON_DAYS := 8
func playtest_lessons_turned_down_stay_at_rest() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var people := Places.members(w, home).filter(func(e): return e.id != w.pc and e.alive)
	var by_key := {}
	var lessons_by_day := []
	var at: Vector2i = pc.pos
	for d in LESSON_DAYS:
		var lessons := 0
		for h in 24:
			w.time += Clock.HOUR
			if Clock.daylight(w.time, defs.config.calendar) <= 0.0:
				continue
			for e in people:
				if e.ai.has("commit"):
					e.ai.erase("commit")
				e.pos = at + Vector2i(1, 0)
				var o: Dictionary = Offers.candidate(w, defs, e)
				if o.is_empty():
					continue
				Offers.make(w, defs, e, o)
				Commands.apply(w, defs, {"type": "answer", "accept": false})
				var k := "%s|%s" % [e.name, Offers.key_of(o)]
				by_key[k] = int(by_key.get(k, 0)) + 1
				if String(o.what) == "teach":
					lessons += 1
		lessons_by_day.append(lessons)
	var keys := by_key.keys()
	keys.sort()
	print("  offers turned down in %d days: %s" % [LESSON_DAYS, keys.map(func(k): return "%s x%d" % [k, by_key[k]])])
	print("  lessons a day: %s" % [lessons_by_day])
	for k in keys:
		if int(by_key[k]) > Offers.DECLINED_ROW:
			return "%s was offered %d times, turned down every time" % [k, by_key[k]]
	var late := 0
	for i in range(LESSON_DAYS / 2, LESSON_DAYS):
		late += int(lessons_by_day[i])
	if late > 1:
		return "lessons were still offered in the last %d days (%d)" % [LESSON_DAYS / 2, late]
	return ""
