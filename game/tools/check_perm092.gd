extends SceneTree
## 0.92: the permanent band (sim/systems/camp_band.gd) and Tend, a healer's trip (sim/systems/tend.gd).
##  - making it permanent: the player's trip band becomes a camping band the player leads; everyone
##    leaves their village (the player too), a partner or grown child follows only if they say yes;
##    beds at the camp; it saves and loads as it was;
##  - trips from camp: set from the camp with no muster; at the end the band goes on;
##  - Tend: a band's healers treat a village's sick and the village pays; an NPC healer sets out for a
##    village whose sick nobody sees to;
##  - camp actions: move camp (not on a village's ground), found a village at the camp, join a village,
##    ask a village for tribute;
##  - the lead is taken only by a challenge (a would-be coup becomes one);
##  - the player dies: the band goes on under a new leader at once, who is the first heir;
##  - a village a band raided sends a patrol at its camp;
##  - the designer's world (`--playtest <world>`) loads, makes a band permanent, and goes on.
## tests/test_perm092.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_perm092.gd [-- <name> ...] [--playtest <world>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const CampBand := preload("res://sim/systems/camp_band.gd")
const Tend := preload("res://sim/systems/tend.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Far := preload("res://sim/systems/far.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Duel := preload("res://tools/duel_lib.gd")
const UTC := "2026-12-16T00:00:00Z"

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
	for name in ["making_it_permanent_leaves_home", "it_saves_and_loads", "a_trip_from_camp_keeps_the_band",
			"tend_treats_and_the_village_pays", "an_npc_healer_goes_to_tend", "moving_camp", "the_camp_is_where_you_stand", "founding_a_village_at_the_camp",
			"joining_a_village", "asking_for_tribute", "the_lead_is_taken_by_challenge", "the_band_goes_on_when_the_player_dies",
			"a_raided_village_sends_a_patrol", "the_words_for_it", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	var yr := Clock.year_seconds(defs.config.calendar)
	w.pc_entity().born = w.time - 25 * yr
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


func _count(w: World, kind: String, since := 0) -> int:
	var n := 0
	for ev in w.events:
		if String(ev.kind) == kind and int(ev.t) >= since:
			n += 1
	return n


func _move(w: World, e, at: Vector2i) -> void:
	e.action = null
	e.pos = at
	if e.id == w.pc:
		Tiers.update(w, defs)


## Someone of the player's home beside them who will come (regard set high), or null.
func _housemates(w: World) -> Array:
	var pc = w.pc_entity()
	return Places.members(w, Places.home_id(w, pc)).filter(func(e): return e != pc and e.kind == "person" and Trouble._grown(w, defs, e))


## A world whose player has a band of `n` housemates (or as many as there are) and has made it permanent.
## [w, g, members] or [w, null, why].
func _permanent(n := 2, p_seed := 7) -> Array:
	var w := _world(p_seed)
	var pc = w.pc_entity()
	var why := _go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	if why != "":
		return [w, null, "trip_set: " + why]
	var mates := _housemates(w)
	var took := []
	for m in mates.slice(0, n):
		Social.shift(w, m.id, pc.id, 80.0 - Social.opinion(w, m.id, pc.id))
		_move(w, m, pc.pos + Vector2i(1, 0))
		var r := _go(w, {"type": "ask_join", "of": m.id})
		if r != "" or Trip.band_of(w, m) == null:
			return [w, null, "ask_join %s: %s %s" % [m.name, r, _last(w, "trip_asked").get("data", {})]]
		took.append(m)
	why = _go(w, {"type": "band_permanent"})
	if why != "":
		return [w, null, "band_permanent: " + why]
	var g = CampBand.led_by(w, defs, pc)
	if g == null:
		return [w, null, "no camp band"]
	return [w, g, took]


# --- making it permanent ---------------------------------------------------------------------------

func making_it_permanent_leaves_home() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if CampBand.permanent_refusal(w, defs, pc) == "":
		return "no band yet: refused"
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	var mates := _housemates(w)
	if mates.size() < 2:
		return "the homestead should have two grown housemates (has %d)" % mates.size()
	var a = mates[0]
	var b = mates[1]
	# b is a's partner, not of the band: asked to come along when a goes.
	if Social.bonds_between(w, a.id, b.id, "partner").is_empty():
		Social.form(w, "partner", a.id, b.id, {}, true)
	Social.shift(w, b.id, a.id, 90.0 - Social.opinion(w, b.id, a.id))
	Social.shift(w, a.id, pc.id, 80.0 - Social.opinion(w, a.id, pc.id))
	_move(w, a, pc.pos + Vector2i(1, 0))
	_go(w, {"type": "ask_join", "of": a.id})
	if Trip.band_of(w, a) == null:
		return "a should join: %s" % [_last(w, "trip_asked").get("data", {})]
	var why := _go(w, {"type": "band_permanent"})
	if why != "":
		return "band_permanent: " + why
	var g = CampBand.led_by(w, defs, pc)
	if g == null or not CampBand.mine(w, defs, g):
		return "the player should lead a camping band"
	if Trip.is_trip(g) or Trip.trips(w).has(g):
		return "the band is no trip now"
	for e in [pc, a]:
		if not Places.is_group_home(Places.home_id(w, e)):
			return "%s should live at the camp, not %s" % [e.name, Places.home_id(w, e)]
		if e.bed == null or not Places.camp_rect(g).has_point(e.bed):
			return "%s should have a bed at the camp (%s)" % [e.name, e.bed]
	if String(w.atlas.get("home", "")) != "":
		return "the atlas's home should be cleared"
	var kin := _last(w, "band_kin")
	if kin.is_empty() or int(kin.who[0]) != b.id:
		return "the partner should be asked: %s" % [kin]
	var came: bool = Groups.group_of(w, b) == g
	if came != (int(kin.data.yes) == 1):
		return "the partner's answer should stand: %s, in band %s" % [kin.data, came]
	if not came and Places.home_id(w, b) != home:
		return "a partner who stays stays home"
	if _last(w, "band_permanent").is_empty():
		return "band_permanent recorded"
	# A partner who'd come: the answer is by regard and pull, no draw.
	var ans := CampBand.kin_answer(w, defs, b, a, pc)
	Social.shift(w, b.id, a.id, -200.0)
	var ans2 := CampBand.kin_answer(w, defs, b, a, pc)
	if float(ans2.will) >= float(ans.will):
		return "thinking less of them should make a partner less willing"
	# A day goes by at the camp: the band stays, nobody is sent wandering.
	Sim.run(w, defs, Clock.DAY)
	if not g.alive or Groups.leader_id(g) != pc.id or pc.ai.has("wandering"):
		return "the band should go on a day, the player leading (alive %s, leader %d)" % [g.alive, Groups.leader_id(g)]
	return _problems(w)


func it_saves_and_loads() -> String:
	var r := _permanent(1)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var before := _json(w)
	var d := Codec.from_dict(JSON.parse_string(before), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	if _json(w2) != before:
		return "the world should round-trip"
	var pc2 = w2.pc_entity()
	var g2 = CampBand.led_by(w2, defs, pc2)
	if g2 == null or int(g2.id) != int(g.id) or Places.home_id(w2, pc2) != Places.GROUP_HOME + str(g.id):
		return "the player should still lead the band and live at its camp"
	Sim.run(w, defs, 6 * Clock.HOUR)
	Sim.run(w2, defs, 6 * Clock.HOUR)
	if _json(w) != _json(w2):
		return "the loaded world should go on exactly as the one that wasn't saved"
	return _problems(w2)


func a_trip_from_camp_keeps_the_band() -> String:
	var r := _permanent(2)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	var n := Groups.members(w, g).size()
	if Trip.muster_option(w, defs, r[2][0]) != {}:
		return "no muster in a permanent band"
	var why := _go(w, {"type": "trip_set", "k": "hunt", "to": "woods"})
	if why != "":
		why = _go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	if why != "":
		return "trip_set from the camp: " + why
	if Trip.band_of(w, pc) != g:
		return "the trip should be the band's own"
	if _go(w, {"type": "trip_drop", "of": r[2][0].id}) == "":
		return "nobody is dropped from a permanent band"
	if CampBand.move_refusal(w, defs, pc) == "":
		return "no moving camp with a trip set"
	why = _go(w, {"type": "set_out"})
	if why != "":
		return "set_out: " + why
	Sim.run(w, defs, Clock.HOUR)
	_go(w, {"type": "trip_cancel"})
	Sim.run(w, defs, 10 * 60)
	if not g.alive or g.ai.has("trip") or Groups.members(w, g).size() != n:
		return "the band should go on as it was (alive %s, trip %s, %d of %d)" % [g.alive, g.ai.has("trip"), Groups.members(w, g).size(), n]
	if _last(w, "trip_over").is_empty() or Trip.trips(w).has(g):
		return "the trip should be over"
	if not Places.is_group_home(Places.home_id(w, pc)):
		return "the player still lives at the camp"
	# Again: a second trip may be set.
	if _go(w, {"type": "trip_set", "k": "patrol", "to": "home"}) != "":
		return "a second trip from the camp"
	_go(w, {"type": "trip_cancel"})
	return _problems(w)


# --- Tend ------------------------------------------------------------------------------------------

## A world with `n` of Brackenford sick with fever and none of it able to treat.
func _sick_village(w: World, n: int) -> Array:
	var sick := []
	for m in Places.members(w, "brackenford"):
		m.skills["medicine"] = 0.0
		if sick.size() < n and m.conditions.is_empty() and m.kind == "person":
			Disease.fall_ill(w, defs, m, "fever")
			if not m.conditions.is_empty():
				sick.append(m)
	return sick


func tend_treats_and_the_village_pays() -> String:
	var w := _world()
	var sick := _sick_village(w, 2)
	if sick.size() < 2:
		return "two of Brackenford should fall ill"
	var healer = null
	for m in _housemates(w):
		healer = m
		break
	if healer == null:
		return "a housemate to be the healer"
	healer.skills["medicine"] = 5.0
	var t := Tend.targets(w, defs, healer)
	var bt := {}
	for x in t:
		if String(x.to) == "brackenford":
			bt = x
	if bt.is_empty() or int(bt.n) != sick.size():
		return "Brackenford should be a place to tend, with %d sick: %s" % [sick.size(), t]
	var why := Trip.set_trip(w, defs, healer, "tend", "brackenford")
	if why != "":
		return "set_trip tend: " + why
	var regard0 := Social.opinion(w, sick[0].id, healer.id)
	var g = Trip.band_of(w, healer)
	Trip.resolve_away(w, defs, g, true)
	var over := _last(w, "trip_over")
	if over.is_empty() or String(over.data.outcome) != "tended" or int(over.data.get("healed", 0)) != sick.size():
		return "the trip should end tended, both healed: %s" % [over.get("data", {})]
	for s in sick:
		if not s.conditions.all(func(c): return bool(c.get("treated", false))):
			return "%s should be treated" % s.name
	if Social.opinion(w, sick[0].id, healer.id) <= regard0:
		return "the treated should think better of the healer"
	if Places.home_id(w, healer) == "brackenford" or Trip.band_of(w, healer) != null:
		return "the healer is home again, no band"
	# Nobody there to treat: none to go to.
	if Tend.targets(w, defs, healer).any(func(x): return String(x.to) == "brackenford"):
		return "treated, Brackenford has nobody left to tend"
	return _problems(w)


func an_npc_healer_goes_to_tend() -> String:
	var w := _world()
	var sick := _sick_village(w, 3)
	if sick.size() < 2:
		return "Brackenford should have two sick"
	var healer = null
	for m in _housemates(w):
		healer = m
		break
	healer.skills["medicine"] = 5.0
	healer.ai["aim"] = {"id": "care"}   # (1.7, healers_sent_out: they go for reasons of their own, once they hear of it)
	_move(w, w.pc_entity(), Vector2i(5, 5))   # (the player away: the healer goes off the map)
	healer.ai["news"] = healer.ai.get("news", []).filter(func(it): return String(it.k) != "fell_ill")
	for m in _housemates(w):
		m.ai["news"] = m.ai.get("news", []).filter(func(it): return String(it.k) != "fell_ill")
	if Tend.day(w, defs) != 0:
		return "nobody has heard of it, and somebody went"
	healer.ai["news"].append({"k": "fell_ill", "p": "brackenford", "t": w.time, "a": sick[0].id, "nm": sick[0].name, "s": "fever"})
	if Tend.day(w, defs) != 1:
		return "a healer who lives for it, and has heard, should go: wants it %.2f, %.1f hours, %s" % [Tend.want(w, defs, healer), Tend.hours_to(w, defs, healer, "brackenford"), Tend.heard(w, healer, "brackenford", sick)]
	var g = null
	for tg in Trip.trips(w):
		if String(Trip.state(tg).get("k", "")) == "tend":
			g = tg
	if g == null or String(Trip.state(g).get("to", "")) != "brackenford":
		return "a healer should be out on a Tend trip to Brackenford: %s" % [Trip.state(g) if g != null else {}]
	healer = Trip.leader(w, g)
	if float(healer.skills.get("medicine", 0.0)) < Tend.TEND_SKILL or Places.home_id(w, healer) == "brackenford":
		return "the healer is one of another village who knows medicine"
	if Tend.day(w, defs) != 0:
		return "one healer to a village at a time"
	for i in 72:
		Sim.run(w, defs, Clock.HOUR)
		if Trip.band_of(w, healer) == null:
			break
	var over := _last(w, "trip_over")
	if over.is_empty() or String(over.data.k) != "tend":
		return "the trip should end: %s" % [over.get("data", {})]
	if _count(w, "treated") == 0:
		return "someone should be treated (outcome %s)" % String(over.data.outcome)
	return _problems(w)


# --- camp actions -------------------------------------------------------------------------------------

func moving_camp() -> String:
	var r := _permanent(1)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	var b_area := Places.area(w, "brackenford")
	_move(w, pc, b_area.get_center())
	# 0.92.1: from inside a village, the nearest ground outside every village (never in one)
	var in_v := CampBand.player_spot(w, defs, g, pc.pos)
	if in_v.x < 0 or in_v == pc.pos or Culture.inside(w, in_v) or CampBand.site_refusal(w, defs, g, in_v) != "":
		return "in a village the camp would go to the nearest ground outside it (%s from %s)" % [in_v, pc.pos]
	var old: Vector2i = g.pos
	var to := Vector2i(-1, -1)
	for dist in range(14, 40, 2):
		for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var at: Vector2i = old + dir * dist
			if to.x < 0 and w.map.in_bounds(at):
				_move(w, pc, at)
				if CampBand.move_refusal(w, defs, pc) == "" and CampBand.player_spot(w, defs, g, at) == at:
					to = at
	if to.x < 0:
		return "somewhere near to move to"
	var regard := Social.opinion(w, r[2][0].id, pc.id)
	var why := _go(w, {"type": "camp_move"})
	if why != "":
		return "camp_move: " + why
	if g.pos != to or not Places.camp_rect(g).has_point(r[2][0].bed) or not Places.camp_rect(g).has_point(pc.bed):
		return "the camp and its beds should move"
	var ev := _last(w, "camp_moved")
	if ev.is_empty():
		return "camp_moved recorded"
	var drop := regard - Social.opinion(w, r[2][0].id, pc.id)
	if (int(ev.data.bare) == 1) != (drop >= CampBand.GRUMBLE_MOVE - 0.01):
		return "bare land is grumbled at, good land isn't (bare %d, drop %.1f)" % [int(ev.data.bare), drop]
	# A bare camp grumbles each day.
	var before := Social.opinion(w, r[2][0].id, pc.id)
	CampBand._grumble(w, defs, g, CampBand.GRUMBLE, "bare")
	if Social.opinion(w, r[2][0].id, pc.id) > before - CampBand.GRUMBLE + 0.01:
		return "a grumble costs regard"
	return _problems(w)


## 0.92.1 (the designer: "the player's camp may sit anywhere outside a village border, where they
## stand"): made permanent out in the wild, the camp is pitched where the player stands, not at the
## NPC bands' berth; made permanent at home, it goes to the nearest ground outside every border, much
## nearer than the berth would put it.
func the_camp_is_where_you_stand() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home_c: Vector2i = Places.area(w, Places.home_id(w, pc)).get_center()
	var npc_spot: Vector2i = Groups.camp_spot(w, defs, pc.pos, Vector2i(-1, -1), Groups.berth(defs, pc))
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	var at_home := CampBand._camp_spot(w, defs, pc)
	if at_home.x < 0 or Culture.inside(w, at_home):
		return "from home: somewhere outside the borders (%s)" % at_home
	print("  from home at %s: the camp at %s (%.0f tiles); an NPC band's berth: %s (%.0f tiles)" % [pc.pos, at_home,
			(Vector2(at_home) - Vector2(pc.pos)).length(), npc_spot, (Vector2(npc_spot) - Vector2(pc.pos)).length()])
	if npc_spot.x >= 0 and (Vector2(at_home) - Vector2(pc.pos)).length() > (Vector2(npc_spot) - Vector2(pc.pos)).length() + 0.01:
		return "the player's camp is no further than the NPC bands' berth"
	# out in the wild: right here
	var wild := Vector2i(-1, -1)
	for d in range(20, 60, 2):
		for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var p: Vector2i = home_c + dir * d
			if wild.x < 0 and CampBand._camp_fits(w, defs, Trip.band_of(w, pc), p):
				wild = p
	if wild.x < 0:
		return "somewhere in the wild to stand"
	_move(w, pc, wild)
	var why := _go(w, {"type": "band_permanent"})
	if why != "":
		return "band_permanent: " + why
	var g = CampBand.led_by(w, defs, pc)
	if g == null or g.pos != wild:
		return "the camp is pitched where the player stands (%s, at %s)" % [wild, g.pos if g != null else null]
	return _problems(w)


func founding_a_village_at_the_camp() -> String:
	var r := _permanent(2)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	_move(w, pc, g.pos + Vector2i(0, 1))
	var why := CampBand.found_refusal(w, defs, pc)
	print("  (the bare camp: %s, parts %s)" % [why if why != "" else "foundable", CampBand.reckon(w, defs, g).parts])
	if not why.begins_with("Food stored here: 0 of"):
		return "a fresh camp can't found at once, whatever its draw (0.92.1): %s" % why
	# Food in the packs and a hut and a field beside the camp: enough to draw people.
	for e in Groups.members(w, g):
		Inventory.add(e.inventory, "dried_meat", 30)
		w.ledger_change("dried_meat", 30)
	var camp := Places.camp_rect(g)
	for p in [camp.position + Vector2i(-6, 0), camp.position + Vector2i(camp.size.x + 1, 0), camp.position + Vector2i(0, camp.size.y + 1)]:
		if w.map.walkable(p) and w.structure_at(p) == null:
			w.add_structure(defs, "field", p)
	var rk := CampBand.reckon(w, defs, g)
	# 0.92.1 (the designer): founding from a camp counts stored food only: the packs count for nothing
	if float(rk.food_days) > 0.0:
		return "food in the packs counts for nothing at the camp (%.1f days)" % float(rk.food_days)
	var pack_draw := int(rk.draw)
	print("  (packs full, fields beside: draw %d of %d, parts %s: %s)" % [pack_draw, Strikeout.FOUND_DRAW, rk.parts, CampBand.found_refusal(w, defs, pc, rk)])
	# ...food in a store built at the camp does
	var cellar := {}
	for y in range(camp.position.y, camp.end.y - 1):
		for x in range(camp.position.x, camp.end.x - 1):
			var ok := cellar.is_empty()
			for t in [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x, y + 1), Vector2i(x + 1, y + 1)]:
				if not w.map.walkable(t) or w.structure_at(t) != null:
					ok = false
			if ok:
				cellar = w.add_structure(defs, "root_cellar", Vector2i(x, y))
	if cellar.is_empty():
		return "room for a root cellar at the camp"
	w.index_structures(defs)
	var n_people: int = Groups.members(w, g).size()
	# 0.92.1 (the designer: "the band must settle and stock up first"): stored food of BAND_FOOD_DAYS a
	# head before founding, whatever the draw; the red reason says how much is stored of how much
	var per: float = Raids.per_day_food(defs)
	var nut := float(defs.get_def("items", "dried_meat").properties.nutrition)
	var short := int(floor(per * Strikeout.BAND_FOOD_DAYS * n_people / nut)) - 1
	Inventory.add(cellar.storage, "dried_meat", short)
	w.ledger_change("dried_meat", short)
	rk = CampBand.reckon(w, defs, g)
	why = CampBand.found_refusal(w, defs, pc, rk)
	var want_words := "of %d days." % ceili(Strikeout.BAND_FOOD_DAYS * n_people)
	print("  (a little stored, draw %d: %s)" % [int(rk.draw), why])
	if not why.begins_with("Food stored here:") or not why.ends_with(want_words):
		return "short of %s days a head stored, founding waits and says so: %s" % [Strikeout.BAND_FOOD_DAYS, why]
	if _go(w, {"type": "band_found", "name": "Newbury"}) == "":
		return "band_found goes through short of stored food"
	Inventory.add(cellar.storage, "dried_meat", 30 * n_people)
	w.ledger_change("dried_meat", 30 * n_people)
	rk = CampBand.reckon(w, defs, g)
	if float(rk.food_days) <= 0.0 or int(rk.draw) <= pack_draw:
		return "food in the camp's store counts (%.1f days, draw %d from %d)" % [float(rk.food_days), int(rk.draw), pack_draw]
	why = CampBand.found_refusal(w, defs, pc, rk)
	if why != "":
		return "with stored food and fields it should be foundable: %s (draw %d, parts %s)" % [why, int(rk.draw), rk.parts]
	var people: Array = Groups.members(w, g)
	why = _go(w, {"type": "band_found", "name": "Newbury"})
	if why != "":
		return "band_found: " + why
	var pid := Places.home_id(w, pc)
	if not w.place_ids.has(pid) or g.alive:
		return "the player should live in a new village and the band be over (%s, alive %s)" % [pid, g.alive]
	for e in people:
		if Places.home_id(w, e) != pid:
			return "%s should live in the new village" % e.name
	if Trouble.decider(w, defs, pid) != pc:
		return "the player heads it"
	if _last(w, "founded_village").is_empty():
		return "founded_village recorded"
	return _problems(w)


func joining_a_village() -> String:
	var r := _permanent(1)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	var area := Places.area(w, "brackenford")
	_move(w, pc, area.get_center())
	var head = Trouble.decider(w, defs, "brackenford")
	if head == null:
		return "Brackenford has a head"
	Social.shift(w, head.id, pc.id, -100.0)
	if not CampBand.join_refusal(w, defs, pc, "brackenford").contains("think"):
		return "a head who thinks little of the player says no: %s" % CampBand.join_refusal(w, defs, pc, "brackenford")
	Social.shift(w, head.id, pc.id, 100.0 + CampBand.JOIN_OPINION - Social.opinion(w, head.id, pc.id))
	if CampBand.join_refusal(w, defs, pc, "brackenford").contains("bed"):   # (room for them)
		for dx in range(2, 20):
			var at := Vector2i(area.end.x + dx, area.position.y + 2)
			if w.map.walkable(at) and w.map.walkable(at + Vector2i(2, 1)) and w.structure_at(at) == null:
				w.add_structure(defs, "hut", at, 8.0)
				break
	var people: Array = Groups.members(w, g)
	var why := _go(w, {"type": "band_join", "place": "brackenford"})
	if why != "":
		return "band_join: " + why
	if g.alive:
		return "the band should be over"
	for e in people:
		if Places.home_id(w, e) != "brackenford":
			return "%s should live at Brackenford" % e.name
	if _last(w, "band_joined").is_empty():
		return "band_joined recorded"
	return _problems(w)


func asking_for_tribute() -> String:
	var r := _permanent(2)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	if CampBand.demand_refusal(w, defs, pc, "brackenford") == "":
		return "away from it, no asking"
	_move(w, pc, Places.area(w, "brackenford").get_center())
	var store = Places.fullest_store(w, defs, Places.area(w, "brackenford"))
	if store != null:   # (something worth asking for)
		Inventory.add(store.storage, "coin", 30)
		w.ledger_change("coin", 30)
	var head = Trouble.decider(w, defs, "brackenford")
	var regard := Social.opinion(w, head.id, pc.id)
	var why := _go(w, {"type": "band_demand", "place": "brackenford"})
	if why != "":
		return "band_demand: " + why
	var ev := _last(w, "band_demand")
	if ev.is_empty() or not String(ev.data.choice) in ["paid", "refused"]:
		return "the head should answer: %s" % [ev]
	if Social.opinion(w, head.id, pc.id) > regard - CampBand.DEMAND_AFFRONT + 0.01:
		return "asking is an affront"
	if String(ev.data.choice) == "paid" and ev.data.get("items", {}).is_empty():
		return "paid: goods handed over"
	if CampBand.demand_refusal(w, defs, pc, "brackenford") == "":
		return "not again so soon"
	var rb: Dictionary = Bands.state(g).get("h", {})
	if not rb.has("brackenford"):
		return "the band remembers it"
	return _problems(w)


# --- the lead ------------------------------------------------------------------------------------------

func the_lead_is_taken_by_challenge() -> String:
	var r := _permanent(2)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	var a = r[2][0]
	var b = r[2][1]
	_move(w, a, pc.pos + Vector2i(1, 0))
	_move(w, b, pc.pos + Vector2i(0, 1))
	# The band can't stand the player and thinks the world of `a`: the midnight's would-be coup is a challenge.
	for o in [a, b]:
		Social.shift(w, o.id, pc.id, -5.0 - Social.opinion(w, o.id, pc.id))
	Social.shift(w, b.id, a.id, 90.0 - Social.opinion(w, b.id, a.id))
	Social.shift(w, pc.id, a.id, 50.0 - Social.opinion(w, pc.id, a.id))
	Groups._membership(w, defs, g)
	if _count(w, "overthrown") > 0:
		return "no overthrowing the player"
	var ev := _last(w, "band_challenged")
	if ev.is_empty():
		var ch := CampBand.challenge_refusal(w, defs, a, false)
		why_print("no challenge: refusal '%s', standing a %.1f pc %.1f" % [ch, Groups.standing(w, a.id, Groups.members(w, g)), Groups.standing(w, pc.id, Groups.members(w, g))])
		why_print("   (the rule: a rival under 0 regard with standing past the leader's + %s)" % Groups.OVERTHROW_MARGIN)
		# Ask outright instead.
		if CampBand.challenge(w, defs, a) != "":
			return "a member can challenge: %s" % CampBand.challenge(w, defs, a)
		ev = _last(w, "band_challenged")
	if CampBand.challenge_refusal(w, defs, a) == "":
		return "one challenge in %d days" % Lazy_rest()
	if bool(ev.data.won):
		if Groups.leader_id(g) != a.id or CampBand.mine(w, defs, g):
			return "won, a leads"
		if Groups.group_of(w, pc) != g:
			return "the player stays of the band"
	else:
		if Groups.leader_id(g) != pc.id:
			return "lost, the player leads still"
	# The player challenges back once rested.
	if bool(ev.data.won):
		pc.ai.erase("challenged")
		Social.shift(w, b.id, pc.id, 100.0 - Social.opinion(w, b.id, pc.id))
		Social.shift(w, b.id, a.id, -50.0 - Social.opinion(w, b.id, a.id))
		var why := _go(w, {"type": "band_challenge"})
		if why != "":
			return "the player may challenge: " + why
		if not bool(_last(w, "band_challenged").data.won) or Groups.leader_id(g) != pc.id:
			return "with the band behind them the player wins it back: %s" % [_last(w, "band_challenged").data]
	return _problems(w)


func why_print(s: String) -> void:
	print("  " + s)


func Lazy_rest() -> int:
	return preload("res://sim/systems/covenant.gd").REST_DAYS


func the_band_goes_on_when_the_player_dies() -> String:
	var r := _permanent(2)
	if r[1] == null:
		return String(r[2])
	var w: World = r[0]
	var g = r[1]
	var pc = w.pc_entity()
	Needs.die(w, defs, pc, "wounds")
	if not g.alive:
		return "the band goes on"
	var lead := Groups.leader_id(g)
	if lead == pc.id or not (r[2] as Array).any(func(e): return e.id == lead):
		return "a member leads it now (%d)" % lead
	var hs := Succession.heirs(w, defs)
	if hs.is_empty() or int(hs[0].id) != lead:
		return "the band's new leader is the first heir: %s" % [hs.map(func(e): return e.name)]
	var why := Succession.succeed(w, defs, hs[0])
	if why != "":
		return "succeed: " + why
	if not CampBand.mine(w, defs, g):
		return "the heir leads the player's band"
	Sim.run(w, defs, 6 * Clock.HOUR)
	if not g.alive or Groups.leader_id(g) != w.pc:
		return "the band goes on under its new leader"
	return _problems(w)


func a_raided_village_sends_a_patrol() -> String:
	var w := _world()
	var b_area := Places.area(w, "brackenford")
	# A small band camped near Brackenford that raided it.
	var party := []
	var start: Vector2i = b_area.get_center()
	for i in 2:
		var e = Duel.person(w, defs, "Rover%d" % i, start, [], "defensive", "melee", {"strength": 8})
		e.ai["wandering"] = {"since": w.time, "from": "eastmere"}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return "a band should form"
	var g = Groups.group_of(w, party[0])
	var spot: Vector2i = Groups.camp_spot(w, defs, b_area.get_center() + Vector2i(30, 0), Vector2i(-1, -1), 4)
	if spot.x < 0:
		return "a camp spot near Brackenford"
	Groups.relocate(w, defs, g, spot)
	Bands.note(w, defs, g, "brackenford", "raid")
	for m in Places.members(w, "brackenford"):
		if Trouble._grown(w, defs, m):
			Inventory.add(m.inventory, "spear", 1)
			w.ledger_change("spear", 1)
			m.attributes["strength"] = 13
	_move(w, w.pc_entity(), Vector2i(5, 5))
	var sent := false
	for d in 20:
		CampBand.patrol_day(w, defs)
		if not _last(w, "patrol_sent").is_empty():
			sent = true
			break
		w.time += Clock.DAY
	if not sent:
		var fighters := Places.members(w, "brackenford").filter(func(m): return preload("res://sim/systems/threat.gd").fighter(w, defs, m) > 0.0)
		return "Brackenford should send a patrol (fighters %d, band strength %.1f)" % [fighters.size(), Bands.strength(w, defs, Groups.members(w, g))]
	var ev := _last(w, "patrol_sent")
	var lead = w.entities.get(int(ev.who[0]))
	var tg = Trip.band_of(w, lead)
	if tg == null or String(Trip.state(tg).get("to", "")) != "band:%d" % int(g.id):
		return "the patrol goes at the band's camp"
	CampBand.patrol_day(w, defs)
	if _count(w, "patrol_sent") != 1:
		return "one patrol for one raid"
	return _problems(w)


func the_words_for_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var evs := [
		{"t": 0, "kind": "band_permanent", "who": [pc.id, 1], "data": {"name": "the Ash band", "n": 3}},
		{"t": 0, "kind": "band_kin", "who": [2, pc.id, 1], "data": {"yes": 0, "why": "too settled at home"}},
		{"t": 0, "kind": "band_kin", "who": [2, pc.id, 1], "data": {"yes": 1, "why": "follows their partner"}},
		{"t": 0, "kind": "band_asked", "who": [pc.id, 2, 1], "data": {"yes": 1, "why": "unhappy at home", "name": "the Ash band"}},
		{"t": 0, "kind": "band_grumbled", "who": [pc.id, 2], "data": {"why": "bare", "name": "the Ash band"}},
		{"t": 0, "kind": "band_challenged", "who": [2, pc.id], "data": {"name": "the Ash band", "won": true, "for": 2, "against": 1}},
		{"t": 0, "kind": "band_joined", "who": [pc.id], "data": {"place": "brackenford", "band": "the Ash band"}},
		{"t": 0, "kind": "patrol_sent", "who": [2, 1], "data": {"place": "brackenford", "name": "the Ash band"}},
		{"t": 0, "kind": "left_home", "who": [2], "data": {"place": "brackenford", "band": 1}},
		{"t": 0, "kind": "trip_over", "who": [pc.id], "data": {"k": "tend", "nm": "Brackenford", "outcome": "tended", "lost": 0}},
	]
	for ev in evs:
		var s: String = EventText.sentence(ev, w, defs)
		if s == "" or s.contains("%") or s.contains("{"):
			return "event words for %s: %s" % [ev.kind, s]
	return ""


func the_designers_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	var already := {}
	for p in Invariants.check(w, defs):
		already[String(p)] = true
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var why := _go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	if why != "":
		return "trip_set: " + why
	var mates := Places.members(w, home).filter(func(e): return e != pc and e.kind == "person" and Trouble._grown(w, defs, e))
	for m in mates.slice(0, 2):
		Social.shift(w, m.id, pc.id, 80.0 - Social.opinion(w, m.id, pc.id))
		_move(w, m, pc.pos + Vector2i(1, 0))
		_go(w, {"type": "ask_join", "of": m.id})
	why = _go(w, {"type": "band_permanent"})
	if why != "":
		return "band_permanent: " + why
	var g = CampBand.led_by(w, defs, pc)
	print("  (%s: %d strong, camp at %s; %d of %s stayed)" % [g.name, Groups.members(w, g).size(), g.pos, Places.members(w, home).size(), home])
	var before := _json(w)
	var d2 := Codec.from_dict(JSON.parse_string(before), defs)
	if d2.world == null or _json(d2.world) != before:
		return "round-trips with the band"
	Sim.run(w, defs, Clock.DAY)
	if not g.alive or Groups.leader_id(g) != pc.id or not Places.is_group_home(Places.home_id(w, pc)):
		return "a day on, the band and the player at its camp"
	var fresh := []
	for p in Invariants.check(w, defs):
		if not already.has(String(p)):
			fresh.append(p)
	return "" if fresh.is_empty() else "invariants: %s" % [fresh]
