extends SceneTree
## 0.79: Aggressive goes in (playtest: "I've got everyone set to Aggressive Melee and they don't
## appear to be being very aggressive, they seem to be keeping their distance a bit... the fights
## aren't particularly smooth or easy to 'read'"). systems/formations.gd, systems/team.gd.
##  1. A shield wall's hard hitters hold the flanks ("holds the line") until the foe is near, then go
##     in ("charges in"), once each; the guards keep the middle; the archers never charge.
##  2. A standoff ends: two sides holding, nobody coming, and after a few rounds the attack role goes in.
##  3. The wedge goes in as one: its hard hitters' first blows come close together.
##  4. In a formation the Team's Aggressive wait doesn't apply; Loose, it still does.
##  5. Behind a palisade the shield wall's flanks hold.
##  6. A fight saved once the attack role is let go loads and goes on the same.
##   godot --headless --path game --script res://tools/check_aggr079.gd [-- --only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")
const EventText := preload("res://view/event_text.gd")

const PLAIN := ["steady", "curious"]
const PAD := 200

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for kind in defs.ids("animals"):
		defs.get_def("animals", kind).get("livestock", {}).erase("feral")
	var only: Array = []
	var raw := OS.get_cmdline_user_args()
	var i := raw.find("--only")
	if i >= 0:
		only = raw.slice(i + 1)
	var failed := 0
	for name in ["a_wall_lets_its_hard_hitters_go", "a_standoff_ends", "the_wedge_goes_in_together",
			"no_waiting_in_a_formation", "behind_a_palisade_the_flanks_hold", "a_saved_fight_goes_on_the_same"]:
		if not only.is_empty() and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _wild(p_seed: int, room := 9) -> Array:
	var w := Duel.world(defs, p_seed)
	Formations.forget()
	return [w, Duel.wild_tile(w, w.pc_entity().pos, 14, room)]


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
	_tough(e)
	return e


func _tough(e, hp := PAD) -> void:
	e.hp_max = hp
	e.hp = hp
	e.attributes["strength"] = PAD
	e.attributes["willpower"] = 30


func _fed(w: World) -> void:
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive:
			for n in defs.ids("needs"):
				o.needs[n] = 100.0


func _group(w: World, people: Array, label: String):
	var g = Groups._new_group(w, defs, "trip", label, null)   # (0.79.1: companies are gone; a trip is the side check_form067 uses)
	Groups._bind(w, defs, people[0], g, true)
	for e in people.slice(1):
		Groups._bind(w, defs, e, g, false)
	w._home_cache = {}
	Formations.forget()
	return g


func _rounds(w: World, rounds: int, each := Callable()) -> String:
	for i in rounds:
		Sim.run(w, defs, int(defs.config.combat.round_seconds))
		_fed(w)
		if each.is_valid():
			var s: String = each.call(i)
			if s != "":
				return s
	return ""


func _events(w: World, kind: String, id := -1) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and (id < 0 or (ev.who.size() > 0 and int(ev.who[0]) == id)))


## The first blow each of `people` struck, in game seconds from `t0` (-1: none).
func _first_blows(w: World, people: Array, t0: int) -> Dictionary:
	var out := {}
	for e in people:
		out[e.id] = -1
	for ev in w.events:
		if String(ev.kind) != "attacked" or int(ev.t) < t0 or ev.who.is_empty():
			continue
		var by := int(ev.who[0])
		if out.has(by) and int(out[by]) < 0:
			out[by] = int(ev.t) - t0
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


## A shield wall: a Defensive leader and guard (spear and shield), two Aggressive axes, an archer.
func _wall(w: World, at: Vector2i) -> Dictionary:
	var lead = _person(w, "Leader", at, ["spear", "shield"], "defensive", "melee")
	var g = _person(w, "Guard", at + Vector2i(1, 0), ["spear", "shield"], "defensive", "melee")
	var x1 = _person(w, "Axe1", at + Vector2i(-2, 0), ["axe"], "aggressive", "melee")
	var x2 = _person(w, "Axe2", at + Vector2i(3, 0), ["axe"], "aggressive", "melee")
	var ar = _person(w, "Archer", at + Vector2i(0, 2), ["bow"], "defensive", "ranged")
	_group(w, [lead, g, x1, x2, ar], "The side")
	lead.ai["formation"] = "shield_wall"
	return {"lead": lead, "guards": [lead, g], "axes": [x1, x2], "archer": ar, "all": [lead, g, x1, x2, ar]}


# --- 1. the wall lets its hard hitters go ------------------------------------------------------------

func a_wall_lets_its_hard_hitters_go() -> String:
	var a := _wild(7901, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall(w, at)
	var foes := []
	for i in 3:
		foes.append(_person(w, "Raider%d" % i, at + Vector2i(i - 1, -10), ["club"], "aggressive", "melee", true))
	for f in foes:
		Combat.engage(w, defs, f, s.lead)
	var t0 := w.time
	var guard_drift := {"most": 0}
	var starts := {}
	_rounds(w, 3)
	for gd in s.guards:
		starts[gd.id] = gd.pos
	_rounds(w, 40, func(_i):
		for gd in s.guards:
			if gd.alive and gd.pos != null:
				guard_drift.most = maxi(int(guard_drift.most), Combat.dist(gd.pos, starts[gd.id]))
		return "")
	var held := _events(w, "holds_line")
	var went := _events(w, "went_in")
	var fb := _first_blows(w, s.axes, t0)
	print("  holds the line: %s; charges in: %s at %s s; the axes' first blows %s; guards drifted %d; the archer charged %d" % [
			held.map(func(ev): return w.entities[int(ev.who[0])].name), went.map(func(ev): return w.entities[int(ev.who[0])].name),
			went.map(func(ev): return int(ev.t) - t0), fb.values(), guard_drift.most, _events(w, "went_in", s.archer.id).size()])
	for x in s.axes:
		if _events(w, "went_in", x.id).size() != 1:
			return "%s should charge in once (%d)" % [x.name, _events(w, "went_in", x.id).size()]
		if int(fb[x.id]) < 0:
			return "%s, let go, should strike" % x.name
	for e in s.all:
		if _events(w, "holds_line", e.id).size() > 1:
			return "holding the line is said once: %s %d" % [e.name, _events(w, "holds_line", e.id).size()]
	if held.is_empty():
		return "a shield wall holds the line before the foe is near"
	if not _events(w, "went_in", s.archer.id).is_empty() or not _events(w, "went_in", s.lead.id).is_empty():
		return "only those who go in hard charge in"
	if int(guard_drift.most) > 3:
		return "the guards keep the middle (drifted %d)" % guard_drift.most
	var words := EventText.sentence(went[0], w, defs)
	if words.find("charges in") < 0 or EventText.sentence(held[0], w, defs).find("holds the line") < 0:
		return "the words: %s / %s" % [words, EventText.sentence(held[0], w, defs)]
	return _problems(w)


# --- 2. a standoff ----------------------------------------------------------------------------------------

func a_standoff_ends() -> String:
	var a := _wild(7902, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall(w, at)
	# the other side holds too: three Defensive, a shield wall of their own, nobody coming
	var them := []
	for i in 3:
		them.append(_person(w, "Holder%d" % i, at + Vector2i(i - 1, -8), ["spear", "shield"], "defensive", "melee", true))
	_group(w, them, "The holders")
	them[0].ai["formation"] = "shield_wall"
	Combat.engage(w, defs, s.axes[0], them[1])
	for f in them:
		Combat.engage(w, defs, f, s.lead)
	var t0 := w.time
	_rounds(w, 40)   # (0.91.1: four ways, the second axe goes round its partner to the holders)
	var went := _events(w, "went_in")
	var fb := _first_blows(w, s.axes, t0)
	print("  charged in at %s s (STANDOFF %d s); the axes' first blows %s" % [went.map(func(ev): return int(ev.t) - t0), Formations.STANDOFF, fb.values()])
	if went.size() != 2:
		return "both axes go in once nobody comes (%d)" % went.size()
	for ev in went:
		if int(ev.t) - t0 > Formations.STANDOFF + 40:
			return "the standoff should end within a few rounds of STANDOFF (%d s)" % (int(ev.t) - t0)
	for x in s.axes:
		if int(fb[x.id]) < 0:
			return "%s should reach the holders and strike" % x.name
	return _problems(w)


# --- 3. the wedge -------------------------------------------------------------------------------------------

func the_wedge_goes_in_together() -> String:
	var a := _wild(7903, 12)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var ours := []
	for i in 7:
		ours.append(_person(w, "Axe%d" % i, at + Vector2i(i - 3, (i % 2) * 2), ["axe"], "aggressive", "melee"))
	_group(w, ours, "The side")
	ours[0].ai["formation"] = "wedge"
	var them := []
	for i in 5:
		them.append(_person(w, "Raider%d" % i, at + Vector2i(i - 2, -11), ["club"], "defensive", "melee", true))
	_group(w, them, "The raiders")
	them[0].ai["formation"] = "shield_wall"
	for f in them:
		Combat.engage(w, defs, f, ours[0])
	Combat.engage(w, defs, ours[0], them[0])
	var t0 := w.time
	_rounds(w, 70)
	var fb := _first_blows(w, ours, t0)
	var ts: Array = fb.values().filter(func(x): return int(x) >= 0)
	ts.sort()
	var point := -1
	for ev in _events(w, "attacked"):
		if ours.any(func(e): return e.id == int(ev.who[0])):
			point = int(ev.who[0])
			break
	print("  first blows %s s (spread %s); %d of %d struck" % [ts, (int(ts[-1]) - int(ts[0])) if not ts.is_empty() else -1, ts.size(), ours.size()])
	if ts.size() < 5:
		return "the wedge's hard hitters should nearly all strike (%d of %d)" % [ts.size(), ours.size()]
	if int(ts[4]) - int(ts[0]) > 90:
		return "the first five blows should come within 90 s of each other (%s)" % [ts]
	return _problems(w)


# --- 4. Team's wait -----------------------------------------------------------------------------------------

## Check_team044's case: an Aggressive axe with a Defensive friend beside it, two foes holding six
## tiles off. Alone against a group with no formation, the axe waits for an ally (Team); in a shield
## wall (the friend leads them) the formation decides instead.
func _wait_case(form: String) -> int:
	var a := _wild(7904, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var axe = _person(w, "Ash", at, ["axe"], "aggressive", "melee")
	var d = _person(w, "Dale", at + Vector2i(0, 1), ["spear"], "defensive", "melee")
	var f1 = _person(w, "Fenn", at + Vector2i(6, 0), ["spear"], "defensive", "melee", true)
	var f2 = _person(w, "Garth", at + Vector2i(6, 1), ["spear"], "defensive", "melee", true)
	for e in [d, f2]:
		e.combat = {"next": w.time, "move": 0, "hold": true}
	if form != "":
		_group(w, [d, axe], "The side")
		d.ai["formation"] = form
	Combat.engage(w, defs, axe, f1)
	_rounds(w, 10)   # (in the wall: past the standoff, let go: then the Team's wait would have held them)
	if form != "" and _events(w, "went_in", axe.id).is_empty():
		return -1
	return _events(w, "held_back", axe.id).size()


func no_waiting_in_a_formation() -> String:
	var in_wall := _wait_case("shield_wall")
	var loose := _wait_case("")
	print("  held back: in a shield wall %d, with no formation %d" % [in_wall, loose])
	if in_wall < 0:
		return "in the wall, the standoff lets the axe go"
	if in_wall != 0:
		return "in a formation the Aggressive don't wait (%d held back)" % in_wall
	if loose == 0:
		return "with no formation, Aggressive still waits for an ally against a group"
	return ""


# --- 5. a palisade ------------------------------------------------------------------------------------------

func behind_a_palisade_the_flanks_hold() -> String:
	var a := _wild(7905, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	# a run of palisade two tiles in front of the side, the foe beyond it
	for dx in range(-6, 7):
		var st: Dictionary = w.add_structure(defs, "palisade", at + Vector2i(dx, -2), 0.0, false)
		st["inner"] = 1   # (its inside to the south, where the side stands: no place about to say so)
	w.index_structures(defs)
	var s := _wall(w, at)
	var them := []
	for i in 3:
		them.append(_person(w, "Holder%d" % i, at + Vector2i(i - 1, -8), ["bow"], "defensive", "ranged", true))
	for f in them:
		Combat.engage(w, defs, f, s.lead)
	_rounds(w, 12)
	var fm: Dictionary = s.lead.combat.get("fm", {})
	print("  the frame %s; charged in %d" % [fm, _events(w, "went_in").size()])
	if int(fm.get("w", 0)) != 1:
		return "the shield wall should stand at the palisade (%s)" % [fm]
	if not _events(w, "went_in").is_empty():
		return "behind a palisade the flanks hold"
	return _problems(w)


# --- 6. saved and loaded ---------------------------------------------------------------------------------

func a_saved_fight_goes_on_the_same() -> String:
	var a := _wild(7906, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall(w, at)
	for i in 3:
		var f = _person(w, "Raider%d" % i, at + Vector2i(i - 1, -10), ["club"], "aggressive", "melee", true)
		Combat.engage(w, defs, f, s.lead)
	var go := _rounds(w, 40, func(_i): return "go" if int(s.lead.combat.get("fm", {}).get("go", 0)) == 1 else "")
	if go != "go":
		return "the attack role should be let go (%s)" % [s.lead.combat.get("fm", {})]
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null:
		return str(d.error)
	var w2: World = d.world
	w2._defs = defs
	w2.checks = true
	if _json(w) != _json(w2):
		return "the save round-trips mid-fight"
	for wx in [w, w2]:
		Formations.forget()
		_rounds(wx, 20)
	if _json(w) != _json(w2):
		return "the loaded fight should go on exactly as the one that wasn't saved"
	return _problems(w2)
