extends "res://tools/check_ways150.gd"
## 1.5 (cart_bridges; sim/systems/crossings.gd): a village with more to sell than a handcart holds, and a
## stream that keeps a cart from a village it trades with, sends a work party to bridge it. A made world,
## a stream laid across it with a ford where the walk crosses. tests/test_crossings150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_crossings150.gd [-- <name> ...]

const Crossings := preload("res://sim/systems/crossings.gd")
const Parties := preload("res://sim/systems/parties.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Building := preload("res://sim/systems/building.gd")

const CASES := ["it_bridges_the_stream_of_its_own_accord", "nothing_to_sell_no_bridge", "a_party_builds_it_before_your_eyes",
		"the_player_leads_one", "one_left_unfinished_is_taken_up_again", "a_party_out_is_the_same_after_a_reload"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CASES:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The stream laid, its ford where the walk crosses, all measured, and `a` with a builder: [w, the ford].
func _streamed(rich := true) -> Array:
	var w := _world()
	var r := _river(w, a, b)
	_ground(w, [r.at], "ford")
	w.pc_entity().pos = _far(w, r.at)
	Tiers.update(w, defs)
	_all(w)
	Places.members(w, a)[0].skills["construction"] = 12.0
	if rich:
		_put(w, a, "wool_cloak", 200)
	return [w, r.at]


func _far(w: World, from: Vector2i) -> Vector2i:
	var c := Vector2i(8 if from.x > w.map.width / 2 else w.map.width - 9, 8 if from.y > w.map.height / 2 else w.map.height - 9)
	return Places.free_beside(w, Rect2i(c, Vector2i.ONE), c)


func _target(w: World, e) -> Dictionary:
	for t in Parties.targets(w, defs, e):
		if String(t.what) == "bridge":
			return t
	return {}


func _problems(w: World) -> String:
	var errs := Array(Invariants.check(w, defs))
	return "" if errs.is_empty() else "invariants: %s" % [errs.slice(0, 3)]


func _party(w: World) -> Array:
	var party := Parties.party_of(w, defs, a, true)
	for m in party:
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	return party


func _bridged(w: World, to: String) -> String:
	var at := Crossings.at_of(to)
	if not Crossings.done(w, defs, at):
		return "no bridge stands at %s" % [at]
	_all(w)
	var row: Array = Ways2.way(w, a, b)
	print("   a bridge at %s; %s to %s now: on foot %s, by cart %s" % [at, a, b, row[0], row[1]])
	if int(row[1]) >= 0 or Vector2(at).distance_to(Vector2(int(row[4]), int(row[5]))) > Crossings.LOOK:   # (the made map has a stream of its own on the way: the next to bridge)
		return ""
	return "a cart still can't cross there: %s" % [row]


func it_bridges_the_stream_of_its_own_accord() -> String:
	var r := _streamed()
	var w: World = r[0]
	print("   barred: %s; to spare %.0f kg, a handcart %.0f" % [Crossings.barred(w, defs, a), Crossings.spare_kg(w, defs, a), Crossings.handcart_kg(defs)])
	var ev0 := w.events.size()
	Skip.begin(w, defs)
	for d in 90:
		Chronicle.day(w, defs)
		for i in range(ev0, w.events.size()):
			var ev = w.events[i]
			if String(ev.kind) == "trip_over" and String(ev.data.get("k", "")) == "quarry" and String(ev.data.get("outcome", "")) in ["bridged", "unbridged"]:
				print("   day %d: %s's work party, %s: %s; %s" % [d, ev.data.get("place", ""), ev.data.nm, ev.data.outcome, EventText.told(ev, w, defs)])
				if String(ev.data.outcome) == "bridged" and String(ev.data.get("place", "")) in [a, b]:
					return _problems(w)
		ev0 = w.events.size()
	return "no bridge in 90 skipped days (%s)" % [Crossings.want(w, defs, a, Places.members(w, a)[0])]


func nothing_to_sell_no_bridge() -> String:
	var w: World = _streamed(false)[0]
	_strip(w, a, func(_item): return true)
	var l = Places.members(w, a)[0]
	if _target(w, l).is_empty():
		return "the stream isn't a place to send one"
	var want := Crossings.want(w, defs, a, l)
	return "" if want == "" else "with nothing to sell it wants a bridge: %s" % want


func a_party_builds_it_before_your_eyes() -> String:
	var w: World = _streamed()[0]
	_put(w, a, "poles", 14)   # (over half of what it wants, to be brought; the rest cut there)
	var party := _party(w)
	var t := _target(w, party[0])
	if t.is_empty() or not Parties.start(w, defs, party, String(t.to)):
		return "no party set out (%s)" % [t]
	var g = Trip.band_of(w, party[0])
	var tr: Dictionary = Trip.state(g)
	print("   %s of %d, a %s, still to find %s" % [tr.nm, party.size(), tr.get("br", "?"), tr.get("mat", {})])
	var bank := Vector2i(int(t.x), int(t.y))
	for m in party:
		m.pos = Places.free_beside(w, Rect2i(bank, Vector2i.ONE), bank)
	w.pc_entity().pos = Places.free_beside(w, Rect2i(bank, Vector2i.ONE), bank)
	Tiers.update(w, defs)
	var at := Crossings.at_of(String(t.to))
	var h := 0
	while h < 66 and not Crossings.done(w, defs, at) and g.alive:
		Sim.run(w, defs, Clock.HOUR)
		for need in w.pc_entity().needs:
			w.pc_entity().needs[need] = 90.0
		h += 1
		if "watch" in OS.get_cmdline_user_args():
			var pl = Crossings.begun(w, defs, at)
			print("   %02d:00 %s %s | %s" % [Clock.hour(w.time), pl.pos if pl != null else "", pl.delivered if pl != null else "", party.map(func(m): return [m.pos, m.ai.get("goal", ""), (m.action.type + " " + String(m.action.get("process", ""))) if m.action != null else "", int(m.needs.get("rest", 0)), int(m.needs.get("food", 0)), Inventory.count(m.inventory, "poles")])])
	print("   %d hours in the bubble; the band %s" % [h, tr.get("stage", "")])
	var why := _bridged(w, String(t.to))
	if why != "":
		return "%s (plan %s; %s)" % [why, Crossings.begun(w, defs, at), party.map(func(m): return [m.name, m.pos, m.ai.get("goal", ""), m.action.type if m.action != null else "", m.inventory.map(func(s): return "%s %d" % [s.item, s.qty])])]
	Sim.run(w, defs, 2 * Clock.HOUR)
	if g.alive and String(tr.get("stage", "")) == "there":
		return "the bridge stands and they're still at it"
	return _problems(w)


func the_player_leads_one() -> String:
	var w: World = _streamed()[0]
	var pc = w.pc_entity()
	for bd in Social.bonds_of(w, pc.id, "home"):
		Social.end(w, bd, "moved")
	Social.form(w, "home", pc.id, int(w.place_ids[a]))
	var ts: Array = Trip.targets(w, defs, pc, "quarry").filter(func(t): return String(t.what) == "bridge")
	if ts.is_empty():
		return "no stream to bridge among the player's work parties"
	var why := Trip.set_trip(w, defs, pc, "quarry", String(ts[0].to))
	return "" if why == "" else "it can't be set: %s" % why


func one_left_unfinished_is_taken_up_again() -> String:
	var w: World = _streamed()[0]
	var party := _party(w)
	var t := _target(w, party[0])
	var area: Rect2i = Places.area(w, a)
	var tr := {"to": String(t.to), "x": int(t.x), "y": int(t.y), "p": a}
	Crossings.ready_trip(w, defs, tr, party)
	var stores: Array = Places.stores(w, defs, area).map(func(s): return s.storage)
	var early: bool = Crossings.toil(w, defs, party, tr, 1, stores)
	var at := Crossings.at_of(String(t.to))
	if early or Crossings.begun(w, defs, at) == null:
		return "an hour's work should leave it begun: %s, %s" % [early, Crossings.begun(w, defs, at)]
	_put(w, a, "poles", 30)   # (cut at home since)
	_all(w)
	var t2 := _target(w, party[0])
	if String(t2.get("to", "")) != String(t.to):
		return "the one begun isn't gone back to: %s, then %s" % [t.to, t2]
	if not Parties.settle_now(w, defs, party, String(t2.to)):
		return "not settled"
	var why := _bridged(w, String(t.to))
	return why if why != "" else _problems(w)


func a_party_out_is_the_same_after_a_reload() -> String:
	var w: World = _streamed()[0]
	var party := _party(w)
	var t := _target(w, party[0])
	if not Parties.start(w, defs, party, String(t.to)):
		return "no party"
	var w2 := _reload(w)
	var g1 = Trip.band_of(w, party[0])
	var g2 = Trip.band_of(w2, w2.entities[party[0].id])
	if g2 == null or str(Trip.state(g1)) != str(Trip.state(g2)):
		return "the party changed on load: %s / %s" % [Trip.state(g1), Trip.state(g2) if g2 != null else null]
	Trip.resolve_away(w, defs, g1, true)
	Trip.resolve_away(w2, defs, g2, true)
	var at := Crossings.at_of(String(t.to))
	if Crossings.done(w, defs, at) != Crossings.done(w2, defs, at):
		return "the bridge stands in one and not the other"
	print("   by the numbers it stands: %s" % Crossings.done(w, defs, at))
	return _problems(w)
