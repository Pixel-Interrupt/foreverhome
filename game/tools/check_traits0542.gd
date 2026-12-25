extends SceneTree
## 0.54.2: the player's nature, earned (sim/systems/nature.gd). The player starts with no traits;
## an older world's player has the ones drawn for them cleared once on load (NPCs keep theirs);
## each trait is earned from what the player does (fights, running, healing, exploring, building,
## idling, steady work), held past its threshold and ahead of its opposite, at most two, fading
## slowly; each change is told once; with none, everything that reads traits is neutral; the
## village sheet names only earned traits for the player; it all saves and loads.
## tests/test_traits0542.py runs it.
##   godot --headless --path game --script res://tools/check_traits0542.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Nature := preload("res://sim/systems/nature.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Leanings := preload("res://sim/systems/leanings.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Share := preload("res://sim/systems/share.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-23T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var names := ["the_player_starts_with_none", "an_old_save_is_cleared_once", "map_traits_are_kept_as_earned",
			"bold_from_fighting", "timid_from_running", "caring_from_tending_and_giving", "curious_from_new_ground",
			"ambitious_from_building", "lazy_from_idling_while_work_waits", "steady_from_days_of_work",
			"opposites_and_the_margin", "points_fade", "at_most_two", "each_change_told_once",
			"none_held_reads_neutral", "the_village_sheet_names_only_earned_traits", "a_newcomer_and_the_one_who_steps_back",
			"it_saves_and_loads"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, with_people)
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, item: String, qty := 1) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _pts(e, t: String) -> float:
	return float(e.ai.get(Nature.MARKS, {}).get(t, 0)) / 100.0


func _count(e, deed: String) -> int:
	return int(e.ai.get(Nature.KEY, {}).get("n", {}).get(deed, 0))


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _nature_events(w: World, t: String, held: int) -> int:
	return _events(w, "nature").filter(func(ev): return String(ev.data.trait) == t and int(ev.data.held) == held).size()


func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


## A walkable tile outside every place's area (wolves give up on anyone inside a settlement).
func _wild_tile(w: World, from: Vector2i, margin := 6) -> Vector2i:
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.warmth_at(p) > 0.0:
					continue
				var clear := true
				for pl in w.map.places:
					var a := Places.area(w, pl.id)
					var ddx := maxi(a.position.x - p.x, maxi(0, p.x - (a.end.x - 1)))
					var ddy := maxi(a.position.y - p.y, maxi(0, p.y - (a.end.y - 1)))
					if maxi(ddx, ddy) < margin:
						clear = false
				if clear:
					return p
	return Vector2i(-1, -1)


func _until_over(w: World, minutes: int) -> void:
	for i in minutes:
		Sim.run(w, defs, 60)
		var fighting := false
		for id in w.entity_ids():
			if not w.entities[id].combat.is_empty():
				fighting = true
		if not fighting:
			return


## Runs to the next game hour and one tick past, so the hour's turn has read what happened.
func _to_next_hour(w: World) -> void:
	Sim.run(w, defs, Clock.HOUR - w.time % Clock.HOUR + Sim.TICK)


func _fed(e) -> void:
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _reload(w: World) -> World:
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	if back.world == null:
		return null
	var w2: World = back.world
	w2._defs = defs
	w2.checks = true
	return w2


func _problems(w: World) -> String:
	var pr := Invariants.check(w, defs)
	return "" if pr.is_empty() else "invariants: %s" % [pr]


# --- scenarios --------------------------------------------------------------------------------

func the_player_starts_with_none() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if not Nature.earned(pc) or not pc.ai[Nature.MARKS].is_empty():
		return "a new world's player should start with an empty tally: %s" % [pc.ai.get(Nature.MARKS)]
	if not Traits.of(defs, pc).is_empty():
		return "a new player should have no traits: %s" % [Traits.of(defs, pc)]
	if Traits.words(defs, pc) != "":
		return "nothing to say of a new player's nature"
	for nm in ["Orrin", "Hale", "Bree"]:
		var o = _who(w, nm)
		if o != null and Traits.of(defs, o).size() != 2:
			return "%s should still have two traits: %s" % [nm, Traits.of(defs, o)]
	# a day of ordinary time changes nothing held
	for h in 24:
		_fed(pc)
		Sim.run(w, defs, Clock.HOUR)
	if not Traits.of(defs, pc).is_empty():
		return "a day of nothing in particular shouldn't make a nature: %s %s" % [Traits.of(defs, pc), pc.ai[Nature.MARKS]]
	return _problems(w)


func an_old_save_is_cleared_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	# a world from before 0.54.2: no tally, and the traits hashed from the id
	pc.ai.erase(Nature.MARKS)
	pc.ai.erase(Nature.KEY)
	var drawn: Array = Traits.of(defs, pc).duplicate()
	if drawn.size() != 2:
		return "an old player should have had two drawn traits: %s" % [drawn]
	var npc_traits := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e != pc:
			npc_traits[id] = Traits.of(defs, e).duplicate()
	var w2 := _reload(w)
	if w2 == null:
		return "reload failed"
	var pc2 := w2.pc_entity()
	if not Traits.of(defs, pc2).is_empty() or not Nature.earned(pc2):
		return "the drawn traits %s should be cleared on load: %s" % [drawn, pc2.ai.get("traits")]
	for id in npc_traits:
		if str(Traits.of(defs, w2.entities[id])) != str(npc_traits[id]):
			return "%s keeps their traits: %s -> %s" % [w2.entities[id].name, npc_traits[id], Traits.of(defs, w2.entities[id])]
	# once: an earned trait survives the next load
	pc2.ai[Nature.MARKS]["bold"] = 2000
	Nature.update(w2, defs, pc2)
	if Traits.of(defs, pc2) != ["bold"]:
		return "20 points of bold should be held: %s" % [Traits.of(defs, pc2)]
	var w3 := _reload(w2)
	if w3 == null or Traits.of(defs, w3.pc_entity()) != ["bold"] or _pts(w3.pc_entity(), "bold") != 20.0:
		return "an earned trait isn't cleared by the next load: %s" % [w3.pc_entity().ai.get("traits") if w3 != null else "no world"]
	var held_events := _nature_events(w3, "bold", 1)
	if held_events != 1:
		return "becoming bold should be one event: %d" % held_events
	return _problems(w3)


func map_traits_are_kept_as_earned() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.ai.erase(Nature.MARKS)
	pc.ai.erase(Nature.KEY)
	pc.ai["traits"] = ["caring", "curious"]
	pc.ai["traits_from_map"] = true
	var w2 := _reload(w)
	var pc2 := w2.pc_entity()
	if str(Traits.of(defs, pc2)) != str(["caring", "curious"]) or _pts(pc2, "caring") != float(Nature.cfg(defs).hold):
		return "map traits should stay, as points at the threshold: %s %s" % [pc2.ai.get("traits"), pc2.ai.get(Nature.MARKS)]
	return ""


func bold_from_fighting() -> String:
	var w := _world(5, false)
	var pc := w.pc_entity()
	pc.pos = _wild_tile(w, pc.pos)
	_give(w, pc, "spear")
	Combat.set_stance(w, defs, pc, "aggressive", "melee")
	var fights := 0
	# 0.70: until bold *and* a wolf brought down. A wolf at 0 HP breaks on 2d10 > WIL 10, 55% of
	# the time, and runs (the data: "usually runs"); 0.70's founding draws (the new herds) moved the
	# rolls so five wolves in a row ran and bold came first. Up to 12 fights: no kill in 12 is a few in a thousand.
	for i in 12:
		pc.hp_max = 60
		pc.hp = 60
		pc.attributes["strength"] = 14
		_fed(pc)
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 1))
		var err := Commands.apply(w, defs, {"type": "attack", "target": wolf.id})
		if err != "":
			return "attack: %s" % err
		_until_over(w, 90)
		_to_next_hour(w)
		if not pc.alive:
			return "the player shouldn't die with 60 HP and a spear"
		fights += 1
		if "bold" in Traits.of(defs, pc) and _count(pc, "hunted_danger") >= 1:
			break
	if _count(pc, "fight_stood") < 1 or _count(pc, "fight_started") < 1:
		return "fights stood and picked should count: %s" % [pc.ai.get(Nature.KEY, {}).get("n")]
	if _count(pc, "hunted_danger") < 1:
		return "a wolf brought down should count: %s" % [pc.ai.get(Nature.KEY, {}).get("n")]
	if not "bold" in Traits.of(defs, pc):
		return "%d wolf fights should make the player bold: %.1f points" % [fights, _pts(pc, "bold")]
	print("  bold after %d wolf fights (%.1f points: %s)" % [fights, _pts(pc, "bold"), pc.ai[Nature.KEY].n])
	return _problems(w)


func timid_from_running() -> String:
	var w := _world(5, false)
	var pc := w.pc_entity()
	pc.pos = _wild_tile(w, pc.pos)
	var ran := 0
	for i in 6:
		pc.hp_max = 60
		pc.hp = 60
		_fed(pc)
		Combat.set_stance(w, defs, pc, "defensive", "melee")
		var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, 1))
		wolf.needs["food"] = 20.0
		Combat.engage(w, defs, wolf, pc)
		Sim.run(w, defs, 30)
		Commands.apply(w, defs, {"type": "flee"})
		_until_over(w, 90)
		_to_next_hour(w)
		if not pc.alive:
			return "running from a wolf with 60 HP shouldn't kill the player"
		ran = _count(pc, "fled")
	if ran < 1 or _pts(pc, "timid") <= 0.0:
		return "running from fights should count toward timid: fled %d, %s" % [ran, pc.ai[Nature.MARKS]]
	if _pts(pc, "bold") > 0.0 and _count(pc, "fight_stood") > 0:
		return "a fight run from is not a fight stood: %s" % [pc.ai[Nature.KEY].n]
	# paying a band off and handing over are timid too (the events as Story writes them)
	w.record("paid_tribute", [pc.id], {"far": 0, "name": "x", "worth": 5, "items": {}, "place": "homestead"})
	w.record("tribute_refused", [pc.id], {"far": 0, "name": "x", "lapsed": false, "place": "homestead"})
	var t0 := _pts(pc, "timid")
	var b0 := _pts(pc, "bold")
	_to_next_hour(w)
	if _pts(pc, "timid") - t0 < 2.9 or _pts(pc, "bold") - b0 < 1.9:
		return "tribute paid is timid (3), refused bold (2): %.1f %.1f" % [_pts(pc, "timid") - t0, _pts(pc, "bold") - b0]
	print("  ran %d times: timid %.1f" % [ran, _pts(pc, "timid")])
	return _problems(w)


func caring_from_tending_and_giving() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.skills["medicine"] = 6.0
	hale.pos = _tile_at(w, pc.pos, 1)
	hale.action = null
	for i in 3:
		Injuries.inflict(w, defs, hale, "deep_cut")
		var err := Commands.apply(w, defs, {"type": "treat", "target": hale.id})
		if err != "":
			return "treat: %s" % err
		w.time += Sim.TICK
	_give(w, pc, "spear", 2)
	var gerr := Commands.apply(w, defs, {"type": "gift", "of": hale.id, "item": "spear"})
	if gerr.begins_with("Give") or _events(w, "gift").is_empty():
		return "gift: %s" % gerr
	_to_next_hour(w)
	if _count(pc, "treated") != 3 or _count(pc, "gift") != 1:
		return "three cuts tended and a gift: %s" % [pc.ai[Nature.KEY].get("n")]
	if absf(_pts(pc, "caring") - 11.0) > 0.01:
		return "3 x 3 + 2 points of caring, got %.2f" % _pts(pc, "caring")
	# being treated yourself is not caring
	Injuries.inflict(w, defs, pc, "deep_cut")
	hale.skills["medicine"] = 6.0
	Commands.apply(w, defs, {"type": "treat", "who": hale.id, "target": pc.id})
	_to_next_hour(w)
	if absf(_pts(pc, "caring") - 11.0) > 0.01:
		return "being tended isn't the player's kindness: %.2f" % _pts(pc, "caring")
	return _problems(w)


func curious_from_new_ground() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var to := _wild_tile(w, pc.pos + Vector2i(60, 40))
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y})
	if err != "":
		return "walk_to: %s" % err
	for i in 12:
		_fed(pc)
		Sim.run(w, defs, Clock.HOUR)
		if pc.action == null:
			break
	_to_next_hour(w)
	if _count(pc, "explored") < 1 or _pts(pc, "curious") <= 0.0:
		return "a walk into new country should count: %s %s" % [pc.ai[Nature.KEY].get("n"), pc.ai[Nature.MARKS]]
	# a ruin searched and a plan learned (as Ruins and Plans write them)
	var c0 := _pts(pc, "curious")
	w.record("searched_ruin", [pc.id], {"what": "nothing"})
	w.record("learned_plan", [pc.id], {"plan": "well", "how": "studied"}, true)
	_to_next_hour(w)
	if absf(_pts(pc, "curious") - c0 - 5.0) > 0.01:
		return "a ruin (2) and a plan (3): %.2f" % (_pts(pc, "curious") - c0)
	print("  explored %d stretches: curious %.1f" % [_count(pc, "explored"), _pts(pc, "curious")])
	return _problems(w)


func ambitious_from_building() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot := Vector2i(-1, -1)
	for r in range(2, 12):
		for dx in range(-r, r + 1):
			var p: Vector2i = pc.pos + Vector2i(dx, r)
			if spot.x < 0 and Commands.apply(w, defs, {"type": "place_plan", "structure": "drying_rack", "x": p.x, "y": p.y}) == "":
				spot = p
	if spot.x < 0:
		return "nowhere to lay a drying rack"
	var plan = null
	for pl in w.plans:
		if pl.type == "drying_rack":
			plan = pl
	for inp in defs.get_def("structures", "drying_rack").build.inputs:
		_give(w, pc, inp.item, int(inp.qty))
	pc.pos = _tile_at(w, Vector2i(plan.pos[0], plan.pos[1]), 1)
	var err := Commands.apply(w, defs, {"type": "build", "plan": plan.id})
	if err != "":
		return "build: %s" % err
	for i in 12:
		_fed(pc)
		Sim.run(w, defs, Clock.HOUR)
		if not _events(w, "built").filter(func(ev): return int(ev.who[0]) == pc.id).is_empty():
			break
	_to_next_hour(w)
	var hrs := float(defs.get_def("structures", "drying_rack").build.labour_hours)
	if _count(pc, "built") != 1 or absf(_pts(pc, "ambitious") - hrs / float(Nature.cfg(defs).built_hours)) > 0.011:
		return "a drying rack raised is %.1f points of ambitious: %s %s" % [hrs / 10.0, pc.ai[Nature.KEY].get("n"), pc.ai[Nature.MARKS]]
	# a life aim reached, a hut's worth
	w.record("achieved", [pc.id], {"goal": "build", "skill": ""}, true)
	w.record("built", [pc.id], {"structure": -1, "type": "hut"}, true)
	_to_next_hour(w)
	if _pts(pc, "ambitious") < 12.0:
		return "an aim (6) and a hut (6) on top: %.1f" % _pts(pc, "ambitious")
	return _problems(w)


func lazy_from_idling_while_work_waits() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	# by day at home, with the household wanting things (a new homestead always does)
	while w.time % Clock.DAY != 8 * Clock.HOUR:
		w.time += Sim.TICK
	var Priorities = load("res://sim/systems/priorities.gd")
	if Priorities.of(w, defs, pc).is_empty():
		return "a new homestead should want something"
	_fed(pc)
	var err := Commands.apply(w, defs, {"type": "wait", "hours": 8})
	if err != "":
		return "wait: %s" % err
	var first := _count(pc, "idle_hour")
	if first != int(Nature.cfg(defs).idle.most_a_day):
		return "8 idle hours by day: %d of a most of %d after %d of grace" % [first, int(Nature.cfg(defs).idle.most_a_day), int(Nature.cfg(defs).idle.grace)]
	# a night's waiting is not idling (asleep or not, it is dark)
	Sim.run(w, defs, (Clock.DAY - w.time % Clock.DAY) + 1 * Clock.HOUR)
	if _count(pc, "idle_hour") != first:
		return "the night isn't idle: %d" % _count(pc, "idle_hour")
	# an hour's work breaks the run
	var before := _count(pc, "idle_hour")
	while w.time % Clock.DAY < 8 * Clock.HOUR:
		Sim.run(w, defs, Clock.HOUR)
	for h in 6:
		_fed(pc)
		Share.credit(w, defs, pc, 1.0)   # (what every round of work calls)
		Sim.run(w, defs, Clock.HOUR)
	if _count(pc, "idle_hour") != before:
		return "hours with work done aren't idle"
	for d in 4:
		while w.time % Clock.DAY != 8 * Clock.HOUR:
			Sim.run(w, defs, Sim.TICK if w.time % Clock.HOUR != 0 else Clock.HOUR)
		_fed(pc)
		Commands.apply(w, defs, {"type": "wait", "hours": 9})
	if not "lazy" in Traits.of(defs, pc):
		return "five days of idling should make the player lazy: %.1f points" % _pts(pc, "lazy")
	if _nature_events(w, "lazy", 1) != 1:
		return "known as lazy: one event, got %d" % _nature_events(w, "lazy", 1)
	print("  lazy at %.1f points from %d idle hours" % [_pts(pc, "lazy"), _count(pc, "idle_hour")])
	return _problems(w)


func steady_from_days_of_work() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var hrs := float(Nature.cfg(defs).steady.hours)
	for d in 14:
		Sim.run(w, defs, (10 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY) % Clock.DAY)
		_fed(pc)
		Share.credit(w, defs, pc, hrs + 0.5)   # the day's work (what Work, Building, Wear, Fire credit)
		Sim.run(w, defs, 15 * Clock.HOUR)
	var days := _count(pc, "steady_day")
	if days != 14 - int(Nature.cfg(defs).steady.from_days) + 1:
		return "14 days of work in a row: %d steady days counted" % days
	if not "steady" in Traits.of(defs, pc):
		return "14 working days should make the player steady: %.1f" % _pts(pc, "steady")
	# a day with too little breaks the run
	var run := int(pc.ai[Nature.KEY].get("s", 0))
	pc.conditions.clear()   # (well and fed: the sick aren't expected to work, and keep their run, by design; 0.89's world gave a chill here)
	_fed(pc)
	Sim.run(w, defs, Clock.DAY)
	if int(pc.ai[Nature.KEY].get("s", 0)) != 0:
		return "an idle day should end the run of %d" % run
	print("  steady at %.1f points after 14 days" % _pts(pc, "steady"))
	return _problems(w)


func opposites_and_the_margin() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var m: Dictionary = pc.ai[Nature.MARKS]
	m["bold"] = 1400
	Nature.update(w, defs, pc)
	if not Traits.of(defs, pc).is_empty():
		return "14 points is short of 15"
	m["bold"] = 2000
	m["timid"] = 1600
	Nature.update(w, defs, pc)
	if not Traits.of(defs, pc).is_empty():
		return "bold 20 against timid 16 is inside the margin: %s" % [Traits.of(defs, pc)]
	m["timid"] = 1400
	Nature.update(w, defs, pc)
	if Traits.of(defs, pc) != ["bold"]:
		return "bold 20 against timid 14 is bold: %s" % [Traits.of(defs, pc)]
	m["timid"] = 1900
	Nature.update(w, defs, pc)
	if Traits.of(defs, pc) != ["bold"]:
		return "held bold stays while timid hasn't overtaken it: %s" % [Traits.of(defs, pc)]
	m["timid"] = 2600
	Nature.update(w, defs, pc)
	if Traits.of(defs, pc) != ["timid"]:
		return "timid 26 against bold 20 turns it: %s" % [Traits.of(defs, pc)]
	m["ambitious"] = 3000
	m["lazy"] = 3000
	Nature.update(w, defs, pc)
	if "ambitious" in Traits.of(defs, pc) or "lazy" in Traits.of(defs, pc):
		return "even ambitious and lazy: neither: %s" % [Traits.of(defs, pc)]
	return ""


func points_fade() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.ai[Nature.MARKS]["caring"] = 2000
	var sd := int(defs.config.calendar.season_days)
	for d in sd:   # (the day's turn, as Sim runs it)
		w.time += Clock.DAY
		Nature.day(w, defs)
	var left := _pts(pc, "caring")
	var want := 20.0 * (1.0 - float(Nature.cfg(defs).decay_season))
	if absf(left - want) > 0.3:
		return "a season fades %d%%: %.2f, wanted ~%.2f" % [roundi(float(Nature.cfg(defs).decay_season) * 100.0), left, want]
	# and a cap
	pc.ai[Nature.MARKS]["bold"] = 0
	for i in 40:
		Nature.add(w, defs, pc, "raid_foiled")
	if _pts(pc, "bold") != float(Nature.cfg(defs).cap):
		return "points stop at the cap: %.1f" % _pts(pc, "bold")
	return ""


func at_most_two() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var m: Dictionary = pc.ai[Nature.MARKS]
	m["bold"] = 3000
	m["caring"] = 2500
	m["curious"] = 2000
	Nature.update(w, defs, pc)
	if Traits.of(defs, pc) != ["bold", "caring"]:
		return "the two strongest: %s" % [Traits.of(defs, pc)]
	m["curious"] = 2700
	Nature.update(w, defs, pc)
	if Traits.of(defs, pc) != ["bold", "caring"]:
		return "a held trait counts its stick: curious 27 doesn't unseat caring 25: %s" % [Traits.of(defs, pc)]
	m["curious"] = 4000
	Nature.update(w, defs, pc)
	if str(Traits.of(defs, pc)) != str(["curious", "bold"]):
		return "curious 40 takes caring's place: %s" % [Traits.of(defs, pc)]
	if _nature_events(w, "caring", 0) != 1:
		return "no longer thought caring, once"
	return ""


func each_change_told_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.ai[Nature.MARKS]["curious"] = 2000
	for i in 5:
		Nature.update(w, defs, pc)
		_to_next_hour(w)
	if _nature_events(w, "curious", 1) != 1:
		return "known as curious: once, got %d" % _nature_events(w, "curious", 1)
	pc.ai[Nature.MARKS]["curious"] = 500
	for i in 5:
		Nature.update(w, defs, pc)
	if _nature_events(w, "curious", 0) != 1:
		return "no longer curious: once, got %d" % _nature_events(w, "curious", 0)
	var held: Dictionary = _events(w, "nature")[0]
	var lost: Dictionary = _events(w, "nature")[1]
	var a := EventText.sentence(held, w, defs)
	var b := EventText.sentence(lost, w, defs)
	if not a.contains("known as curious") or not b.contains("no longer thought curious"):
		return "the history's words: '%s' / '%s'" % [a, b]
	if w.events.filter(func(ev): return ev.kind == "nature").size() != 2:
		return "both go in the history"
	return ""


func none_held_reads_neutral() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if not Traits.of(defs, pc).is_empty():
		return "no traits"
	for g in defs.ids("goals"):
		if Traits.goal_mult(defs, pc, g) != 1.0:
			return "no traits weigh no aim: %s" % g
	if Share.work_mult(w, defs, pc) != 1.0:
		return "no lazy, a full day's work"
	var st: Dictionary = Stances.preferred(w, defs, pc)
	if String(st.intent) == "" or String(st.why).contains("timid") or String(st.why).contains("bold") or String(st.why).contains("caring"):
		return "a stance by build alone: %s" % [st]
	var v := Bent.view(w, defs, pc)
	var sum := 0.0
	for k in v:
		sum += float(v[k])
	if not v.is_empty() and absf(sum - 1.0) > 0.01:
		return "a view from aims and skills alone, still a whole: %s" % [v]
	for sk in defs.ids("skills"):
		Leanings.mult(pc, sk)
	Fellowship._by_nature(defs, pc, ["firebolt", "mend"])
	# the day's turn with a traitless player at its head
	w.time += Clock.DAY - w.time % Clock.DAY + 900
	Bent.day(w, defs)
	return _problems(w)


func the_village_sheet_names_only_earned_traits() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var pe = w.entities[int(w.place_ids[home])]
	Bent.day(w, defs)
	pe.ai[Bent.LEAD] = pc.id
	pc.ai.erase("aim")
	var s := Bent.why_words(w, defs, home)
	if s.contains("who head it"):
		return "with no trait earned and no aim, nothing of the player: '%s'" % s
	pc.ai["aim"] = {"id": "master_craft", "skill": "smithing", "since": w.time}
	s = Bent.why_words(w, defs, home)
	if not s.contains("You, who head it, live to"):
		return "the aim stands for the player when no trait is held: '%s'" % s
	pc.ai[Nature.MARKS]["bold"] = 2000
	Nature.update(w, defs, pc)
	s = Bent.why_words(w, defs, home)
	if not s.contains("You, who head it, are bold"):
		return "an earned trait is named: '%s'" % s
	for t in ["lazy", "timid"]:
		if s.contains(t):
			return "'%s' only when held: '%s'" % [t, s]
	# an NPC head as before
	var orrin = _who(w, "Orrin")
	var bpe = w.entities[int(w.place_ids["brackenford"])]
	bpe.ai[Bent.LEAD] = orrin.id
	s = Bent.why_words(w, defs, "brackenford")
	if not s.contains("Orrin, who heads it, is " + Traits.words(defs, orrin)):
		return "an NPC head's traits as ever: '%s'" % s
	return ""


func a_newcomer_and_the_one_who_steps_back() -> String:
	var w := _world()
	var old := w.pc_entity()
	old.ai[Nature.MARKS]["caring"] = 2500
	Nature.update(w, defs, old)
	var e := Newcomer.arrive(w, defs)
	if not Traits.of(defs, e).is_empty() or not Nature.earned(e):
		return "a newcomer starts with none: %s" % [Traits.of(defs, e)]
	if Nature.earned(old):
		return "the old player is one of the world's people now"
	var t: Array = Traits.of(defs, old)
	if t.size() != 2 or t[0] != "caring" or "caring" == t[1]:
		return "they keep what they came to be and have a second drawn: %s" % [t]
	return _problems(w)


func it_saves_and_loads() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.ai[Nature.MARKS]["bold"] = 1810
	pc.ai[Nature.MARKS]["caring"] = 640
	Nature.add(w, defs, pc, "fight_stood")
	Nature.update(w, defs, pc)
	_to_next_hour(w)
	var w2 := _reload(w)
	if w2 == null:
		return "reload failed"
	var a := w.pc_entity()
	var b := w2.pc_entity()
	if str(a.ai.get(Nature.MARKS)) != str(b.ai.get(Nature.MARKS)) or str(a.ai.get(Nature.KEY)) != str(b.ai.get(Nature.KEY)) or str(a.ai.get("traits")) != str(b.ai.get("traits")):
		return "the tally comes back as it was:\n %s %s\n %s %s" % [a.ai.get(Nature.MARKS), a.ai.get(Nature.KEY), b.ai.get(Nature.MARKS), b.ai.get(Nature.KEY)]
	for h in 30:
		_fed(a)
		_fed(b)
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	if str(a.ai.get(Nature.MARKS)) != str(b.ai.get(Nature.MARKS)) or str(a.ai.get(Nature.KEY)) != str(b.ai.get(Nature.KEY)):
		return "and goes on the same:\n %s %s\n %s %s" % [a.ai.get(Nature.MARKS), a.ai.get(Nature.KEY), b.ai.get(Nature.MARKS), b.ai.get(Nature.KEY)]
	return _problems(w2)
