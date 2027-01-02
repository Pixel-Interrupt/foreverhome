extends SceneTree
## Bands for your own endeavours (0.67, sim/systems/trip.gd). A trip is set (raid, caravan, hunt,
## patrol) and a band gathered for it: who says yes and why (a timid villager won't raid, a bold one
## will; a hunter to a hunt), a volunteer comes and offers, members gather to the leader; a head
## setting out with a band leaves a stand-in who decides by their own nature (timid pays off, bold
## fights) and the head hears of it as news; alone, the petition reaches the head as before. Each
## trip comes to an end with its real effects (a raid's goods, grudge and name; a caravan's dealings,
## to a village and beyond a gate; a hunt's meat; a patrol's fight), away from the player and in a
## skip too; a save mid-trip goes on exactly; the player's newest world loads and goes on. Ledger and
## invariants after each. tests/test_trip067.py runs it. Prints PASS/FAIL per scenario, then
## "ALL PASS" or "FAILED n". `--playtest <world file>` for the old-world scenario.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const News := preload("res://sim/systems/news.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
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
	for name in ["a_trip_is_set_and_only_one", "a_band_left_on_another_map_doesnt_hide_the_new_one", "a_timid_villager_refuses_a_raid_a_bold_one_joins", "a_hunter_to_a_hunt_and_anyone_may_be_asked",
			"a_volunteer_turns_up", "members_gather_to_the_leader", "a_stand_in_decides_by_nature_and_the_head_hears_of_it", "a_stand_in_decides_but_sets_nothing",
			"alone_the_petition_reaches_the_head", "a_raid_ends_with_its_effects", "a_caravan_to_a_village", "a_guard_deals_nothing_and_your_own_trading_counts", "a_caravan_alone_only_arrives", "a_caravan_is_over_once_you_are_in_the_village", "a_caravan_beyond_the_gate", "a_caravan_alone_to_the_gate",
			"a_hunt", "a_night_out_with_the_band", "a_patrol_against_a_band", "a_patrol_round_home", "the_band_out_of_the_bubble", "a_skip_settles_every_trip",
			"a_save_mid_trip_goes_on_exactly", "the_newest_world_loads_and_goes_on", "the_words_for_it"]:
		if not only.is_empty() and not name in only:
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
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch, unless a scenario wants one)
	return w


## To `hour` o'clock today (or tomorrow if past it), a minute at a time is too slow: an hour at a time.
func _to_hour(w: World, hour: int) -> void:
	var guard := 0
	while Clock.hour(w.time) != hour and guard < 30:
		Sim.run(w, defs, Clock.HOUR - w.time % Clock.HOUR)
		_keep_well(w, [w.pc_entity()])
		guard += 1


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _keep_well(w: World, people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _run_min(w: World, minutes: int, until := Callable(), also := []) -> bool:
	var pc := w.pc_entity()
	for i in minutes:
		Sim.run(w, defs, 60)
		_keep_well(w, [pc] + also)
		pc.hp = pc.hp_max
		_home_together(w)
		if until.is_valid() and until.call():
			return true
	return false


## 1.2 (band_disband_told): a band with the player in it asks what next when its errand is done
## (systems/trip_end.gd); these scenarios take it home together, as it ended before.
func _home_together(w: World) -> void:
	if String(w.pc_entity().ai.get("petition", {}).get("kind", "")) == "trip_end":
		Commands.apply(w, defs, {"type": "petition", "choice": "home"})


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == kind:
			return w.events[i]
	return {}


func _arm(w: World, e, item := "spear") -> void:
	if Inventory.count(e.inventory, item) == 0:
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


## A grown villager of `place` made for the scenario: `traits`, skills, regard for the player.
func _person(w: World, name: String, place: String, traits: Array, regard := 40.0, skills := {}) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	_arm(w, e)
	e.ai["offered_at"] = 1 << 40
	return e


## `people` set down beside `at` (awake, in the bubble), the player first.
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


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _band(w: World):
	return Trip.band_of(w, w.pc_entity())


func _over(w: World) -> Dictionary:
	return _last(w, "trip_over")


## The player walks toward `to` a minute at a time (followers following), up to `minutes`, until `until`.
func _walk(w: World, to: Vector2i, minutes: int, until: Callable, also := []) -> bool:
	var pc := w.pc_entity()
	for i in minutes:
		if until.call():
			return true
		if pc.action == null or pc.action.type != "walk":
			var spot: Vector2i = Places.free_beside(w, Rect2i(to, Vector2i.ONE), pc.pos)
			if spot.x < 0:
				spot = to
			if Combat.dist(pc.pos, spot) > 0:
				_go(w, {"type": "walk_to", "x": spot.x, "y": spot.y})
		_run_min(w, 1, Callable(), also)
	return until.call()


func _home_store(w: World):
	return Places.stores(w, defs, Places.area(w, "homestead"))[0]


func _brackenford_folk(w: World) -> Array:
	return Places.members(w, "brackenford")


# --- scenarios ----------------------------------------------------------------------------------

## 1.1 (band_orphan_lookup; the designer: "I click bands, caravan, sedgeham, and then nothing
## happens"): the player still bound to a band left behind as a stub on another map: a trip set now
## is their band (it was "no band", so each order made another band of one the menu never showed);
## and a world saved with such bands of one loads with only the newest kept.
func a_band_left_on_another_map_doesnt_hide_the_new_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var old = Groups._new_group(w, defs, "trip", "%s's band" % pc.name, null)
	Groups._bind(w, defs, pc, old, true)
	old.alive = false   # (Atlas._stub: left behind as the player crossed to another map, its bonds kept)
	old.cause = "away"
	if Groups.group_of(w, pc) != null:
		return "(the stub band should not count)"
	if _go(w, {"type": "trip_set", "k": "raid", "to": "brackenford"}) != "":
		return "setting a raid should work"
	var g = Groups.group_of(w, pc)
	if g == null or not g.alive or g.id == old.id or String(Trip.state(g).get("k", "")) != "raid":
		return "the new band is the player's band: %s" % [g]
	if _go(w, {"type": "trip_set", "k": "hunt", "to": "woods"}) == "":
		return "a second trip while one is set should be refused, not make a band of one"
	# the designer's world: bands of one from orders that seemed to do nothing, the stub's bond still there
	var extra = Groups._new_group(w, defs, "trip", "%s's band" % pc.name, null)
	Groups._bind(w, defs, pc, extra, true)
	extra.ai["trip"] = g.ai.trip.duplicate(true)
	extra.ai.trip["k"] = "hunt"
	var back = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = back.world
	if w2 == null:
		return "(reload: %s)" % [back.error]
	var pc2 = w2.pc_entity()
	var mine := []
	for b in Social.bonds_of(w2, pc2.id, ""):
		var o = w2.entities.get(int(b.b))
		if int(b.a) == pc2.id and o != null and o.kind == "group":
			mine.append([int(o.id), o.alive])
	if mine.size() != 1 or int(mine[0][0]) != int(extra.id):
		return "reloaded, the player is bound to the newest band only: %s" % [mine]
	var g2 = Groups.group_of(w2, pc2)
	if g2 == null or int(g2.id) != int(extra.id) or not w2.entities[int(g.id)].alive == false:
		return "the older band of one ended quietly: %s" % [[g2, w2.entities[int(g.id)].alive]]
	if not w2.events.filter(func(ev): return ev.kind == "disbanded" and int(ev.t) >= w.time).is_empty():
		return "no word of it: they were never shown"
	return _problems(w2)


func a_trip_is_set_and_only_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if not Trip.targets(w, defs, pc, "raid").any(func(t): return String(t.to) == "brackenford"):
		return "Brackenford should be a village to raid: %s" % [Trip.targets(w, defs, pc, "raid")]
	if Trip.targets(w, defs, pc, "raid").any(func(t): return String(t.to) == "homestead"):
		return "home is never a village to raid"
	if not Trip.targets(w, defs, pc, "trade").any(func(t): return String(t.to).begins_with("far:")):
		return "a caravan can go out a gate to a far place"
	if Trip.targets(w, defs, pc, "hunt").is_empty() or Trip.targets(w, defs, pc, "patrol").is_empty():
		return "a hunt has woods and a patrol at least round home"
	if _go(w, {"type": "trip_set", "k": "raid", "to": "homestead"}) == "":
		return "a raid on home should be refused"
	if _go(w, {"type": "trip_set", "k": "raid", "to": "brackenford"}) != "":
		return "setting a raid should work"
	var g = _band(w)
	if g == null or Groups.leader(w, g) != pc or String(Trip.state(g).k) != "raid":
		return "the player should lead a trip band (a group)"
	if Groups.kind_of(defs, g).get("trip", false) != true:
		return "the band is of the trip kind"
	if _go(w, {"type": "trip_set", "k": "hunt", "to": "woods"}) == "":
		return "a second trip while one is set should be refused"
	if Requests_has_join_us(w, pc):
		return "'join us' shouldn't show for a trip band"
	if _go(w, {"type": "trip_cancel"}) != "":
		return "calling it off should work"
	if _band(w) != null or Trip.trips(w).size() != 0:
		return "called off: no band"
	if String(_over(w).data.get("outcome", "")) != "called_off":
		return "the band's end should say it was called off"
	return _problems(w)


func Requests_has_join_us(w: World, pc) -> bool:
	var Requests = load("res://sim/systems/requests.gd")
	for m in Places.members(w, "homestead"):
		if m == pc:
			continue
		for o in Requests.options(w, defs, pc, m):
			if String(o[0]) == "join_us":
				return true
	return false


func a_timid_villager_refuses_a_raid_a_bold_one_joins() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var timid = _person(w, "Ivo", "homestead", ["timid", "caring"], 60.0, {"melee": 4})
	var bold = _person(w, "Kell", "homestead", ["bold", "ambitious"], 40.0, {"melee": 4})
	if _go(w, {"type": "trip_set", "k": "raid", "to": "brackenford"}) != "":
		return "setting a raid should work"
	_place_at(w, pc.pos, [timid, bold])
	var rng_before: int = w.rng.state
	var a1 := Trip.answer(w, defs, pc, timid)
	var a2 := Trip.answer(w, defs, pc, bold)
	if w.rng.state != rng_before:
		return "answering draws nothing"
	if bool(a1.yes) or not String(a1.why).contains("timid"):
		return "a timid villager should refuse a raid, saying so: %s" % [a1]
	if not bool(a2.yes):
		return "a bold one should join: %s" % [a2]
	if _go(w, {"type": "ask_join", "of": timid.id}) != "":
		return "asking should work"
	var ev := _last(w, "trip_asked")
	if int(ev.data.get("yes", 1)) != 0 or Trip.band_of(w, timid) != null:
		return "the timid one said no and isn't of the band"
	if _go(w, {"type": "ask_join", "of": timid.id}) == "":
		return "asking again the same day should be refused"
	if _go(w, {"type": "ask_join", "of": bold.id}) != "":
		return "asking the bold one should work"
	if Trip.band_of(w, bold) != _band(w) or int(_last(w, "trip_asked").data.get("yes", 0)) != 1:
		return "the bold one should be of the band"
	if _events(w, "joined_group").is_empty():
		return "joining is recorded"
	# The same timid villager would come on a caravan.
	var w2 := _world()
	var t2 = _person(w2, "Ivo", "homestead", ["timid", "steady"], 60.0, {"social": 6})
	_go(w2, {"type": "trip_set", "k": "trade", "to": "brackenford"})
	var a3 := Trip.answer(w2, defs, w2.pc_entity(), t2)
	if not bool(a3.yes):
		return "the timid don't refuse a caravan: %s" % [a3]
	return _problems(w)


func a_hunter_to_a_hunt_and_anyone_may_be_asked() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var folk := _brackenford_folk(w)
	if folk.is_empty():
		return "Brackenford should have people"
	var hunter = _person(w, "Rhun", "brackenford", ["curious", "steady"], 10.0, {"hunting": 7, "ranged": 4})
	var idle = _person(w, "Sabe", "brackenford", ["lazy", "steady"], 10.0, {})
	_go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	var a := Trip.answer(w, defs, pc, hunter)
	var b := Trip.answer(w, defs, pc, idle)
	if not bool(a.yes) or not String(a.why).contains("hunter"):
		return "a hunter of another village comes to a hunt, as a hunter: %s" % [a]
	if bool(b.yes):
		return "someone lazy with no skill and little regard doesn't: %s" % [b]
	if float(a.score) <= float(b.score):
		return "the hunter is keener"
	return _problems(w)


func a_volunteer_turns_up() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var keen = _person(w, "Wynn", "homestead", ["bold", "curious"], 70.0, {"hunting": 8, "ranged": 5})
	keen.ai.erase("offered_at")
	_go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	_to_hour(w, 9)
	keen.ai.erase("offered_at")
	pc.ai.erase("offer")
	pc.ai.erase("offer_quiet")   # (1.0.1: an offer that lapsed in the hours run just now holds the next back a while)
	_place_at(w, pc.pos + Vector2i(4, 0), [keen])
	# 1.3: a home plan short of materials (0.37) rightly outranks an offer (0.34). Before
	# fire_whole_village his housemates were the ones supplying it; now they fetch wood and he is the
	# first free. This scenario is about volunteering, so the home has no plan waiting.
	var Priorities = load("res://sim/systems/priorities.gd")
	var Building = load("res://sim/systems/building.gd")
	var home: Rect2i = Places.area(w, "homestead")
	w.plans = w.plans.filter(func(pl): return not Building.of_home(w, pl, home))
	Priorities._cache.clear()
	keen.action = null
	keen.ai["next_think"] = 0
	var ok := _run_min(w, 240, func(): return pc.ai.has("offer") and String(pc.ai.offer.get("what", "")) == "join", [keen])
	if not ok:
		return "the keen one should come and offer to join (offer: %s)" % [pc.ai.get("offer", {})]
	if not Offers.words(w, defs, pc.ai.offer).contains("hunt"):
		return "the offer says what for: %s" % Offers.words(w, defs, pc.ai.offer)
	if _go(w, {"type": "answer", "accept": true}) != "":
		return "accepting should work"
	if Trip.band_of(w, keen) != _band(w):
		return "the volunteer is of the band"
	return _problems(w)


func members_gather_to_the_leader() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var m = _person(w, "Tarn", "homestead", ["bold", "steady"], 60.0, {"melee": 5})
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, [m])
	if _go(w, {"type": "ask_join", "of": m.id}) != "" or Trip.band_of(w, m) == null:
		return "they should join"
	_to_hour(w, 10)
	var far: Vector2i = pc.pos + Vector2i(22, 0)
	if not w.map.walkable(far):
		far = Places.free_beside(w, Rect2i(far, Vector2i.ONE), pc.pos)
	m.pos = far
	m.action = null
	m.ai["next_think"] = 0
	m.ai["idle_until"] = 0
	var ok := _run_min(w, 180, func(): return Combat.dist(m.pos, pc.pos) <= Trip.MUSTER_NEAR, [m])
	if not ok:
		return "a member far off should come to the leader (at %s, leader %s)" % [m.pos, pc.pos]
	return _problems(w)


## The homestead's head is the player; Hale and Tamsin (and two more) at home. The player sets out
## on a hunt with two; a greedy band comes while they're away; the stand-in answers by nature.
func _stand_in_world(nature: Array, p_seed := 7) -> Array:
	var w := _world(p_seed)
	var pc := w.pc_entity()
	var pe = Trouble.place_entity(w, "homestead")
	pe.ai["head"] = pc.id
	if Trouble.decider(w, defs, "homestead") != pc:
		return [w, "the player should head the homestead"]
	var minder = _person(w, "Mira", "homestead", nature, 40.0, {})
	minder.attributes["willpower"] = 16
	var a = _person(w, "Ost", "homestead", ["bold", "ambitious"], 50.0, {"hunting": 5})
	var b = _person(w, "Pell", "homestead", ["bold", "curious"], 50.0, {"hunting": 5})
	_go(w, {"type": "trip_set", "k": "hunt", "to": "deep"}) if not Trip.target_of(w, defs, pc, "hunt", "deep").is_empty() else _go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	_place_at(w, pc.pos, [a, b])
	_go(w, {"type": "ask_join", "of": a.id})
	_go(w, {"type": "ask_join", "of": b.id})
	if Trip.people(w, _band(w)).size() != 3:
		return [w, "the two should have joined: %d" % Trip.people(w, _band(w)).size()]
	var choices := Trip.stand_in_choices(w, defs, pc, [a, b])
	if choices.is_empty() or choices[0] != minder:
		return [w, "the steadiest of the household is suggested first: %s" % [choices.map(func(c): return c.name)]]
	if _go(w, {"type": "set_out", "stand_in": minder.id}) != "":
		return [w, "setting out should work"]
	# Well away from home (the band out, at the far woods): word of home doesn't reach them there.
	var far: Vector2i = pc.pos + Vector2i(0, 60)
	var spot: Vector2i = Places.free_beside(w, Rect2i(far, Vector2i.ONE), far)
	pc.pos = spot if spot.x >= 0 else far
	_place_at(w, pc.pos, [a, b])
	return [w, minder, a, b]


func a_stand_in_decides_by_nature_and_the_head_hears_of_it() -> String:
	var r := _stand_in_world(["timid", "steady"])
	if r.size() == 2:
		return r[1]
	var w: World = r[0]
	var minder = r[1]
	var pc := w.pc_entity()
	if Trouble.decider(w, defs, "homestead") != minder or Trouble.player_decides(w, defs, "homestead"):
		return "while the head is out with the band, the stand-in decides"
	if _events(w, "stand_in").is_empty():
		return "the stand-in is recorded"
	# A greedy band comes; its demand goes to the stand-in, not the player.
	var st = _home_store(w)
	_give(w, st.storage, "coin", 300)
	_give(w, st.storage, "dried_meat", 90)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {"n": 3}):
		return "the band should come"
	var decided := {}
	for i in 40:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc] + Trip.people(w, _band(w)) if _band(w) != null else [pc])
		if pc.ai.has("petition"):
			return "the petition shouldn't reach the player out with the band"
		decided = _last(w, "decided")
		if not decided.is_empty():
			break
	if decided.is_empty() or int(decided.who[0]) != minder.id or int(decided.data.get("si", -1)) != pc.id:
		return "the stand-in should decide, marked as standing in: %s" % [decided]
	for i in 2:   # (the hour's news reads the log on the next hour's turn)
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc] + Trip.people(w, _band(w)) if _band(w) != null else [pc])
	var pieces: Array = minder.ai.get("news", []).filter(func(it): return String(it.k) == "decided")
	if pieces.is_empty():
		return "the stand-in's answer is news at home"
	if pc.ai.get("news", []).any(func(it): return String(it.k) == "decided"):
		return "the player out with the band hasn't heard yet"
	# Nature: over many askings, a timid stand-in pays where a bold one fights (Trouble.choose).
	var p := {"kind": "greedy", "n": 3, "want": 60, "place": "homestead"}
	var timid_pay := 0
	var bold_pay := 0
	for k in 40:
		if Trouble.choose(w, defs, "homestead", p, minder) == "pay":
			timid_pay += 1
	minder.ai["traits"] = ["bold", "steady"]
	for k in 40:
		if Trouble.choose(w, defs, "homestead", p, minder) == "pay":
			bold_pay += 1
	minder.ai["traits"] = ["timid", "steady"]
	if timid_pay <= bold_pay + 8:
		return "a timid stand-in should pay off more often than a bold one: %d against %d of 40" % [timid_pay, bold_pay]
	# The trip ends; home again, the stand-in tells the head what they decided.
	if _go(w, {"type": "trip_cancel"}) != "":
		return "calling the hunt off should work"
	if Trouble.decider(w, defs, "homestead") != pc:
		return "back, the head decides again"
	if not pc.ai.has("report"):
		return "the head will hear from the stand-in"
	_place_at(w, minder.pos, [pc])
	minder.action = null
	pc.action = null
	minder.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	for m in 60:   # (0.70: kept together through the hour; the hourly word went to a stand-in who'd walked off to build)
		minder.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		Sim.run(w, defs, 60)
	var heard: Array = _events(w, "heard").filter(func(ev): return String(ev.data.get("k", "")) == "decided")
	if heard.is_empty():
		return "the head should hear what the stand-in decided once they meet"
	if not NewsText.words(w, defs, heard[0].data, pc).contains(minder.name):
		return "the word names the stand-in: %s" % NewsText.words(w, defs, heard[0].data, pc)
	return _problems(w)


## 1.0 (designer: "Temporary leadership should be able to make decisions but not adjust things like
## covenants or whether guests can stay in huts. Decisions, not settings").
func a_stand_in_decides_but_sets_nothing() -> String:
	var r := _stand_in_world(["bold", "steady"])
	if r.size() == 2:
		return r[1]
	var w: World = r[0]
	var minder = r[1]
	var pc := w.pc_entity()
	var Covenant = load("res://sim/systems/covenant.gd")
	var Hospitality = load("res://sim/systems/hospitality.gd")
	var Bent = load("res://sim/systems/bent.gd")
	if Trouble.decider(w, defs, "homestead") != minder:
		return "while the head is out with the band, the stand-in decides"
	var pe = Trouble.place_entity(w, "homestead")
	pe.ai[Covenant.KEY] = {"id": "", "by": pc.id}   # (set by the head: an NPC head of their own would pick one)
	var cid: String = String(Covenant.LIST.keys()[0])
	var why: String = Covenant.set_refusal(w, defs, minder, cid)
	if not why.contains("standing in") or not why.contains(pc.name):
		return "the stand-in can't change the covenant, and is told why: %s" % why
	Covenant.day(w, defs)
	if String(pe.ai[Covenant.KEY].get("id", "")) != "" or int(pe.ai[Covenant.KEY].get("by", -1)) != pc.id:
		return "the day's turn leaves the covenant as the head set it: %s" % [pe.ai[Covenant.KEY]]
	if not Hospitality.head_refusal(w, defs, minder).contains("standing in"):
		return "the stand-in can't open the village to guests: %s" % Hospitality.head_refusal(w, defs, minder)
	if not Bent.declare_refusal(w, defs, minder, "").contains("standing in"):
		return "the stand-in can't declare what the village is about: %s" % Bent.declare_refusal(w, defs, minder, "")
	if Trouble.away_head(w, defs, "homestead", minder) != pc:
		return "the head away is the one they stand in for"
	if _go(w, {"type": "trip_cancel"}) != "":
		return "calling the hunt off should work"
	if Covenant.set_refusal(w, defs, pc, cid) != "" or Hospitality.head_refusal(w, defs, pc) != "":
		return "back, the head sets them again: %s / %s" % [Covenant.set_refusal(w, defs, pc, cid), Hospitality.head_refusal(w, defs, pc)]
	return _problems(w)


func alone_the_petition_reaches_the_head() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pe = Trouble.place_entity(w, "homestead")
	pe.ai["head"] = pc.id
	_go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	if _go(w, {"type": "set_out"}) != "":
		return "setting out alone should work"
	if pe.ai.has("stand_in"):
		return "alone, nobody is left in charge"
	if Trouble.decider(w, defs, "homestead") != pc:
		return "alone, the head still decides (remotely)"
	var st = _home_store(w)
	_give(w, st.storage, "coin", 300)
	Prosperity._memo = {}
	Story._fire_greedy(w, defs, "homestead", "greedy", {"n": 2})
	for i in 40:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc])
		if pc.ai.has("petition"):
			return _problems(w)
	return "the petition should reach the head out alone"


func a_raid_ends_with_its_effects() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var target := "brackenford"
	var bstore = Places.fullest_store(w, defs, Places.area(w, target))
	_give(w, bstore.storage, "dried_meat", 60)
	_give(w, bstore.storage, "hide", 12)
	Prosperity._memo = {}
	var raiders := []
	for n in ["Ash", "Bram", "Corr"]:
		var e = _person(w, n, "homestead", ["bold", "ambitious"], 60.0, {"melee": 6})
		e.attributes["strength"] = 14
		raiders.append(e)
	_go(w, {"type": "trip_set", "k": "raid", "to": target})
	var t := Trip.target_of(w, defs, pc, "raid", target)
	var start := Vector2i(int(t.x), int(t.y)) + Vector2i(0, 18)
	if not w.map.walkable(start):
		start = Places.free_beside(w, Rect2i(start, Vector2i.ONE), Vector2i(int(t.x), int(t.y)))
	pc.pos = start
	_place_at(w, start, raiders)
	_arm(w, pc)
	for e in raiders:
		_go(w, {"type": "ask_join", "of": e.id})
	if Trip.people(w, _band(w)).size() != 4:
		return "the three should join the raid"
	_to_hour(w, 14)
	pc.pos = start
	_place_at(w, start, raiders)
	if _go(w, {"type": "set_out"}) != "":
		return "setting out on the raid should work"
	var to := Vector2i(int(t.x), int(t.y))
	var ok := _walk(w, to, 360, func(): return not _over(w).is_empty(), raiders)
	if not ok:
		return "the raid should come to an end (stage %s)" % [Trip.state(_band(w)).get("stage", "?") if _band(w) != null else "-"]
	var over := _over(w)
	var outcome := String(over.data.get("outcome", ""))
	if not outcome in ["raided", "beaten_off"]:
		return "a raid ends raided or beaten off: %s" % outcome
	var raided: Array = _events(w, "raided").filter(func(ev): return String(ev.data.get("from", "")) == target)
	print("  (the raid: %s, %d raided events, taken %s)" % [outcome, raided.size(), over.data.get("taken", {})])
	if outcome == "raided":
		if raided.is_empty() or over.data.get("taken", {}).is_empty():
			return "goods taken are recorded"
		var led: Array = raided.filter(func(ev): return int(ev.who[0]) == pc.id and int(ev.data.get("led", 0)) == 1)
		if led.is_empty():
			return "the raid is to its leader's name (raided, led)"
		var d = Trouble.decider(w, defs, target)
		if d != null and Grudges.between(w, d.id, pc.id).is_empty():
			return "the raided village's head holds it against the leader"
		var carried := 0
		for e in raiders:
			if e.alive:
				carried += Inventory.count(e.inventory, "dried_meat") + Inventory.count(e.inventory, "hide")
		if carried <= 0 and raiders.any(func(e): return e.alive):
			return "the raiders carry the goods off"
	else:
		if _events(w, "attacked").is_empty() and _events(w, "raid_foiled").is_empty():
			return "beaten off means a fight or a watch turned them back"
	if Trip.trips(w).size() != 0 or _band(w) != null:
		return "over: no band"
	return _problems(w)


func a_caravan_to_a_village() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _home_store(w)
	_give(w, st.storage, "hide", 20)
	_give(w, st.storage, "iron", 10)
	_give(w, st.storage, "coin", 40)
	_give(w, st.storage, "reed_cape", 8)
	_give(w, Places.fullest_store(w, defs, Places.area(w, "brackenford")).storage, "coin", 60)   # (something to buy with)
	var carriers := []
	for n in ["Dace", "Elin"]:
		carriers.append(_person(w, n, "homestead", ["curious", "ambitious"], 60.0, {"social": 6}))
	_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
	_place_at(w, pc.pos, carriers)
	for e in carriers:
		_go(w, {"type": "ask_join", "of": e.id})
	if Trip.people(w, _band(w)).size() != 3:
		return "the two should join the caravan"
	var ledger_before: Dictionary = w.ledger.duplicate(true)
	if _go(w, {"type": "set_out"}) != "":
		return "setting out should work"
	var packed := 0
	for e in carriers:
		packed += e.ai.get("trip_goods", {}).size()
	if packed == 0:
		return "the carriers pack goods from home's stores to sell"
	if JSON.stringify(w.ledger) != JSON.stringify(ledger_before):
		return "packing moves goods, it makes none: the ledger is untouched"
	var t := Trip.target_of(w, defs, pc, "trade", "brackenford")
	var to := Vector2i(int(t.x), int(t.y))
	var near: Vector2i = Places.free_beside(w, Rect2i(to + Vector2i(0, 10), Vector2i.ONE), to)
	pc.pos = near if near.x >= 0 else to + Vector2i(0, 10)
	_place_at(w, pc.pos, carriers)
	for e in carriers:
		e.ai["follow"] = {"l": pc.id, "t": w.time}
	_walk(w, to, 240, func(): return String(Trip.state(_band(w)).get("stage", "")) == "there", carriers)
	if String(Trip.state(_band(w)).get("stage", "")) != "there":
		return "the caravan should reach Brackenford"
	Sim.run(w, defs, 30 * Clock.MINUTE)   # 1.7 (caravan_waits_for_you): the player's to trade first
	if not _last(w, "caravan_dealt").is_empty() or Trip.state(_band(w)).has("end"):
		return "nothing is dealt, and nothing asked, while the player is in the village"
	pc.action = null
	_out_of(w, "brackenford", carriers)
	Sim.run(w, defs, 2 * Clock.MINUTE)
	var dealt := _last(w, "caravan_dealt")
	if dealt.is_empty() or (dealt.data.get("sold", {}).is_empty() and dealt.data.get("bought", {}).is_empty()):
		return "the caravan should sell or buy at the village: %s" % [dealt]
	print("  (the caravan: sold %s, bought %s)" % [dealt.data.get("sold", {}), dealt.data.get("bought", {})])
	var p: Dictionary = pc.ai.get("petition", {})
	if String(p.get("kind", "")) != "trip_end":
		return "what now? is asked as they leave: %s" % [p]
	var ids: Array = Petitions.options(w, defs, p).map(func(o): return String(o.id))
	if ids != ["home", "on"]:
		return "home or on, and no staying: %s" % [ids]
	if _go(w, {"type": "petition", "choice": "home"}) != "":
		return "home together"
	if not _over(w).is_empty() or String(Trip.state(_band(w)).get("stage", "")) != "home" or carriers.any(func(e): return not e.ai.has("follow")):
		return "they keep together on the way home: %s" % [Trip.state(_band(w)) if _band(w) != null else _over(w)]
	pc.pos = Places.free_beside(w, Rect2i(Places.area(w, "homestead").get_center(), Vector2i.ONE), Places.area(w, "homestead").get_center())
	_place_at(w, pc.pos, carriers)
	Sim.run(w, defs, 2 * Clock.MINUTE)
	if _over(w).is_empty() or String(_over(w).data.get("outcome", "")) != "traded":
		return "home, and the caravan ends traded: %s, %s" % [_over(w), [pc.pos, Places.area(w, "homestead"), pc.tier, pc.ai.get("sally"), Trip.state(_band(w)) if _band(w) != null else {}]]
	return _problems(w)


## The player and `also` set down outside `place`.
func _out_of(w: World, place: String, also: Array) -> void:
	var a: Rect2i = Places.area(w, place).grow(Trip.LEFT_BY + 2)
	for p in [Vector2i(a.position.x - 1, a.get_center().y), Vector2i(a.end.x + 1, a.get_center().y), Vector2i(a.get_center().x, a.end.y + 1), Vector2i(a.get_center().x, a.position.y - 1)]:
		var at: Vector2i = Places.free_beside(w, Rect2i(p, Vector2i.ONE), p)
		if at.x >= 0 and not Places.area(w, place).grow(Trip.LEFT_BY).has_point(at):
			w.pc_entity().pos = at
			_place_at(w, at, also)
			return


## 1.7 (caravan_waits_for_you): what the player trades themselves counts, and a hired guard deals in nothing.
func a_guard_deals_nothing_and_your_own_trading_counts() -> String:
	for traded in [true, false]:
		var w := _world()
		var pc := w.pc_entity()
		_give(w, _home_store(w).storage, "hide", 20)
		var g = _person(w, "Ulf", "brackenford", ["curious"], 60.0, {"melee": 6})
		_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
		g.ai["escort"] = {"e": int(pc.id), "by": "homestead", "from": "brackenford", "owed": {}, "stage": "trip", "t": w.time}
		Trip.add_member(w, defs, _band(w), g)
		_place_at(w, pc.pos, [g])
		if _go(w, {"type": "set_out"}) != "":
			return "setting out"
		if g.ai.has("trip_goods"):
			return "a guard packs no goods"
		var t := Trip.target_of(w, defs, pc, "trade", "brackenford")
		pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(t.x), int(t.y)), Vector2i.ONE), Vector2i(int(t.x), int(t.y)))
		_place_at(w, pc.pos, [g])
		Sim.run(w, defs, 2 * Clock.MINUTE)
		if String(Trip.state(_band(w)).get("stage", "")) != "there":
			return "there: %s" % [Trip.state(_band(w))]
		if traded:
			w.record("traded", [pc.id, g.id], {"give": {}, "take": {}}, true)
		_out_of(w, "brackenford", [g])
		Sim.run(w, defs, 2 * Clock.MINUTE)
		if not _last(w, "caravan_dealt").is_empty():
			return "the guard dealt: %s" % [_last(w, "caravan_dealt")]
		var o := String(Trip.state(_band(w)).get("end", {}).get("o", ""))
		if o != ("traded" if traded else "no_deal"):
			return "the player %s, and it is called '%s'" % ["traded" if traded else "didn't", o]
	return ""


## 1.6 (caravan_ends_there): in the village, a way off its stores: over, set out or not; those who said they'd come and
## were left at home are let go, and one beside the player deals.
func a_caravan_is_over_once_you_are_in_the_village() -> String:
	for how in ["set out", "never told to set out", "someone left at home", "someone along"]:
		var w := _world()
		var pc := w.pc_entity()
		var mate = null
		if how.begins_with("someone"):
			mate = _person(w, "Dace", "homestead", ["curious", "ambitious"], 60.0, {"social": 6})
		_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
		if mate != null:
			_place_at(w, pc.pos, [mate])
			_go(w, {"type": "ask_join", "of": mate.id})
			if Trip.people(w, _band(w)).size() != 2:
				return "%s: they should join" % how
		if how == "set out" and _go(w, {"type": "set_out"}) != "":
			return "setting out alone should work"
		var t := Trip.target_of(w, defs, pc, "trade", "brackenford")
		var to := Vector2i(int(t.x), int(t.y))
		var area: Rect2i = Places.area(w, "brackenford")
		var spot := Vector2i(-1, -1)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var p := Vector2i(x, y)
				if w.map.walkable(p) and w.structure_at(p) == null and maxi(absi(p.x - to.x), absi(p.y - to.y)) > int(Trip.ARRIVE.trade) + 1 and spot.x < 0:
					spot = p
		if spot.x < 0:
			return "(no ground in the village off its stores)"
		pc.pos = spot
		if how == "someone along":
			_place_at(w, spot, [mate])
		Sim.run(w, defs, 3 * Clock.MINUTE)
		if how == "someone along":   # 1.7: over as the player leaves
			_out_of(w, "brackenford", [mate])
			Sim.run(w, defs, 2 * Clock.MINUTE)
		var tr: Dictionary = Trip.state(_band(w)) if _band(w) != null else {}
		if how == "someone along":
			if not tr.has("end") and _over(w).is_empty():
				return "%s: the caravan should have dealt: %s" % [how, tr]
			continue
		if _over(w).is_empty() or String(_over(w).data.get("outcome", "")) != "arrived":
			return "%s: it should be over once you're there: %s %s" % [how, tr, _over(w)]
		if _band(w) != null or (mate != null and Trip.band_of(w, mate) != null):
			return "%s: and the band with it" % how
		var why := _problems(w)
		if why != "":
			return "%s: %s" % [how, why]
	return ""


## 1.3.2 (the designer, walking into Nylvenn with nobody along: "sold nothing, bought nothing... goods traded. All I've
## done is walked in"): a caravan of the player alone ends as they arrive, and nothing says it traded.
func a_caravan_alone_only_arrives() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_go(w, {"type": "trip_set", "k": "trade", "to": "brackenford"})
	if _go(w, {"type": "set_out"}) != "":
		return "setting out alone should work"
	var t := Trip.target_of(w, defs, pc, "trade", "brackenford")
	var to := Vector2i(int(t.x), int(t.y))
	var near: Vector2i = Places.free_beside(w, Rect2i(to + Vector2i(0, 10), Vector2i.ONE), to)
	pc.pos = near if near.x >= 0 else to + Vector2i(0, 10)
	if not _walk(w, to, 240, func(): return not _over(w).is_empty(), []):
		return "the caravan should reach Brackenford"
	if not _last(w, "caravan_dealt").is_empty():
		return "nobody but the player went: nothing says the caravan traded"
	var ev: Dictionary = _over(w)
	if String(ev.data.get("outcome", "")) != "arrived":
		return "alone, the caravan ends arrived, not %s" % ev.data.get("outcome", "")
	var said: String = load("res://view/event_text.gd").sentence(ev, w, defs)
	if "traded" in said or not "has reached Brackenford" in said:
		return "the word of it: %s" % said
	return _problems(w)


func a_caravan_beyond_the_gate() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _home_store(w)
	_give(w, st.storage, "hide", 20)
	_give(w, st.storage, "iron", 6)
	_give(w, st.storage, "coin", 60)
	var carriers := []
	for n in ["Fenn", "Gael"]:
		carriers.append(_person(w, n, "homestead", ["curious", "ambitious"], 60.0, {"social": 6}))
	var far: Array = Trip.targets(w, defs, pc, "trade").filter(func(x): return String(x.to).begins_with("far:"))
	if far.is_empty():
		return "a far place to go to"
	var t: Dictionary = far[0]
	Far.place_by_id(w, int(t.far)).days = 2   # (a near one: the check needn't wait three weeks)
	_go(w, {"type": "trip_set", "k": "trade", "to": String(t.to)})
	if Trip.out_refusal(w, defs, pc) != "":
		return "the player alone may take a caravan beyond the gate (0.83.1): %s" % Trip.out_refusal(w, defs, pc)
	_place_at(w, pc.pos, carriers)
	for e in carriers:
		_go(w, {"type": "ask_join", "of": e.id})
	if _go(w, {"type": "set_out"}) != "":
		return "setting out with carriers should work"
	var gate := Vector2i(int(t.x), int(t.y))
	var near: Vector2i = Places.free_beside(w, Rect2i(gate + Vector2i(-8, 0), Vector2i.ONE), gate)
	if near.x < 0 or not w.map.walkable(near):
		near = Places.free_beside(w, Rect2i(gate + Vector2i(0, -8), Vector2i.ONE), gate)
	pc.pos = near
	_place_at(w, near, carriers)
	for e in carriers:
		e.ai["follow"] = {"l": pc.id, "t": w.time}
	var ok := _walk(w, gate, 200, func(): return not _last(w, "caravan_abroad").is_empty() or not _over(w).is_empty(), carriers)
	if not ok or _last(w, "caravan_abroad").is_empty():
		return "at the gate the caravan goes on beyond it (over: %s)" % [_over(w)]
	var g = Trip.band_of(w, carriers[0])
	if g == null or Trip.band_of(w, pc) != null:
		return "the band goes on without the player"
	for e in carriers:
		if not e.ai.has("abroad") or e.tier == 1:
			return "%s is beyond the map" % e.name
	var back: int = int(Trip.state(g).back)
	var guard := 0
	while String(_over(w).get("data", {}).get("k", "")) != "trade" and guard < 30 * 24:   # (0.92: a village's own exploring band may end meanwhile: this caravan's end)
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc])
		guard += 1
		if guard % 24 == 0 and _problems(w) != "":
			return "beyond the gate: %s" % _problems(w)
	var cb := _last(w, "caravan_back")
	if cb.is_empty() or w.time < back:
		print("  debug: over ", _over(w), " now ", w.time, " back ", back, " g ", Trip.state(g), " alive ", g.alive, " trips ", Trip.trips(w).size(), " lead ", Groups.leader_id(g))
		return "the caravan comes back when due"
	if cb.data.get("sold", {}).is_empty() and cb.data.get("bought", {}).is_empty():
		return "it traded beyond the gate: %s" % [cb]
	for e in carriers:
		if e.alive and (e.ai.has("abroad") or not e.ai.has("homeward") and Places.home_area(w, e).has_point(e.pos) == false and e.tier == 2 and false):
			return "%s is back on the map" % e.name
	if String(_over(w).data.get("outcome", "")) != "traded_far":
		return "it ends traded beyond the gate"
	return _problems(w)


func a_caravan_alone_to_the_gate() -> String:   # 0.83.1: the player alone may set out for a far place; it ends at the gate
	var w := _world()
	var pc := w.pc_entity()
	var far: Array = Trip.targets(w, defs, pc, "trade").filter(func(x): return String(x.to).begins_with("far:"))
	if far.is_empty():
		return "a far place to go to"
	var t: Dictionary = far[0]
	_go(w, {"type": "trip_set", "k": "trade", "to": String(t.to)})
	var why := _go(w, {"type": "set_out"})
	if why != "":
		return "the player alone sets out for a far place: %s" % why
	var out := _last(w, "trip_out")
	if out.is_empty() or not EventText.line(out, w, defs).ends_with(", alone."):
		return "the words say alone: %s" % [EventText.line(out, w, defs) if not out.is_empty() else out]
	var gate := Vector2i(int(t.x), int(t.y))
	var near: Vector2i = Places.free_beside(w, Rect2i(gate + Vector2i(-8, 0), Vector2i.ONE), gate)
	if near.x < 0 or not w.map.walkable(near):
		near = Places.free_beside(w, Rect2i(gate + Vector2i(0, -8), Vector2i.ONE), gate)
	pc.pos = near
	var ok := _walk(w, gate, 200, func(): return not _over(w).is_empty())
	if not ok:
		return "the player alone reaches the gate and the trip ends (band %s)" % [Trip.state(_band(w)) if _band(w) != null else "-"]
	var over := _over(w)
	if String(over.data.get("outcome", "")) != "at_gate":
		return "it ends at the gate: %s" % [over.data]
	if not _last(w, "caravan_abroad").is_empty() or pc.ai.has("abroad") or pc.tier != 1 or pc.pos == null:
		return "the player stays on the map"
	if _band(w) != null or pc.ai.has("sally"):
		return "the trip is over: no band, no sally"
	var line: String = EventText.line(over, w, defs)
	if line.find("at the gate") < 0:
		return "the words for it: %s" % line
	print("  (%s)" % line)
	return _problems(w)


func a_hunt() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hunters := []
	for n in ["Hob", "Iska"]:
		var e = _person(w, n, "homestead", ["bold", "curious"], 60.0, {"hunting": 6, "ranged": 3})
		_arm(w, e, "sling")   # 0.96: hunting small game needs a sling or a bow in hand (0.91: a snare)
		hunters.append(e)
	var season := Clock.season(w.time, defs.config.calendar)
	if season == "winter":
		return "(the world founds in winter: no small game)"
	_go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	_place_at(w, pc.pos, hunters)
	for e in hunters:
		_go(w, {"type": "ask_join", "of": e.id})
	_to_hour(w, 8)
	_place_at(w, pc.pos, hunters)
	if _go(w, {"type": "set_out"}) != "":
		return "setting out should work"
	var t := Trip.state(_band(w))
	var to := Vector2i(int(t.x), int(t.y))
	var ok := _walk(w, to, 400 + (Trip.HUNT_HOURS - 4) * 60, func(): return not _over(w).is_empty(), hunters)   # (1.2: a stay of 8 hours, was 4)
	if not ok:
		return "the hunt should come to an end (stage %s)" % [Trip.state(_band(w)).get("stage", "?") if _band(w) != null else "-"]
	var over := _over(w)
	if String(over.data.get("outcome", "")) != "hunted":
		return "the hunt ends hunted: %s" % [over.data]
	if over.data.get("got", {}).is_empty():
		return "the hunt brought something in: %s" % [over.data]
	var meat := 0
	for e in hunters:
		meat += Inventory.count(e.inventory, "raw_meat")
	if meat <= 0:
		return "the hunters carry meat home"
	return _problems(w)


## Out overnight: the player sleeps (the bubble closes in, the band out of it an hour at a time); they
## sleep beside the player, eat from their packs, and are beside them, following, in the morning.
func a_night_out_with_the_band() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var band := []
	for n in ["Rue", "Saul"]:
		var e = _person(w, n, "homestead", ["bold", "curious"], 60.0, {"hunting": 5})
		_give(w, e.inventory, "dried_meat", 6)
		_give(w, e.inventory, "water", 4)
		band.append(e)
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, band)
	for e in band:
		_go(w, {"type": "ask_join", "of": e.id})
	_to_hour(w, 21)
	var far: Vector2i = pc.pos + Vector2i(0, 30)
	var spot: Vector2i = Places.free_beside(w, Rect2i(far, Vector2i.ONE), far)
	pc.pos = spot if spot.x >= 0 else far
	_place_at(w, pc.pos, band)
	if _go(w, {"type": "set_out"}) != "":
		return "setting out should work"
	for id in defs.ids("needs"):
		pc.needs[id] = 30.0 if id == "rest" else 100.0
	var err := _go(w, {"type": "sleep"})
	if err != "":
		return "the player should sleep: %s" % err
	if w.pc_entity().action != null and w.pc_entity().action.type == "sleep":
		return "the night should have run to waking"
	Tiers.update(w, defs)
	for e in band:
		if not e.alive:
			return "%s died in the night" % e.name
		if int(e.ai.get("follow", {}).get("l", -1)) != pc.id:
			return "%s should still be with the band in the morning: %s" % [e.name, e.ai.get("follow", {})]
		if e.pos == null or Combat.dist(e.pos, pc.pos) > 4:
			return "%s should wake beside the player, not at home (at %s, the player %s)" % [e.name, e.pos, pc.pos]
	if Trip.band_of(w, pc) == null or not pc.ai.has("sally"):
		return "the trip goes on in the morning"
	print("  (the night: %s)" % [band.map(func(e): return "%s %s rest %d" % [e.name, e.t2.get("activity", "-"), int(e.needs.get("rest", 0))])])
	return _problems(w)


func a_patrol_against_a_band() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _home_store(w)
	_give(w, st.storage, "coin", 300)
	Prosperity._memo = {}
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {"n": 4}):
		return "the band should camp"
	var band = null
	for g in Groups.groups(w):
		if Groups.kind_of(defs, g).get("camp", false) and g.pos != null:
			band = g
	if band == null:
		return "a band camped"
	var fighters := []
	for n in ["Jory", "Kade", "Lusk"]:
		var e = _person(w, n, "homestead", ["bold", "steady"], 60.0, {"melee": 7})
		e.attributes["strength"] = 14
		fighters.append(e)
	_arm(w, pc)
	if _go(w, {"type": "trip_set", "k": "patrol", "to": "band:%d" % band.id}) != "":
		return "a patrol against the band should be set: %s" % [Trip.targets(w, defs, pc, "patrol")]
	_place_at(w, pc.pos, fighters)
	for e in fighters:
		_go(w, {"type": "ask_join", "of": e.id})
	_to_hour(w, 10)
	_place_at(w, pc.pos, fighters)
	if _go(w, {"type": "set_out"}) != "":
		return "setting out should work"
	var fought := false
	var ok := false
	for i in 400:
		if not _over(w).is_empty():
			ok = true
			break
		var b = Trip._band_near(w, _band(w), pc.pos) if _band(w) != null else null
		if b != null and Combat.dist(b.pos, pc.pos) <= 3 and pc.combat.is_empty() and not fought:
			_go(w, {"type": "attack", "target": b.id})
			fought = true
		elif b != null and (pc.action == null or pc.action.type != "walk") and pc.combat.is_empty():
			var spot: Vector2i = Places.free_beside(w, Rect2i(b.pos, Vector2i.ONE), pc.pos)
			_go(w, {"type": "walk_to", "x": spot.x, "y": spot.y})
		_run_min(w, 1, Callable(), fighters)
	if not ok:
		return "the patrol should end (stage %s, fought %s)" % [Trip.state(_band(w)).get("stage", "?") if _band(w) != null else "-", fought]
	var oc := String(_over(w).data.get("outcome", ""))
	if not oc in ["beaten", "scattered", "bloodied", "held"]:
		return "a patrol against a band ends with the band's state: %s" % oc
	var ids := fighters.map(func(f): return int(f.id))
	var struck: Array = _events(w, "attacked").filter(func(ev): return ev.who.size() > 1 and int(ev.who[0]) in ids)
	print("  (the patrol: %s, %d blows by the band)" % [oc, struck.size()])
	if struck.is_empty():
		for f in fighters:
			print("  debug: ", f.name, " follow ", f.ai.get("follow", {}), " home ", f.ai.get("homeward", 0), " d ", Combat.dist(f.pos, pc.pos), " stance ", f.stance, " alive ", f.alive, " joined ", _events(w, "ally_joined").filter(func(ev): return int(ev.who[0]) == f.id).size())
	if struck.is_empty():
		return "the band fought together"
	return _problems(w)


func a_patrol_round_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var e = _person(w, "Moss", "homestead", ["bold", "caring"], 60.0, {"melee": 4})
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, [e])
	_go(w, {"type": "ask_join", "of": e.id})
	if _go(w, {"type": "set_out"}) != "":
		return "setting out should work"
	var t := Trip.state(_band(w))
	var ok := _walk(w, Vector2i(int(t.x), int(t.y)), 400, func(): return not _over(w).is_empty(), [e])
	if not ok:
		return "a patrol round home should end"
	if String(_over(w).data.get("outcome", "")) != "quiet":
		return "nobody about: quiet (%s)" % [_over(w).data]
	if e.ai.has("follow") or not e.ai.has("homeward"):
		return "the follower goes home after"
	return _problems(w)


## An NPC (Brackenford's head) leads a band of their own out of the player's sight: the raid on the
## hermitage, and a hunt, settled by the numbers an hour at a time.
func the_band_out_of_the_bubble() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Tiers.update(w, defs)
	var folk := _brackenford_folk(w)
	if folk.size() < 2:
		return "Brackenford should have people"
	var lead = folk[0]
	var helpers := []
	for n in ["Nye", "Ossa", "Pim"]:
		var e = _person(w, n, "brackenford", ["bold", "ambitious"], 0.0, {"melee": 5, "hunting": 5})
		Social.shift(w, e.id, lead.id, 60.0)
		helpers.append(e)
	lead.ai["traits"] = ["bold", "ambitious"]
	if lead.tier == 1:
		return "Brackenford should be out of the player's bubble"
	if _go(w, {"type": "trip_set", "k": "hunt", "to": "woods", "who": lead.id}) != "":
		return "an NPC sets a trip as anyone does: %s" % _go(w, {"type": "trip_set", "k": "hunt", "to": "woods", "who": lead.id})
	for e in helpers:
		e.pos = lead.pos
		e.tier = lead.tier if lead.tier != 3 else 2
		Trip.add_member(w, defs, Trip.band_of(w, lead), e)
	if lead.tier == 3:
		lead.tier = 2
	if _go(w, {"type": "set_out", "who": lead.id}) != "":
		return "the NPC sets out: %s" % _go(w, {"type": "set_out", "who": lead.id})
	var g = Trip.band_of(w, lead)
	if g == null or String(Trip.state(g).stage) != "out":
		return "out of the bubble the band is out"
	for i in 72:
		Sim.run(w, defs, Clock.HOUR)
		_keep_well(w, [pc])
		if not _over(w).is_empty():
			break
	var over := _over(w)
	if over.is_empty() or int(over.data.get("away", 0)) != 1:
		return "away from the player the hunt is settled by the numbers: %s" % [over]
	if String(over.data.get("outcome", "")) != "hunted":
		return "the away hunt ends hunted: %s" % [over.data]
	for e in helpers + [lead]:
		if e.ai.has("follow") or e.ai.has("sally"):
			return "%s should be free of the band after" % e.name
	# A raid away, on the hermitage, by the numbers (Trouble.clash).
	var hstore = Places.fullest_store(w, defs, Places.area(w, "hermitage"))
	if hstore != null:
		_give(w, hstore.storage, "dried_meat", 40)
		Prosperity._memo = {}
		if _go(w, {"type": "trip_set", "k": "raid", "to": "hermitage", "who": lead.id}) != "":
			return "the NPC can set a raid on the hermitage"
		for e in helpers:
			if e.alive:
				e.pos = lead.pos
				e.tier = 2
				Trip.add_member(w, defs, Trip.band_of(w, lead), e)
		if _go(w, {"type": "set_out", "who": lead.id}) != "":
			return "out on the raid"
		var n_clash := _events(w, "clash").size()
		for i in 96:
			Sim.run(w, defs, Clock.HOUR)
			_keep_well(w, [pc])
			if String(_over(w).data.get("k", "")) == "raid":
				break
		if String(_over(w).data.get("k", "")) != "raid":
			return "the away raid should end"
		if _events(w, "clash").size() <= n_clash:
			return "an away raid is a clash by the numbers"
	return _problems(w)


func a_skip_settles_every_trip() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var e = _person(w, "Quill", "homestead", ["bold", "curious"], 60.0, {"hunting": 5})
	_go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	_place_at(w, pc.pos, [e])
	_go(w, {"type": "ask_join", "of": e.id})
	_go(w, {"type": "set_out"})
	if Trip.trips(w).is_empty():
		return "a trip is out"
	Skip.begin(w, defs)
	if not Trip.trips(w).is_empty():
		return "a skip settles every trip at once"
	var over := _over(w)
	if over.is_empty() or String(over.data.get("outcome", "")) != "hunted":
		return "the hunt was settled by the numbers: %s" % [over]
	if e.ai.has("follow"):
		return "nobody follows after"
	Skip.run(w, defs, 3)
	Skip.finish(w, defs, 0)
	return _problems(w)


func a_save_mid_trip_goes_on_exactly() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pe = Trouble.place_entity(w, "homestead")
	pe.ai["head"] = pc.id
	var m1 = _person(w, "Rook", "homestead", ["bold", "steady"], 60.0, {"melee": 5})
	var m2 = _person(w, "Sorrel", "homestead", ["steady", "caring"], 40.0, {})
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, [m1])
	_go(w, {"type": "ask_join", "of": m1.id})
	_go(w, {"type": "set_out"})
	var t := Trip.state(_band(w))
	_walk(w, Vector2i(int(t.x), int(t.y)), 6, func(): return false, [m1])
	if not pe.ai.has("stand_in"):
		return "a stand-in is left (the save carries it)"
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save should round-trip exactly mid-trip"
	if Trip.band_of(w2, w2.pc_entity()) == null or Trouble.decider(w2, defs, "homestead").id != m2.id and Trouble.decider(w2, defs, "homestead").id == w2.pc:
		return "the band and the stand-in are in the save"
	for wx in [w, w2]:
		var p = wx.pc_entity()
		for i in 60:
			Sim.run(wx, defs, 60)
			for id in defs.ids("needs"):
				p.needs[id] = 100.0
			p.hp = p.hp_max
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly as the one that wasn't saved"
	return _problems(w2)


func the_newest_world_loads_and_goes_on() -> String:
	var path := playtest
	if path == "":
		return ""   # (no world given: nothing to load)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "can't read %s" % path
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return "not a world"
	var d := Codec.from_dict(parsed, defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var already := {}   # (what the world carried in before this branch: not ours to answer for)
	for p in Invariants.check(w, defs):
		already[String(p)] = true
	if not Trip.trips(w).is_empty() or Trip.band_of(w, w.pc_entity()) != null:
		return "an old world has no trips"
	var before := _json(w)
	var d2 := Codec.from_dict(JSON.parse_string(before), defs)
	if _json(d2.world) != before:
		return "the old world round-trips"
	for i in 2:
		Sim.run(w, defs, Clock.HOUR)
	var pc := w.pc_entity()
	if _go(w, {"type": "trip_set", "k": "patrol", "to": "home"}) != "":
		return "a trip can be set in the old world"
	_go(w, {"type": "set_out"})
	Sim.run(w, defs, Clock.HOUR)
	_go(w, {"type": "trip_cancel"})
	Sim.run(w, defs, Clock.HOUR)
	var fresh := []
	for p in Invariants.check(w, defs):
		if not already.has(String(p)):
			fresh.append(p)
	if not already.is_empty():
		print("  (the world came in with %d problem(s) of its own: %s)" % [already.size(), already.keys().slice(0, 2)])
	return "" if fresh.is_empty() else "invariants: %s" % [fresh]


func the_words_for_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var evs := [
		{"t": 0, "kind": "trip_set", "who": [pc.id, 1], "data": {"k": "raid", "to": "brackenford", "nm": "Brackenford", "name": "x"}},
		{"t": 0, "kind": "trip_asked", "who": [pc.id, 2], "data": {"k": "raid", "yes": 0, "why": "too timid for a raid"}},
		{"t": 0, "kind": "trip_out", "who": [pc.id, 2], "data": {"k": "hunt", "nm": "the woods nearby", "n": 2}},
		{"t": 0, "kind": "trip_over", "who": [pc.id], "data": {"k": "trade", "nm": "Brackenford", "outcome": "traded", "lost": 1}},
		{"t": 0, "kind": "trip_left", "who": [2, 1], "data": {"name": "x's band", "why": "hungry"}},
		{"t": 0, "kind": "stand_in", "who": [2, pc.id], "data": {"place": "homestead"}},
		{"t": 0, "kind": "caravan_dealt", "who": [pc.id], "data": {"nm": "Brackenford", "sold": {"hide": 3}, "bought": {}}},
		{"t": 0, "kind": "caravan_back", "who": [2], "data": {"nm": "Ashford", "sold": {}, "bought": {"iron": 2}}},
		{"t": 0, "kind": "decided", "who": [2], "data": {"place": "homestead", "kind": "greedy", "choice": "pay", "nm": "the Redbank band", "si": pc.id}},
	]
	for ev in evs:
		var s: String = EventText.sentence(ev, w, defs)
		if s == "" or s.contains("%") or s.contains("{"):
			return "event words for %s: %s" % [ev.kind, s]
	for it in [{"k": "decided", "p": "homestead", "t": 0, "a": 2, "nm": "Hale", "s": "refuse", "o": "greedy", "wn": "the Redbank band"},
			{"k": "trip", "p": "homestead", "t": 0, "a": pc.id, "nm": pc.name, "s": "raided", "o": "raid", "wn": "Brackenford", "n": 3}]:
		var s: String = NewsText.words(w, defs, it, pc)
		if s == "" or s.contains("%"):
			return "news words for %s: %s" % [it.k, s]
	return ""
