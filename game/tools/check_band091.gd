extends SceneTree
## 0.91 snares and gathering bands (the designer's playtest notes). One scenario per point:
##  1. (0.96) hunting small game needs a sling or a bow in hand; a snare is made from a pole and a rope;
##  2. (0.96) hunting wears out no snare; a set snare breaks now and then on a catch (check_snare096);
##  3. (0.96) no household wants a snare as a tool; one with a hunter makes its line's snares from
##     the pole and rope in its stores;
##  4. (0.96) villagers with no sling or bow don't hunt small game (AI.household_foods), with one they may;
##  5. an old save (before 0.91): everyone who has hunted is given a snare, once (stamp `snare091`);
##     a newer save gets nothing;
##  6. a hunting band goes after deer and rabbits only (no boar, no wolf);
##  7. a band member at the ground keeps near the leader: further than Trip.STAY_NEAR they come back,
##     and work of their own begun under another order (foraging on a hunt) is put down for the trip's;
##  8. forage and fish bands: somewhere to go, the trip's own work done there, the outcome told in
##     their own words; a band still gathering may be sent somewhere else (`trip_where`).
## tests/test_band091.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_band091.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")
const AI := preload("res://sim/systems/ai.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Snares := preload("res://sim/systems/snares.gd")
const RANGED := ["sling", "bow", "longbow", "oaksung_longbow"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["a_snare_is_needed_and_made", "a_snare_breaks_now_and_then", "a_household_that_snares_makes_one",
			"no_snaring_without_a_snare", "an_old_save_keeps_its_snarers", "a_hunt_goes_for_deer_and_rabbits_only",
			"the_band_keeps_near_the_leader", "forage_and_fish_bands"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


## Into a season small game is about (spring, summer or autumn), by the clock alone.
func _in_season(w: World) -> void:
	var guard := 0
	while Clock.season(w.time, defs.config.calendar) == "winter" and guard < 200:
		w.time += Clock.DAY
		guard += 1


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _strip(w: World, e, item: String) -> void:
	var n := Inventory.count(e.inventory, item)
	if n > 0:
		Inventory.take(e.inventory, item, n)
		w.ledger_change(item, -n)


func _person(w: World, name: String, place: String, traits: Array, regard := 60.0, skills := {}) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	return e


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at) if e.id != w.pc else e.pos
		e.action = null


## A forest spot the player stands beside, in the bubble.
func _to_woods(w: World) -> Vector2i:
	var pc := w.pc_entity()
	var spot: Vector2i = AI._nearest_tag_spot(w, defs, pc.pos, "forest", "hunt_small_game")
	if spot.x >= 0:
		pc.pos = spot
		pc.action = null
	Tiers.update(w, defs)
	return spot


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A gathering band of the player's, set, joined by `people`, set out and arrived ("there").
func _band_there(w: World, k: String, people: Array) -> Variant:
	var pc := w.pc_entity()
	var why := Commands.apply(w, defs, {"type": "trip_set", "k": k, "to": "woods"})
	if why != "":
		return "trip_set %s: %s" % [k, why]
	_place_at(w, pc.pos, people)
	for e in people:
		Commands.apply(w, defs, {"type": "ask_join", "of": e.id})
	_place_at(w, pc.pos, people)
	why = Commands.apply(w, defs, {"type": "set_out"})
	if why != "":
		return "set_out: %s" % why
	var g = Trip.band_of(w, pc)
	var tr: Dictionary = Trip.state(g)
	var to := Vector2i(int(tr.x), int(tr.y))
	for i in 600:
		if String(Trip.state(g).get("stage", "")) == "there":
			return g
		if pc.action == null or pc.action.type != "walk":
			var spot: Vector2i = Places.free_beside(w, Rect2i(to, Vector2i.ONE), pc.pos)
			Commands.apply(w, defs, {"type": "walk_to", "x": (spot if spot.x >= 0 else to).x, "y": (spot if spot.x >= 0 else to).y})
		Sim.run(w, defs, 60)
		_keep_well([pc] + people)
	return "the band never got there (stage %s)" % String(Trip.state(g).get("stage", "?"))


# --- scenarios ----------------------------------------------------------------------------------

## 0.96: hunting small game wants a sling or a bow in hand (no snare: snares are set on the map,
## check_snare096); a snare is made from a pole and a rope.
func a_snare_is_needed_and_made() -> String:
	var w := _world()
	_in_season(w)
	var pc := w.pc_entity()
	for it in RANGED:
		_strip(w, pc, it)
	if not _to_woods(w).x >= 0:
		return "no woods near the player"
	var why: String = Work.check(w, defs, pc, "hunt_small_game").why
	if why != Tools.RANGED_WHY:
		return "hunting small game with nothing to shoot with says a sling or a bow is needed: '%s'" % why
	if not Tools.needed(defs, defs.get_def("processes", "hunt_small_game")).is_empty():
		return "hunt_small_game needs no tool carried: %s" % [Tools.needed(defs, defs.get_def("processes", "hunt_small_game"))]
	var mk: Dictionary = defs.get_def("processes", "make_snare")
	var ins: Array = mk.inputs.map(func(i): return String(i.item))
	if String(mk.get("kind", "")) != "craft" or not "poles" in ins or not "rope" in ins:
		return "a snare is a craft from a pole and a rope: %s" % [ins]
	_give(w, pc.inventory, "poles", 1)
	_give(w, pc.inventory, "rope", 1)
	var w0: int = Inventory.count(pc.inventory, "snare")
	Work._complete(w, defs, pc, "make_snare", null)
	if Inventory.count(pc.inventory, "snare") != w0 + 1 or Inventory.count(pc.inventory, "poles") != 0 or Inventory.count(pc.inventory, "rope") != 0:
		return "making a snare turns a pole and a rope into a snare"
	_give(w, pc.inventory, "sling", 1)
	why = Work.check(w, defs, pc, "hunt_small_game").why
	if why != "":
		return "with a sling in hand it can be done: '%s'" % why
	return _problems(w)


## 0.96: a snare is no tool worn out by hunting now; a set one breaks now and then on a catch
## (`breaks_in_use` x Snares.BREAK_MULT), the rabbit torn free.
func a_snare_breaks_now_and_then() -> String:
	var w := _world()
	_in_season(w)
	var pc := w.pc_entity()
	_give(w, pc.inventory, "snare", 1)
	var s0: int = w.rng.state
	if Tools.wear_out(w, defs, pc, defs.get_def("processes", "hunt_small_game")) != "" or w.rng.state != s0:
		return "hunting small game wears out nothing and draws nothing"
	var p := float(defs.get_def("items", "snare").get("breaks_in_use", 0.0)) * Snares.BREAK_MULT
	if p <= 0.0 or p > 0.2:
		return "a snare breaks now and then, not often: %s" % p
	var sn := Snares._raise(w, defs, pc.pos + Vector2i(30, 0), -1, "")
	var broke := 0
	for i in 400:
		sn.erase("sprung")
		Snares._catch(w, defs, sn, i)
		if Snares.state(sn) == "broke":
			broke += 1
	if broke < roundi(400 * p * 0.4) or broke > roundi(400 * p * 1.8):
		return "in 400 catches about %d snares break, not %d" % [roundi(400 * p), broke]
	return ""


## 0.96: no household wants a snare as a tool any more (no work needs one carried); a household with
## a hunter makes its line's snares from the pole and rope in its stores (Snares._snare_for).
func a_household_that_snares_makes_one() -> String:
	var w := _world()
	_in_season(w)
	var hid := "brackenford"
	var people: Array = Places.members(w, hid)
	if people.is_empty():
		return "(no Brackenford folk)"
	for o in people:
		_strip(w, o, "snare")
		o.skills["hunting"] = 2.0
	var home := Places.area(w, hid)
	for st in Places.stores(w, defs, home):
		for it in ["snare", "rope", "thatch", "poles"]:
			var n := Inventory.count(st.storage, it)
			if n > 0:
				Inventory.take(st.storage, it, n)
				w.ledger_change(it, -n)
	for x in Tools.wants(w, defs, hid, people):
		if String(x.fam.get("id", "")) == "snare":
			return "no household wants a snare as a tool"
	var hunters := Snares._hunters(w, defs, people)
	var st = Places.stores(w, defs, home)[0]
	if Snares._snare_for(w, defs, hunters, home, st):
		return "nothing to make one from: no snare"
	_give(w, st.storage, "poles", 1)
	_give(w, st.storage, "rope", 1)
	if not Snares._snare_for(w, defs, hunters, home, st) or Inventory.count(st.storage, "rope") != 0:
		return "a pole and a rope in the stores make one"
	w.ledger_change("snare", 1)   # (_snare_for hands the snare on to be set: here it is set nowhere)
	Inventory.add(st.storage, "snare", 1)
	return _problems(w)


## 0.96: villagers with no sling or bow carried don't hunt small game (AI.household_foods leaves it
## out, as Tools.available does); with one, they may; the day step the same.
func no_snaring_without_a_snare() -> String:
	var w := _world()
	_in_season(w)
	var e = _person(w, "Teg", "homestead", ["steady"], 40.0, {"hunting": 8})
	for it in RANGED:
		_strip(w, e, it)
	if "hunt_small_game" in AI.household_foods(w, defs, e):
		return "without a sling or a bow, hunting small game isn't among their foods"
	_give(w, e.inventory, "sling", 1)
	if not "hunt_small_game" in AI.household_foods(w, defs, e):
		return "with a sling carried, it is among their foods"
	var into: Array = e.inventory
	_strip(w, e, "sling")
	var hours := Chronicle._work(w, defs, e, "hunt_small_game", 8.0, into, 20, {}, {})
	if hours > 0.0:
		return "the day step doesn't hunt without a sling or a bow (%.1f h)" % hours
	_give(w, e.inventory, "sling", 1)
	hours = Chronicle._work(w, defs, e, "hunt_small_game", 8.0, into, 20, {}, {})
	if hours <= 0.0:
		return "the day step hunts with a sling carried"
	return _problems(w)


func an_old_save_keeps_its_snarers() -> String:
	var w := _world()
	var hunters := []
	for o in w.living_people():
		_strip(w, o, "snare")
	var a = _person(w, "Ash", "homestead", ["steady"], 40.0, {"hunting": 3})
	var b = _person(w, "Bel", "homestead", ["steady"], 40.0, {"hunting": 0.5})
	_strip(w, a, "snare")
	_strip(w, b, "snare")
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	if not d.has("snare091"):
		return "a save from this build is stamped snare091"
	var newer := Codec.from_dict(d, defs)
	if newer.world == null:
		return "reload: %s" % newer.get("fatal", "")
	if Inventory.count(newer.world.entities[a.id].inventory, "snare") != 0:
		return "a newer save gets no snares"
	var old: Dictionary = Codec.to_dict(w, defs, "t")
	old.erase("snare091")
	old["game_version"] = "0.90.0"
	var r := Codec.from_dict(old, defs)
	if r.world == null:
		return "reload old: %s" % r.get("fatal", "")
	var w2: World = r.world
	if Inventory.count(w2.entities[a.id].inventory, "snare") != 1:
		return "someone who has hunted is given a snare"
	if Inventory.count(w2.entities[b.id].inventory, "snare") != 0:
		return "someone below the hunting level isn't"
	w2._defs = defs
	var p := Invariants.check(w2, defs)
	if not p.is_empty():
		return "the ledger holds after the gift: %s" % [p]
	return ""


func a_hunt_goes_for_deer_and_rabbits_only() -> String:
	var w := _world()
	_in_season(w)
	var pc := w.pc_entity()
	if _to_woods(w).x < 0:
		return "no woods"
	var h = _person(w, "Hob", "homestead", ["bold"], 70.0, {"hunting": 6, "ranged": 3})
	_give(w, h.inventory, "snare", 1)
	var g = _band_there(w, "hunt", [h])
	if g is String:
		return g
	_keep_well([pc, h])
	h.action = null
	h.combat = {}
	var near := func(aid: String):
		var at: Vector2i = Places.free_beside(w, Rect2i(h.pos + Vector2i(3, 0), Vector2i.ONE), h.pos)
		return Animals.spawn_at(w, defs, aid, at if at.x >= 0 else h.pos + Vector2i(3, 0))
	var boar = near.call("boar")
	if boar == null:
		return "(no boar could be set down)"
	boar.hostile = false
	Trip._hunt_minute(w, defs, h, pc, g)
	if not h.combat.is_empty():
		return "a hunting band doesn't go after a boar"
	boar.alive = false
	h.action = null
	var rabbit = near.call("rabbit")
	if rabbit == null:
		return "(no rabbit could be set down)"
	Trip._hunt_minute(w, defs, h, pc, g)
	if h.combat.is_empty() or int(h.combat.get("target", -1)) != int(rabbit.id):
		return "a hunting band goes after a rabbit in sight: %s" % [h.combat]
	return ""


func the_band_keeps_near_the_leader() -> String:
	var w := _world()
	_in_season(w)
	var pc := w.pc_entity()
	if _to_woods(w).x < 0:
		return "no woods"
	var h = _person(w, "Hale", "homestead", ["steady"], 70.0, {"hunting": 6, "foraging": 6})
	_give(w, h.inventory, "snare", 1)
	var g = _band_there(w, "hunt", [h])
	if g is String:
		return g
	for id in w.entity_ids():   # (no game about to go after: this is about where they work)
		var a = w.entities[id]
		if a.kind == "animal" and int(a.owner) < 0:
			a.alive = false
	_keep_well([pc, h])
	# foraging begun under another order, beside the leader: put down for the trip's own work
	h.combat = {}
	h.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	h.action = {"type": "work", "process": "forage_berries", "repeat": true, "since": w.time}
	Trip._hunt_minute(w, defs, h, pc, g)
	if h.action != null and String(h.action.get("process", "")) == "forage_berries":
		return "a hunter at the ground doesn't keep on foraging: %s" % [h.action]
	# far from the leader (the leader walked on): they come back
	var far_at := Vector2i(-1, -1)
	for r in range(Trip.STAY_NEAR + 3, Trip.STAY_NEAR + 12):
		for dv in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
			var p: Vector2i = pc.pos + dv
			if w.map.walkable(p) and w.structure_at(p) == null:
				far_at = p
				break
		if far_at.x >= 0:
			break
	if far_at.x < 0:
		return "(no walkable tile out past STAY_NEAR)"
	h.pos = far_at
	h.action = {"type": "work", "process": "hunt_small_game", "repeat": true, "since": w.time}
	Trip._hunt_minute(w, defs, h, pc, g)
	if h.action == null or h.action.type != "walk":
		return "one of the band too far from the leader walks back to them: %s" % [h.action]
	var dest: Vector2i = load("res://sim/systems/roads.gd").dest(h.action)
	if Combat.dist(dest, pc.pos) > Trip.STAY_NEAR:
		return "...to beside the leader (going to %s, the leader at %s)" % [dest, pc.pos]
	# walking a few minutes brings them within reach; then they take up the trip's work again
	for i in 60:
		Sim.run(w, defs, 60)
		_keep_well([pc, h])
		if Combat.dist(h.pos, pc.pos) <= Trip.STAY_NEAR:
			break
	if Combat.dist(h.pos, pc.pos) > Trip.STAY_NEAR:
		return "they reach the leader (at %d tiles)" % Combat.dist(h.pos, pc.pos)
	return _problems(w)


func forage_and_fish_bands() -> String:
	for k in ["forage", "fish"]:
		var w := _world()
		_in_season(w)
		var pc := w.pc_entity()
		if not k in Trip.KINDS:
			return "%s is a trip" % k
		var to: Array = Trip.targets(w, defs, pc, k)
		if to.is_empty():
			return "a %s band has somewhere to go" % k
		var f = _person(w, "Fen", "homestead", ["steady", "curious"], 70.0, {"foraging": 6, "hunting": 6})
		var g = _band_there(w, k, [f])
		if g is String:
			return "%s: %s" % [k, g]
		_keep_well([pc, f])
		for id in w.entity_ids():
			var a = w.entities[id]
			if a.kind == "animal" and int(a.owner) < 0:
				a.alive = false
		f.action = null
		f.combat = {}
		var worked := ""
		for i in 40:
			Trip._hunt_minute(w, defs, f, pc, g)
			if f.action != null and f.action.type == "work":
				worked = String(f.action.get("process", ""))
				break
			Sim.run(w, defs, 60)
			_keep_well([pc, f])
		if not worked in Trip.GATHERS[k]:
			return "a %s band works at its own (%s), not '%s'" % [k, Trip.GATHERS[k], worked]
		if not f.combat.is_empty():
			return "a %s band goes after no beast" % k
		var words: String = EventText.trip_outcome_words("hunted", k)
		if words == EventText.trip_outcome_words("hunted", "hunt"):
			return "a %s band's day out is told in its own words" % k
	# a band still gathering, sent somewhere else of its kind
	var w2 := _world()
	_in_season(w2)
	var pc2 := w2.pc_entity()
	if Commands.apply(w2, defs, {"type": "trip_set", "k": "hunt", "to": "woods"}) != "":
		return "set a hunt"
	var others: Array = Trip.targets(w2, defs, pc2, "hunt").filter(func(t): return String(t.to) != "woods")
	if others.is_empty():
		return "(only one hunting ground here)"
	var why := Commands.apply(w2, defs, {"type": "trip_where", "to": String(others[0].to)})
	if why != "":
		return "trip_where: %s" % why
	var tr: Dictionary = Trip.state(Trip.band_of(w2, pc2))
	if String(tr.to) != String(others[0].to) or int(tr.x) != int(others[0].x) or String(tr.k) != "hunt":
		return "the band goes to the new ground: %s" % [tr]
	return ""
