extends SceneTree
## 0.67 "Bands": formations and the fully automatic fight (sim/systems/formations.gd, combat.gd,
## commands.gd, arena.gd), headless.
##  1. The data: six formations, Loose with no places; the places laid out as the designer drew
##     them (shield wall: holders at the front, the hard hitters on both flanks, casters behind,
##     archers at the back; flank attack; wedge; skirmish; ring).
##  2. A shield wall keeps its archers behind its front across the rounds (they started in front).
##  3. Skirmishers stand in front, and fall back behind the melee as the foe closes.
##  4. The player, not the leader, ends in their place with no input at all.
##  5. No walk or d-pad command is accepted from the player mid-fight (the AI's own are).
##  6. A fight from an old save (no `combat.form`) is fought exactly as Loose; the next fight chooses.
##  7. Formations.choose by the ground, who they have and nature.
##  8. The wedge's point drives at the other side's leader.
##  9. A fight in formation saved and loaded goes on byte for byte.
## 10. leader_of: a sally's leader, a group's, the village head.
## 11. The Arena: your side's formation from the setup, the band a band whose leader chooses; fought
##     to its end.
## 12. An old world (the newest phone save, --playtest) loads with no formation anywhere and goes on.
##   godot --headless --path game --script res://tools/check_form067.gd -- [--playtest /abs/world15.json] [--only name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")

const PLAIN := ["steady", "curious"]
const PAD := 200

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for kind in defs.ids("animals"):
		defs.get_def("animals", kind).get("livestock", {}).erase("feral")
	playtest = String(args.get("playtest", ""))
	var only: Array = []
	var raw := OS.get_cmdline_user_args()
	var i := raw.find("--only")
	if i >= 0:
		only = raw.slice(i + 1)
	var failed := 0
	for name in ["the_data_lays_them_out", "a_shield_wall_keeps_archers_behind", "skirmishers_fall_back",
			"the_player_takes_their_place_unasked", "no_walking_in_a_fight", "an_old_fight_is_loose",
			"leaders_choose_by_ground_and_nature", "the_wedge_drives_at_their_leader", "a_saved_fight_goes_on_the_same",
			"who_leads", "the_arena_has_formations", "an_old_world_goes_on", "the_armed_young_fight_by_stance"]:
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

func _peopled(p_seed: int) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _wild(p_seed: int, room := 9, people := false) -> Array:
	var w := Duel.world(defs, p_seed) if not people else _peopled(p_seed)
	Formations.forget()
	return [w, Duel.wild_tile(w, w.pc_entity().pos, 14, room)]


func _person(w: World, name: String, pos: Vector2i, kit: Array, intent: String, method: String, hostile := false):
	var e = Duel.person(w, defs, name, pos, kit, intent, method)
	e.ai["traits"] = PLAIN.duplicate()
	e.hostile = hostile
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


## A group led by the first of `people` (the side's leader for Formations.leader_of), of a kind
## whose members keep their homes (0.79: a trip's band kind; it was a company, which is gone).
func _company(w: World, people: Array):
	var g = Groups._new_group(w, defs, "trip", "The side", null)
	Groups._bind(w, defs, people[0], g, true)
	for e in people.slice(1):
		Groups._bind(w, defs, e, g, false)
	w._home_cache = {}
	Formations.forget()
	return g


func _band(w: World, people: Array):
	var g = Groups._new_group(w, defs, "trip", "The raiders", null)   # (a band would want a camp with a shelter: the checks)
	Groups._bind(w, defs, people[0], g, true)
	for e in people.slice(1):
		Groups._bind(w, defs, e, g, false)
	w._home_cache = {}
	Formations.forget()
	return g


## A round (10 s) at a time for `rounds`; `each` after every round (return a word to stop).
func _rounds(w: World, rounds: int, each := Callable()) -> String:
	for i in rounds:
		Sim.run(w, defs, int(defs.config.combat.round_seconds))
		_fed(w)
		if each.is_valid():
			var s: String = each.call(i)
			if s != "":
				return s
	return ""


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _raiders(w: World, at: Vector2i, n: int, kit := ["club"]) -> Array:
	var out := []
	for i in n:
		var r = _person(w, "Raider%d" % i, at + Vector2i(i - n / 2, 0), kit, "aggressive", "melee", true)
		_tough(r)
		out.append(r)
	return out


func _alive_foe_near(list: Array, p: Vector2i, within: int) -> bool:
	for x in list:
		if x.alive and x.pos != null and Combat.dist(x.pos, p) <= within:
			return true
	return false


# --- 1. the data -----------------------------------------------------------------------------------

func the_data_lays_them_out() -> String:
	for id in ["loose", "shield_wall", "flank", "wedge", "skirmish", "ring"]:
		if not defs.has("formations", id):
			return "no formation %s" % id
	if defs.ids("formations").size() != 6:
		return "six formations (%s)" % [defs.ids("formations")]
	if not defs.get_def("formations", "loose").places.is_empty():
		return "Loose is no formation: no places"
	var roles := ["guard", "guard", "guard", "attack", "attack", "caster", "ranged", "ranged", "weak"]
	var sw: Array = Formations.local_places(defs.get_def("formations", "shield_wall"), roles).at
	print("  shield wall: %s" % [sw])
	for i in 3:
		if sw[i].x != 0 or absi(sw[i].y) > 1:
			return "shield wall: the holders side by side at the front (%s)" % [sw]
	if not (sw[3].x == 0 and sw[4].x == 0 and absi(sw[3].y) >= 2 and absi(sw[4].y) >= 2 and signi(sw[3].y) != signi(sw[4].y)):
		return "shield wall: the hard hitters split on the two flanks (%s, %s)" % [sw[3], sw[4]]
	if sw[5].x != -1 or sw[6].x != -2 or sw[7].x != -2 or sw[8].x >= -2:
		return "shield wall: casters behind, archers at the back, the weak behind them (%s)" % [sw]
	var fl: Array = Formations.local_places(defs.get_def("formations", "flank"), roles).at
	print("  flank attack: %s" % [fl])
	if not (fl[3].y > 1 and fl[4].y > 1 and fl[5].y > 1):
		return "flank attack: all the hard hitters and the casters on one flank (%s)" % [fl]
	if fl[6].x >= 0 or fl[7].x >= 0 or absi(fl[6].y) > 1:
		return "flank attack: archers behind the holders (%s)" % [fl]
	var wd: Array = Formations.local_places(defs.get_def("formations", "wedge"), ["attack", "attack", "attack", "guard", "ranged"]).at
	print("  wedge: %s" % [wd])
	if wd[0] != Vector2i(0, 0) or wd[1].x != -1 or wd[2].x != -1 or signi(wd[1].y) == signi(wd[2].y) or wd[4].x > -3:
		return "wedge: a point, two arms behind it, the rest after (%s)" % [wd]
	var sk: Dictionary = Formations.local_places(defs.get_def("formations", "skirmish"), ["ranged", "ranged", "guard", "guard"])
	print("  skirmish: %s, falling back to %s" % [sk.at, sk.falls])
	if sk.at[0].x != 1 or sk.at[1].x != 1 or not sk.falls.has(0) or int(sk.falls[0].x) >= 0:
		return "skirmish: archers in front, a place behind the melee to fall back to (%s %s)" % [sk.at, sk.falls]
	var rg: Array = Formations.local_places(defs.get_def("formations", "ring"), ["guard", "guard", "guard", "attack", "attack", "caster", "weak", "ranged"]).at
	print("  ring: %s" % [rg])
	var mid: Vector2i = rg[5]
	for i in 5:
		if maxi(absi(rg[i].x - mid.x), absi(rg[i].y - mid.y)) < 2:
			return "ring: melee round the outside (%s)" % [rg]
	for i in [6, 7]:
		if maxi(absi(rg[i].x - mid.x), absi(rg[i].y - mid.y)) > 1:
			return "ring: the weak and the archers inside (%s)" % [rg]
	return ""


# --- 2. the shield wall ---------------------------------------------------------------------------

## Three spearmen (the leader in the middle), two archers two tiles in front of them, three raiders
## ten tiles to the north. The archers go back behind the wall and stay there.
func _wall_side(w: World, at: Vector2i, form: String) -> Array:
	var lead = _person(w, "Leader", at, ["spear", "shield"], "defensive", "melee")
	var g1 = _person(w, "Guard1", at + Vector2i(-1, 0), ["spear", "shield"], "defensive", "melee")
	var g2 = _person(w, "Guard2", at + Vector2i(1, 0), ["spear", "shield"], "defensive", "melee")
	var a1 = _person(w, "Archer1", at + Vector2i(0, -2), ["bow"], "defensive", "ranged")
	var a2 = _person(w, "Archer2", at + Vector2i(1, -2), ["bow"], "defensive", "ranged")
	for e in [lead, g1, g2, a1, a2]:
		_tough(e)
	_company(w, [lead, g1, g2, a1, a2])
	if form != "":
		lead.ai["formation"] = form
	return [[lead, g1, g2], [a1, a2]]


func a_shield_wall_keeps_archers_behind() -> String:
	var a := _wild(6701)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall_side(w, at, "shield_wall")
	var guards: Array = s[0]
	var archers: Array = s[1]
	var foes := _raiders(w, at + Vector2i(0, -10), 3)
	for f in foes:
		Combat.engage(w, defs, f, guards[0])
	var st := {"settled": -1}
	var shots := 0
	var t0 := w.events.size()
	var bad := _rounds(w, 60, func(i):
		var front := 1 << 30
		for g in guards:
			if g.alive:
				front = mini(front, g.pos.y)
		var behind := true
		for x in archers:
			if x.alive and x.pos.y <= front:
				behind = false
		if st.settled < 0 and behind:
			st.settled = i
		elif st.settled >= 0 and not behind and not archers.any(func(x): return Combat.pressed(w, x)):
			return "round %d: an archer stood level with or ahead of the wall (archers %s, wall at y %d)" % [i, archers.map(func(x): return x.pos), front]
		return "")
	for k in range(t0, w.events.size()):
		var ev = w.events[k]
		if ev.kind == "attacked" and archers.any(func(x): return x.id == int(ev.who[0])):
			shots += 1
	print("  the archers behind the wall from round %d; %d shots loosed; at the end archers %s, guards %s" % [st.settled, shots, archers.map(func(x): return x.pos), guards.map(func(x): return x.pos)])
	if bad != "":
		return bad
	if st.settled < 0 or st.settled > 20:
		return "the archers should be behind the wall within twenty rounds (round %d)" % st.settled
	if shots == 0:
		return "from behind the wall the archers still shoot"
	# Loose (the same, no formation): the archers stay out in front where they stood
	var b := _wild(6701)
	var w2: World = b[0]
	var s2 := _wall_side(w2, b[1], "loose")
	for f in _raiders(w2, b[1] + Vector2i(0, -10), 3):
		Combat.engage(w2, defs, f, s2[0][0])
	_rounds(w2, 8)
	print("  Loose, after eight rounds: archers %s, guards %s" % [s2[1].map(func(x): return x.pos), s2[0].map(func(x): return x.pos)])
	return _problems(w)


# --- 3. skirmish ------------------------------------------------------------------------------------

func skirmishers_fall_back() -> String:
	var a := _wild(6702)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var lead = _person(w, "Leader", at, ["spear", "shield"], "defensive", "melee")
	var g1 = _person(w, "Guard", at + Vector2i(1, 0), ["spear", "shield"], "defensive", "melee")
	var a1 = _person(w, "Archer1", at + Vector2i(0, 2), ["bow"], "defensive", "ranged")
	var a2 = _person(w, "Archer2", at + Vector2i(1, 2), ["bow"], "defensive", "ranged")
	for e in [lead, g1, a1, a2]:
		_tough(e)
	_company(w, [lead, g1, a1, a2])
	lead.ai["formation"] = "skirmish"
	var foes := _raiders(w, at + Vector2i(0, -11), 2)
	for f in foes:
		Combat.engage(w, defs, f, lead)
	var st := {"in_front": -1, "close_at": -1, "fell_back": -1, "depth_when_close": {}}
	var archers := [a1, a2]
	_rounds(w, 50, func(i):
		var front: int = mini(lead.pos.y, g1.pos.y)
		if st.in_front < 0 and archers.all(func(x): return x.pos.y < front):
			st.in_front = i
		if st.close_at < 0 and archers.any(func(x): return _alive_foe_near(foes, x.pos, 3)):
			st.close_at = i
			for x in archers:
				st.depth_when_close[x.id] = x.pos.y
		if st.close_at >= 0 and st.fell_back < 0 and archers.all(func(x): return x.pos.y > front):
			st.fell_back = i
		return "done" if st.fell_back >= 0 and i > st.fell_back + 2 else "")
	print("  in front from round %d; the foe within 3 at round %d (archers at y %s, wall at y %d); behind the melee at round %d: archers %s" % [
			st.in_front, st.close_at, st.depth_when_close.values(), mini(lead.pos.y, g1.pos.y), st.fell_back, archers.map(func(x): return x.pos)])
	if st.in_front < 0 or (st.close_at >= 0 and st.in_front > st.close_at):
		return "skirmishers should stand out in front before the foe comes close (in front %d, close %d)" % [st.in_front, st.close_at]
	if st.close_at < 0:
		return "the foe never came close"
	if st.fell_back < 0 or st.fell_back > st.close_at + 10:
		return "skirmishers should fall back behind the melee as the foe closes (close %d, back %d)" % [st.close_at, st.fell_back]
	return _problems(w)


# --- 4. the player in their place --------------------------------------------------------------------

## The homestead's household out in the wild: Hale heads it (a shield wall), Tamsin beside him, the
## player with a bow two tiles in front of them; raiders to the north.
func _household(p_seed: int, form := "shield_wall") -> Array:
	var a := _wild(p_seed, 9, true)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates: Array = Places.members(w, home).filter(func(m): return m != pc and m.kind == "person")
	mates.sort_custom(func(x, y): return x.id < y.id)
	var lead = mates[0]
	var other = mates[1]
	Trouble.place_entity(w, home).ai["head"] = lead.id
	lead.pos = at
	other.pos = at + Vector2i(1, 0)
	pc.pos = at + Vector2i(0, -2)
	for e in [lead, other]:
		for it in ["spear", "shield"]:
			Inventory.add(e.inventory, it, 1)
			w.ledger_change(it, 1)
		e.stance = {"intent": "defensive", "method": "melee"}
		e.ai["traits"] = PLAIN.duplicate()
		e.action = null
	Inventory.add(pc.inventory, "bow", 1)
	w.ledger_change("bow", 1)
	pc.stance = {"intent": "defensive", "method": "ranged"}
	pc.action = null
	for e in [lead, other, pc]:
		_tough(e)
	if form != "":
		lead.ai["formation"] = form
	Formations.forget()
	var foes := _raiders(w, at + Vector2i(0, -10), 2)
	for f in foes:
		Combat.engage(w, defs, f, lead)
	return [w, pc, lead, other, foes]


func the_player_takes_their_place_unasked() -> String:
	var h := _household(6704)
	var w: World = h[0]
	var pc = h[1]
	var lead = h[2]
	if Formations.leader_of(w, defs, pc) != lead:
		return "the player's side is led by the head of their home (%s)" % [Formations.leader_of(w, defs, pc)]
	var start: Vector2i = pc.pos
	var st := {"reached": -1, "place": Vector2i(-1, -1)}
	var bad := _rounds(w, 40, func(i):
		if pc.action != null:
			return "round %d: the player was given something to do by hand (%s)" % [i, pc.action]
		st.place = Formations.place_of(w, defs, pc)
		if st.reached < 0 and st.place.x >= 0 and pc.pos == st.place:
			st.reached = i
		return "")
	print("  the player from %s: in combat %s, their place %s, reached at round %d, now %s; the leader %s" % [start, not pc.combat.is_empty(), st.place, st.reached, pc.pos, lead.pos])
	if bad != "":
		return bad
	if st.reached < 0:
		return "the player should be moved into their place in the formation with no input (at %s, place %s)" % [pc.pos, st.place]
	if pc.pos.y <= lead.pos.y:
		return "the player's place (an archer's) is behind the wall"
	return _problems(w)


# --- 5. no walking in a fight -------------------------------------------------------------------------

func no_walking_in_a_fight() -> String:
	var h := _household(6705)
	var w: World = h[0]
	var pc = h[1]
	_rounds(w, 8)
	if pc.combat.is_empty():
		return "the player should be in their side's fight"
	for cmd in [{"type": "walk_dir", "dx": 1, "dy": 0}, {"type": "walk_dir", "dx": 0, "dy": 1},
			{"type": "walk_to", "x": pc.pos.x + 4, "y": pc.pos.y}, {"type": "board"}, {"type": "leave_raft"}]:
		var why := Commands.apply(w, defs, cmd)
		if why != Commands.IN_A_FIGHT:
			return "%s mid-fight should be refused (%s)" % [cmd.type, why]
		if pc.action != null:
			return "%s mid-fight left an action (%s)" % [cmd.type, pc.action]
	# the AI's own walks are its own (a follower's, out of a fight; never refused for being by hand)
	var mate = h[3]
	if Commands.apply(w, defs, {"type": "walk_to", "x": mate.pos.x + 2, "y": mate.pos.y, "who": mate.id, "ai": true}) == Commands.IN_A_FIGHT:
		return "an AI walk isn't a hand's"
	mate.action = null
	# out of the fight, the pad walks again
	for f in h[4]:
		f.alive = false
		f.pos = null
	_rounds(w, 3)
	if not pc.combat.is_empty():
		return "the fight should be over (%s)" % [pc.combat]
	var why := Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	if why == Commands.IN_A_FIGHT:
		return "out of a fight the pad walks"
	return ""


# --- 6. an old save's fight --------------------------------------------------------------------------

## The shield wall's fight, with the leader's formation as an old save has it (nothing: the fight
## begun before formations, no `combat.form`) or set to Loose by hand.
func _old_or_loose(loose: bool) -> Array:
	var a := _wild(6706)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall_side(w, at, "loose" if loose else "")
	var foes := _raiders(w, at + Vector2i(0, -10), 3)
	for f in foes:
		Combat.engage(w, defs, f, s[0][0])
	Sim.run(w, defs, 10)
	var lead = s[0][0]
	if not loose:
		lead.combat.erase("form")   # as a save from before has it
		lead.combat.erase("fm")
	Formations.forget()
	return [w, lead, s, foes]


func _trace(w: World) -> String:
	var bits := PackedStringArray()
	for ev in w.events:
		if ev.kind in ["attacked", "engaged", "killed", "fled", "morale_broke", "fight_over", "covered", "held_back", "gave_ground"]:
			bits.append("%s %d %s" % [ev.kind, int(ev.t), str(ev.who)])
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.pos != null:
			bits.append("%d@%s hp%d" % [e.id, e.pos, e.hp])
	return "\n".join(bits)


func an_old_fight_is_loose() -> String:
	var o := _old_or_loose(false)
	var l := _old_or_loose(true)
	var wo: World = o[0]
	var wl: World = l[0]
	for pair in [[wo, o[1]], [wl, l[1]]]:
		if not Formations.layout(pair[0], defs, pair[1]).is_empty():
			return "no formation in force: an old fight and a Loose one have no layout"
	_rounds(wo, 40)
	_rounds(wl, 40)
	if _trace(wo) != _trace(wl):
		return "a fight from an old save should go exactly as Loose"
	print("  40 rounds: the old save's fight and the Loose one the same (%d events)" % wo.events.size())
	# the fight over, the next one is chosen for
	var lead = o[1]
	for id in wo.entity_ids():
		var e = wo.entities[id]
		if e.kind == "person" and e.hostile:
			e.alive = false
			e.pos = null
	_rounds(wo, 4)
	if not lead.combat.is_empty():
		return "the old fight should be over (%s)" % [lead.combat]
	var at: Vector2i = lead.pos
	var more := _raiders(wo, at + Vector2i(0, -9), 2)
	Combat.engage(wo, defs, more[0], lead)
	var chosen := String(lead.combat.get("form", ""))
	print("  the next fight: the leader chose %s" % chosen)
	if chosen == "":
		return "an NPC leader with no formation of their own chooses one as a fight begins"
	return _problems(wo)


# --- 7. choosing ---------------------------------------------------------------------------------------

func _choice(p_seed: int, kits: Array, traits := PLAIN, wall := false, n_foes := 2) -> String:
	var a := _wild(p_seed, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	if wall:
		var s := w.add_structure(defs, "palisade", at + Vector2i(-1, -2))
		s["inner"] = 1
		w.index_structures(defs)
	var people := []
	for i in kits.size():
		var k: Array = kits[i]
		people.append(_person(w, "P%d" % i, at + Vector2i(i % 4, i / 4), k[0], String(k[1]), String(k[2])))
	people[0].ai["traits"] = traits.duplicate()
	_company(w, people)
	var foes := _raiders(w, at + Vector2i(0, -7), n_foes)
	return Formations.choose(w, defs, people[0], foes)


func leaders_choose_by_ground_and_nature() -> String:
	var G := [["spear", "shield"], "defensive", "melee"]
	var A := [["axe"], "aggressive", "melee"]
	var R := [["bow"], "defensive", "ranged"]
	var cases := [
		["two are no formation", _choice(6707, [G, G]), "loose"],
		["holders: a shield wall", _choice(6707, [G, G, G]), "shield_wall"],
		["many archers: skirmish", _choice(6707, [R, R, G, R]), "skirmish"],
		["a bold leader with hard hitters: a wedge", _choice(6707, [A, A, A, G], ["bold", "curious"]), "wedge"],
		["hard hitters and holders: a flank attack", _choice(6707, [A, A, G, G]), "flank"],
		["a palisade before them: a shield wall behind it", _choice(6707, [A, A, A, G], ["bold", "curious"], true), "shield_wall"],
		["a timid leader with hard hitters: a shield wall all the same", _choice(6707, [A, A, G, G], ["timid", "steady"]), "shield_wall"],
	]
	# the ring: the weak to keep (children) inside
	var a := _wild(6708, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var people := []
	for i in 6:
		var k: Array = G if i < 4 else [[], "defensive", "melee"]
		var e = _person(w, "P%d" % i, at + Vector2i(i % 3, i / 3), k[0], String(k[1]), String(k[2]))
		if i >= 4:
			e.born = w.time - 8 * Clock.year_seconds(defs.config.calendar)   # children
		people.append(e)
	people[0].ai["traits"] = ["caring", "steady"]
	_company(w, people)
	cases.append(["a caring leader with children to keep: a ring", Formations.choose(w, defs, people[0], _raiders(w, at + Vector2i(0, -7), 2)), "ring"])
	for c in cases:
		print("  %s: %s" % [c[0], c[1]])
		if String(c[1]) != String(c[2]):
			return "%s (chose %s)" % [c[0], c[1]]
	return ""


# a fresh world's player is 17: under the age to be called out, but armed and in the fight they
# take their stance's place; an unarmed child stays one of the weak
func the_armed_young_fight_by_stance() -> String:
	var a := _wild(6713, 9)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var yr := Clock.year_seconds(defs.config.calendar)
	var youth = _person(w, "Youth", at, ["spear"], "defensive", "melee")
	youth.born = w.time - 17 * yr
	var hitter = _person(w, "Hitter", at + Vector2i(1, 0), ["axe"], "aggressive", "melee")
	hitter.born = w.time - 16 * yr
	var child = _person(w, "Child", at + Vector2i(2, 0), [], "defensive", "melee")
	child.born = w.time - 9 * yr
	var got := [Formations.role(w, defs, youth), Formations.role(w, defs, hitter), Formations.role(w, defs, child)]
	print("  17 with a spear %s, 16 with an axe %s, 9 unarmed %s" % got)
	return "" if got == ["guard", "attack", "weak"] else "roles %s, wanted [guard, attack, weak]" % [got]


# --- 8. the wedge ---------------------------------------------------------------------------------------

func the_wedge_drives_at_their_leader() -> String:
	var a := _wild(6709, 10)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var ours := []
	for i in 4:
		var e = _person(w, "Axe%d" % i, at + Vector2i(i - 1, 0), ["axe"], "aggressive", "melee")
		_tough(e)
		ours.append(e)
	ours[0].ai["traits"] = ["bold", "steady"]
	_company(w, ours)
	ours[0].ai["formation"] = "wedge"
	# the band: two in front, their leader at the back, off to one side
	var them := []
	var their_lead = _person(w, "Chief", at + Vector2i(4, -11), ["club"], "defensive", "melee", true)
	_tough(their_lead)
	them.append(their_lead)
	for i in 2:
		var r = _person(w, "Raider%d" % i, at + Vector2i(-2 + i, -8), ["club"], "defensive", "melee", true)
		_tough(r)
		them.append(r)
	_band(w, them)
	if Formations.leader_of(w, defs, them[1]) != their_lead:
		return "the band's leader leads it"
	Combat.engage(w, defs, ours[1], them[1])
	var st := {"point_id": -1, "first_target": -1}
	_rounds(w, 30, func(i):
		var lay := Formations.layout(w, defs, ours[0])
		if st.point_id < 0 and not lay.is_empty():
			st.point_id = int(lay.point)
		var p = w.entities.get(st.point_id)
		# 0.79: the wedge goes in as one, the point in its place until the side is let go (`went`):
		# then it drives at their leader (what it struck in reach on the way doesn't count)
		if p != null and st.first_target < 0 and p.combat.has("target") and p.combat.has("went"):
			st.first_target = int(p.combat.target)
		return "")
	var p = w.entities.get(st.point_id)
	print("  the point: %s, going for %s (their leader %s, %d)" % [p.name if p != null else "-", w.entities[st.first_target].name if st.first_target >= 0 else "-", their_lead.name, their_lead.id])
	if p == null:
		return "a wedge has a point"
	if st.first_target != their_lead.id:
		return "the wedge's point should drive at the other side's leader"
	return _problems(w)


# --- 9. saved and loaded ----------------------------------------------------------------------------------

func a_saved_fight_goes_on_the_same() -> String:
	var a := _wild(6710)
	var w: World = a[0]
	var at: Vector2i = a[1]
	var s := _wall_side(w, at, "shield_wall")
	for f in _raiders(w, at + Vector2i(0, -10), 3):
		Combat.engage(w, defs, f, s[0][0])
	_rounds(w, 7)
	var lead = s[0][0]
	if not lead.combat.has("fm"):
		return "the frame is kept on the leader's fight (%s)" % [lead.combat]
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
		_rounds(wx, 30)
	if _json(w) != _json(w2):
		return "the loaded fight should go on exactly as the one that wasn't saved"
	return _problems(w2)


# --- 10. who leads -----------------------------------------------------------------------------------------

func who_leads() -> String:
	var w := _peopled(6711)
	Formations.forget()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var head = Trouble.decider(w, defs, home)
	var mates: Array = Places.members(w, home).filter(func(m): return m != pc)
	if mates.is_empty():
		return "a household"
	if Formations.leader_of(w, defs, mates[0]) != head:
		return "a villager's leader is the village head (%s, %s)" % [Formations.leader_of(w, defs, mates[0]), head]
	var at := Duel.wild_tile(w, pc.pos)
	var r = _person(w, "R0", at, ["club"], "aggressive", "melee", true)
	var r2 = _person(w, "R1", at + Vector2i(1, 0), ["club"], "aggressive", "melee", true)
	_band(w, [r2, r])
	if Formations.leader_of(w, defs, r) != r2:
		return "a band member's leader is the band's"
	var s := Sally.start(w, defs, mates[0], {"k": "test", "x": at.x, "y": at.y}, [pc])
	Formations.forget()
	if Formations.leader_of(w, defs, pc) != mates[0] or Formations.leader_of(w, defs, mates[0]) != mates[0]:
		return "those led out follow the sally's leader (%s; %s)" % [s, Formations.leader_of(w, defs, pc)]
	var lone = _person(w, "Lone", at + Vector2i(3, 3), [], "defensive", "melee")
	if Formations.leader_of(w, defs, lone) != null:
		return "a wanderer has no leader"
	if not Formations.leads(w, defs, mates[0]) or Formations.leads(w, defs, lone):
		return "leads: whoever is followed"
	return ""


# --- 11. the Arena ------------------------------------------------------------------------------------------

func the_arena_has_formations() -> String:
	var real := _peopled(6712)
	Formations.forget()
	var pc := real.pc_entity()
	for m in Places.members(real, Places.home_id(real, pc)):
		for it in ["spear"]:
			Inventory.add(m.inventory, it, 1)
			real.ledger_change(it, 1)
	var before := _json(real)
	for setup in [{"ground": "field", "foe": "band", "formation": "shield_wall"}, {"ground": "palisade", "foe": "caster", "formation": "skirmish"},
			{"ground": "field", "foe": "mirror", "formation": "wedge"}]:
		setup["side"] = Arena.default_side(real, defs)
		setup["bout"] = 3
		var w := Arena.build(real, defs, setup)
		w._defs = defs
		Formations.forget()
		var apc = w.pc_entity()
		if String(apc.ai.get("formation", "")) != String(setup.formation):
			return "the player's side takes the formation chosen (%s)" % [apc.ai]
		if Formations.leader_of(w, defs, apc) != apc:
			return "the player leads their side in the Arena"
		var foes: Array = w.arena.sides.foe.map(func(id): return w.entities[id])
		var their = Formations.leader_of(w, defs, foes[0])
		if their == null:
			return "%s: the opponents have a leader" % setup.foe
		var why := ""
		var form := ""
		for i in 45 * 6:
			Sim.run(w, defs, 10)
			if form == "" and their.alive:
				form = Formations.formation_of(w, defs, their)
			why = Arena.over(w, defs)
			if why != "":
				break
		var sm := Arena.summary(w, defs)
		print("  %s on %s in %s: their leader %s chose %s; %s, winner '%s'" % [setup.foe, setup.ground, setup.formation, their.name, form, why, sm.winner])
		if form == "":
			return "%s: their leader should choose a formation (Formations.choose)" % setup.foe
		if why == "":
			return "%s: the bout never ended" % setup.foe
	if _json(real) != before:
		return "the real world is untouched by the Arena"
	return ""


# --- 12. an old world --------------------------------------------------------------------------------------

func an_old_world_goes_on() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var stripped = defs
	defs = Defs.new()   # (the data as it ships: the other scenarios run without feral herds)
	defs.load_dir("res://data")
	var msg := _old_world()
	defs = stripped
	return msg


func _old_world() -> String:
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "can't read " + playtest
	var w: World = r.world
	w._defs = defs
	Formations.forget()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.ai.has("formation") or (e.combat is Dictionary and e.combat.has("form")):
			return "an old world has no formation anywhere (%s)" % e.name
	var pc := w.pc_entity()
	var fol: Array = Formations.follows(w, defs, pc)
	print("  %s, day %d: the player leads %s; follows %s in %s" % [playtest.get_file(), w.time / 86400, Formations.leads(w, defs, pc),
			fol[0].name if fol[0] != null else "nobody", fol[1]])
	var had := Array(Invariants.check(w, defs))   # (what the world brought with it is not this release's)
	if not had.is_empty():
		print("  the world as it came: %s" % [had])
	var j := _json(w)
	var d := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if d.world == null or _json(d.world) != j:
		return "the old world round-trips"
	for i in 60:
		Sim.run(w, defs, 60)
		for n in defs.ids("needs"):
			pc.needs[n] = maxf(float(pc.needs[n]), 40.0)
	var forms := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.ai.has("formation"):
			return "nobody sets a formation on their own (%s)" % e.name
		if e.combat is Dictionary and e.combat.has("form"):
			forms += 1
	print("  an hour on: %d leaders in a fight with a formation chosen" % forms)
	var now := Array(Invariants.check(w, defs)).filter(func(p): return not had.has(p))
	return "" if now.is_empty() else str(now)
