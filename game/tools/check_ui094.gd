extends SceneTree
## 0.94 (the designer's notes and answers of 2026-12-18), the sim's side:
##  - map flags are the character's who placed them: a new character sees none of the last one's (kept,
##    unseen), places their own, can't take the old ones away; a flag from before is claimed by who was
##    the player when it was placed; flags save and load with their owner;
##  - saplings and berry cuttings are taken only in spring (the player's Work.check and villagers, one
##    datum): out of season a villager doesn't set out to plant without one carried, and away, none is
##    had from the land;
##  - a shrine raised to a temple is centred on the old spot (an odd tile left), else the next fit over
##    it, else the nearest clear fit; anything else keeps its top-left;
##  - drinking at a well says the well;
##  - with no food at all, the away card says there's none;
##  - feeding a fire from a store of home beside you (the hut's own storage): Fire.store_for finds it,
##    the command draws from it when the pack has none;
##  - (2026-12-19) a temple is 3x3, centred on its shrine; an old 2x2 one grows in place on load (up and
##    left first), a raising begun before is laid out afresh;
##  - a new character's book of villages and rumoured sites start fresh (the old kept aside, the almanac
##    the family's); an old world's book keeps only what was learned since the change; a land left by
##    another has theirs set aside on arrival;
##  - planting saplings and cuttings is spring-only;
##  - a browser: the day's roll near the player sends a real rabbit or deer at dawn or at dusk (a hash
##    of the planting and the day picks which, no draw), awake for it; beside the planting long enough
##    it eats it, walked up on it bolts and the planting is spared; far off, as before;
##  - (2026-12-19, later) a temple costs half again (45 stone, 15 poles, 9 thatch, 60 hours); a raising
##    under way from a save before keeps what was delivered and wants only the rest; one standing stands;
##  - the designer's world (`--playtest <world.json>`, its maps/ beside it): Beathag's flags before and
##    after, and the other land's; her book of villages and the temples grown.
## tests/test_ui094.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_ui094.gd [-- <name> ...] [--playtest <world>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Work := preload("res://sim/systems/work.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Building := preload("res://sim/systems/building.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Fire := preload("res://sim/systems/fire.gd")
const EventText := preload("res://view/event_text.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const Known := preload("res://sim/systems/known.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Wildlife := preload("res://sim/systems/wildlife.gd")
const Animals := preload("res://sim/systems/animals.gd")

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
	for name in ["flags_are_the_placers", "old_flags_claimed", "flags_save_and_load", "saplings_only_in_spring",
			"villagers_wait_for_spring", "a_temple_centred_on_its_shrine", "a_blocked_temple_fits_nearby", "others_keep_their_corner",
			"a_well_is_a_well", "no_food_is_none", "fire_fed_from_the_hut_store",
			"old_temples_grow", "a_new_character_s_own_book", "an_old_book_made_theirs", "a_land_left_by_another",
			"planting_only_in_spring", "a_browser_comes_and_eats", "a_browser_chased_off", "far_off_it_goes_as_before",
			"a_temple_costs_half_again", "a_temple_under_way_keeps_its_load", "browsers_at_dawn_or_dusk", "a_dusk_browser_keeps_awake",
			"the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7, season := 1) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (season * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # (1: a summer morning)
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _set_season(w: World, season: int) -> void:
	w.time = (season * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take_all(w: World, stacks: Array, item: String) -> void:
	var c := Inventory.count(stacks, item)
	if c > 0:
		Inventory.take(stacks, item, c)
		w.ledger_change(item, -c)


func _someone_else(w: World):
	var pc = w.pc_entity()
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != pc.id and o.alive and o.kind == "person":
			return o
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id:
			return e
	return null


## A clear square of `size` tiles, walkable, nothing built or planned on it or a tile round it, near home.
func _clear_square(w: World, size: int) -> Vector2i:
	var a := Places.area(w, Places.home_id(w, w.pc_entity()))
	var c := a.get_center()
	for r in range(4, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := c + Vector2i(dx, dy)
				var ok := true
				for y in range(p.y - 1, p.y + size + 1):
					for x in range(p.x - 1, p.x + size + 1):
						var q := Vector2i(x, y)
						if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or Building.plan_at(w, defs, q) != null:
							ok = false
							break
					if not ok:
						break
				if ok:
					return p
	return Vector2i(-1, -1)


# --- flags ----------------------------------------------------------------------------------------

func flags_are_the_placers() -> String:
	var w := _world()
	var a = w.pc_entity()
	if _go(w, {"type": "flag", "x": 10, "y": 12, "note": "Left raft here"}) != "":
		return "the first character's flag refused"
	var old_id: int = int(Flags.all(w)[0].id)
	if int(Flags.all(w)[0].get("by", -1)) != a.id:
		return "the flag isn't marked as theirs (%s)" % [Flags.all(w)[0]]
	var b = _someone_else(w)
	w.time += Clock.HOUR
	w.pc = b.id
	w.record("new_character", [b.id, a.id], {"old_alive": false}, true)
	if not Flags.all(w).is_empty():
		return "the new character sees the last one's flags: %s" % [Flags.all(w)]
	if Flags.kept(w).size() != 1:
		return "the old flag wasn't kept (%s)" % [Flags.kept(w)]
	if _go(w, {"type": "unflag", "id": old_id}) == "":
		return "the new character took the old one's flag away"
	if _go(w, {"type": "flag", "x": 20, "y": 22, "note": "Ford"}) != "":
		return "the new character's own flag refused"
	var mine: Array = Flags.all(w)
	if mine.size() != 1 or String(mine[0].note) != "Ford" or int(mine[0].id) == old_id:
		return "the new character's flags: %s" % [mine]
	if Flags.kept(w).size() != 2:
		return "kept: %s" % [Flags.kept(w)]
	if _go(w, {"type": "unflag", "id": int(mine[0].id)}) != "" or not Flags.all(w).is_empty() or Flags.kept(w).size() != 1:
		return "taking their own away: %s" % [Flags.kept(w)]
	w.pc = a.id   # (the first character's, were they the player again: theirs)
	if Flags.all(w).size() != 1:
		return "the first character's flag lost"
	print("  (a new character: 0 of the last one's flags seen, the old one kept; their own placed and removed)")
	return ""


func old_flags_claimed() -> String:
	var w := _world()
	var a = w.pc_entity()
	var b = _someone_else(w)
	var h = w.entities[w.homestead]
	h.ai["flags"] = [{"id": 1, "note": "Raft", "t": w.time - Clock.DAY, "x": 5, "y": 5}, {"id": 2, "note": "Wolves", "t": w.time + Clock.DAY, "x": 6, "y": 6}]
	w.record("new_character", [b.id, a.id], {"old_alive": false}, true)
	w.pc = b.id
	var n := Flags.claim(w)
	if n != 2:
		return "claimed %d" % n
	var by := Flags.kept(w).map(func(f): return int(f.by))
	if by != [a.id, b.id]:
		return "owners %s (wanted %s)" % [by, [a.id, b.id]]
	if Flags.all(w).size() != 1 or String(Flags.all(w)[0].note) != "Wolves":
		return "seen %s" % [Flags.all(w)]
	if Flags.claim(w) != 0:
		return "claimed twice"
	return ""


func flags_save_and_load() -> String:
	var w := _world()
	_go(w, {"type": "flag", "x": 10, "y": 12, "note": "Berries"})
	var b = _someone_else(w)
	var a_id: int = w.pc
	w.pc = b.id
	w.record("new_character", [b.id, a_id], {}, true)
	_go(w, {"type": "flag", "x": 11, "y": 12, "note": "Mine"})
	var w2 := _reload(w)
	if w2 == null:
		return "didn't load"
	if str(Flags.kept(w2)) != str(Flags.kept(w)) or Flags.all(w2).size() != 1 or String(Flags.all(w2)[0].note) != "Mine":
		return "after loading: %s / %s" % [Flags.kept(w2), Flags.all(w2)]
	var j1 := _json(w2)   # (a fresh world's first load adds its one-offs, the nature marks: a loaded one is the same on the next)
	var j2 := _json(_reload(w2))
	if j1 != j2:
		var k := 0
		while k < mini(j1.length(), j2.length()) and j1[k] == j2[k]:
			k += 1
		return "the save's text changed on a round trip at %d: %s // %s" % [k, j1.substr(maxi(0, k - 200), 300), j2.substr(maxi(0, k - 200), 300)]
	return ""


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)   # (through the save's own text, as check_watch067)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


# --- saplings -------------------------------------------------------------------------------------

func saplings_only_in_spring() -> String:
	var bits := []
	for pid in ["take_sapling", "take_cuttings"]:
		var req: Dictionary = defs.get_def("processes", pid).requires
		if Array(req.get("season", [])) != ["spring"]:
			return "%s seasons %s" % [pid, req.get("season", [])]
	var w := _world()
	var pc = w.pc_entity()
	for s in [0, 1, 2, 3]:
		_set_season(w, s)
		var name := Clock.season(w.time, defs.config.calendar)
		var why: String = Work.check(w, defs, pc, "take_sapling").why
		var said_season := why.begins_with("Only in")
		if (name == "spring") == said_season:
			return "%s: %s" % [name, why]
		if Saplings.take_in_season(w, defs, "sapling") != (name == "spring") or Saplings.take_in_season(w, defs, "berry_cutting") != (name == "spring"):
			return "%s: take_in_season wrong" % name
		bits.append("%s %s" % [name, "yes" if name == "spring" else "\"%s\"" % why])
	print("  (Take a sapling: %s)" % ", ".join(bits))
	return ""


func villagers_wait_for_spring() -> String:
	var w := _world(7, 0)   # spring: the household's plan laid; then autumn, when (0.94) neither taking nor planting is in season
	var e = _someone_else(w)
	var home := Places.home_id(w, e)
	if home == "" or Places.is_group_home(home):
		return "no village home for %s" % e.name
	var at := Vector2i(-1, -1)
	if true:   # (a tile of its outskirts that takes a bush: its pending planting plan)
		var box := Places.area(w, home).grow(8)
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var q := Vector2i(x, y)
				if at.x < 0 and w.map.in_bounds(q) and Building.placement_problem(w, defs, "young_bush", q) == "" and Places.on_outskirts(w, Places.area(w, home), q):
					at = q
	if Building.place(w, defs, "young_bush", at, e.id) != "":
		return "couldn't lay a bush at %s: %s" % [at, Building.placement_problem(w, defs, "young_bush", at)]
	var plan = w.plans[-1]
	if Saplings.pending_plan(w, defs, Places.area(w, home)) != plan:
		return "the bush laid at %s isn't the household's planting plan (%s)" % [at, Saplings.pending_plan(w, defs, Places.area(w, home))]
	_set_season(w, 2)
	var autumn_why := Building.placement_problem(w, defs, "young_bush", _grass_near(w, at))
	if not autumn_why.contains("plant in spring"):
		return "autumn: a bush may still be laid out ('%s')" % autumn_why
	_take_all(w, e.inventory, "berry_cutting")
	if not Saplings.decide(w, defs, e).is_empty():
		return "autumn, none carried: they still set out to plant (%s)" % [Saplings.decide(w, defs, e)]
	var hours := Saplings._plant(w, defs, e, {"plan": int(plan.id), "kind": "berries", "type": "young_bush"}, -1)
	if Inventory.count(e.inventory, "berry_cutting") > 0 or not Building.missing(defs, plan).has("berry_cutting"):
		return "away in autumn, a cutting was had from the land (%.1f h)" % hours
	_give(w, e.inventory, "berry_cutting", 1)
	if not Saplings.decide(w, defs, e).is_empty():
		return "autumn, one carried: they plant it out of season (%s)" % [Saplings.decide(w, defs, e)]
	_set_season(w, 0)
	var with_one := Saplings.decide(w, defs, e)
	if Saplings.bent_mult(w, defs, home, "berries") > 0.0 and with_one.is_empty():
		return "spring, one carried: they don't plant"
	print("  (autumn: \"%s\"; none carried, no planting and none from the land; one carried, still none; spring: %s)" % [autumn_why, "they plant" if not with_one.is_empty() else "(their ways plant nothing)"])
	return ""


## Open grass or meadow near `p` with nothing on it (for the season's refusal alone).
func _grass_near(w: World, p: Vector2i) -> Vector2i:
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.terrain_at(q) in ["grass", "meadow"] and w.structure_at(q) == null and Building.plan_at(w, defs, q) == null:
					return q
	return p


# --- shrines --------------------------------------------------------------------------------------

func _shrine(w: World, p: Vector2i) -> Dictionary:
	var s := w.add_structure(defs, "god_shrine", p)
	s["god"] = "anvil"
	return s


func a_temple_centred_on_its_shrine() -> String:
	var w := _world()
	var p := _clear_square(w, 4) + Vector2i(2, 2)
	if p.x < 2:
		return "no clear ground"
	var s := _shrine(w, p)
	if Array(defs.get_def("structures", "god_temple").footprint) != [3, 3]:
		return "the temple is %s, not 3x3" % [defs.get_def("structures", "god_temple").footprint]
	var at := Upgrades.spot(w, defs, s, "god_temple")
	if at != p - Vector2i(1, 1):
		return "the temple goes at %s (the shrine at %s)" % [at, p]
	var plan := {"id": w.new_id(), "type": "god_temple", "pos": [at.x, at.y], "delivered": {}, "labour": 0.0, "on": int(s.id), "from": "god_shrine"}
	w.plans.append(plan)
	Upgrades.finish(w, defs, w.pc_entity(), plan)
	if String(s.type) != "god_temple" or Vector2i(int(s.pos[0]), int(s.pos[1])) != at:
		return "raised: %s at %s" % [s.type, s.pos]
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if w.structure_at(p + Vector2i(dx, dy)) != s:
				return "the temple doesn't stand on %s" % (p + Vector2i(dx, dy))
	for q in [p + Vector2i(2, 0), p + Vector2i(-2, 0), p + Vector2i(0, 2), p + Vector2i(0, -2)]:
		if w.structure_at(q) == s:
			return "the temple reaches %s: off centre" % q
	var probs := Invariants.check(w, defs)
	if not probs.is_empty():
		return "%s" % [probs]
	print("  (a shrine at %s: the 3x3 temple's top-left %s, the shrine's tile its middle)" % [p, at])
	return ""


func a_blocked_temple_fits_nearby() -> String:
	var w := _world()
	var p := _clear_square(w, 4) + Vector2i(2, 2)
	var s := _shrine(w, p)
	w.add_structure(defs, "standing_torch", p - Vector2i(1, 1))   # (where the centred temple would go)
	var at := Upgrades.spot(w, defs, s, "god_temple")
	var r := Rect2i(at, Vector2i(3, 3))
	if at.x < 0 or not r.has_point(p) or r.has_point(p - Vector2i(1, 1)):
		return "the next fit is %s (shrine %s, torch %s)" % [at, p, p - Vector2i(1, 1)]
	# ringed in: the nearest clear fit off the old ground
	for q in [p + Vector2i(1, 0), p + Vector2i(0, -1), p + Vector2i(0, 1), p + Vector2i(-1, -1), p + Vector2i(1, -1), p + Vector2i(1, 1), p + Vector2i(-1, 1)]:
		w.add_structure(defs, "standing_torch", q)
	var far := Upgrades.spot(w, defs, s, "god_temple")
	if far.x < 0 or (Vector2(far) + Vector2(1.5, 1.5) - Vector2(p) - Vector2(0.5, 0.5)).length() > 3.5 or Rect2i(far, Vector2i(3, 3)).has_point(p):
		return "ringed in: %s" % far
	print("  (blocked: %s, over the shrine; ringed in: %s, the nearest clear fit)" % [at, far])
	return ""


func others_keep_their_corner() -> String:
	var w := _world()
	var p := _clear_square(w, 4) + Vector2i(1, 1)
	var s := w.add_structure(defs, "lean_to", p)
	if Upgrades.spot(w, defs, s, "hut") != p:
		return "a lean-to's hut moves: %s" % Upgrades.spot(w, defs, s, "hut")
	var g := w.add_structure(defs, "god_sticks", p + Vector2i(5, 0))
	if Upgrades.spot(w, defs, g, "god_shrine") != p + Vector2i(5, 0):
		return "sticks to a shrine (the same size) moves"
	return ""


## 0.94: a 2x2 temple from a save before grows to 3x3 in place: up and left first (centred on the
## shrine it was raised from), the next of the four when that's blocked; a raising begun before is laid
## out afresh, centred.
func old_temples_grow() -> String:
	var w := _world()
	var p := _clear_square(w, 6) + Vector2i(2, 2)
	if p.x < 2:
		return "no clear ground"
	var t := w.add_structure(defs, "god_temple", p)
	t["god"] = "anvil"
	var w_q := Vector2i(-1, -1)
	# a second, blocked up and left: a torch where the first choice would reach
	for r in range(8, 40):
		var c := p + Vector2i(r, 0)
		if w.map.in_bounds(c + Vector2i(4, 4)) and _square_clear(w, c - Vector2i(2, 2), 6):
			w_q = c
			break
	if w_q.x < 0:
		return "no second clear ground"
	var t2 := w.add_structure(defs, "god_temple", w_q)
	t2["god"] = "green"
	w.add_structure(defs, "standing_torch", w_q - Vector2i(1, 1))
	# a shrine whose raising was begun (laid out by the 2x2 rule, at its own corner)
	var sh_at := Vector2i(-1, -1)
	for r in range(8, 40):
		var c := p + Vector2i(0, r)
		if w.map.in_bounds(c + Vector2i(4, 4)) and _square_clear(w, c - Vector2i(2, 2), 6):
			sh_at = c
			break
	var sh := _shrine(w, sh_at)
	var plan := {"id": w.new_id(), "type": "god_temple", "pos": [sh_at.x, sh_at.y], "delivered": {}, "labour": 0.0, "on": int(sh.id), "from": "god_shrine"}
	w.plans.append(plan)
	var d: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t")))
	d.erase("temple094")   # (as a save from before)
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return r.error
	var w2: World = r.world
	var a = null
	var b = null
	for s in w2.structures:
		if int(s.id) == int(t.id):
			a = s
		if int(s.id) == int(t2.id):
			b = s
	if Vector2i(int(a.pos[0]), int(a.pos[1])) != p - Vector2i(1, 1):
		return "the first grew to %s (was %s)" % [a.pos, p]
	if Vector2i(int(b.pos[0]), int(b.pos[1])) != w_q + Vector2i(0, -1):
		return "the blocked one grew to %s (was %s, the torch at %s)" % [b.pos, w_q, w_q - Vector2i(1, 1)]
	for dy in 3:
		for dx in 3:
			if w2.structure_at(p - Vector2i(1, 1) + Vector2i(dx, dy)) != a:
				return "the grown temple isn't on %s" % (p - Vector2i(1, 1) + Vector2i(dx, dy))
	var pl2 = null
	for x in w2.plans:
		if int(x.id) == int(plan.id):
			pl2 = x
	if pl2 == null or Vector2i(int(pl2.pos[0]), int(pl2.pos[1])) != sh_at - Vector2i(1, 1):
		return "the raising begun before is laid at %s (the shrine at %s)" % [pl2.pos if pl2 != null else null, sh_at]
	var probs := Invariants.check(w2, defs)
	if not probs.is_empty():
		return "%s" % [probs]
	# a save of this build: nothing moves
	var w3 := _reload(w2)
	for s in w3.structures:
		if int(s.id) == int(t.id) and Vector2i(int(s.pos[0]), int(s.pos[1])) != p - Vector2i(1, 1):
			return "grew again on the next load: %s" % [s.pos]
	print("  (old temple at %s grew to %s; blocked up-left at %s grew to %s; a raising begun at %s laid at %s)" % [p, a.pos, w_q, b.pos, sh_at, pl2.pos])
	return ""


func _square_clear(w: World, p: Vector2i, size: int) -> bool:
	for y in range(p.y, p.y + size):
		for x in range(p.x, p.x + size):
			var q := Vector2i(x, y)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or Building.plan_at(w, defs, q) != null:
				return false
	return true


# --- a new character's book -----------------------------------------------------------------------

## Another village of the map (not home): its id.
func _other_place(w: World) -> String:
	var home := Places.home_id(w, w.pc_entity())
	for pl in w.map.places:
		var id := String(pl.id)
		if id != home and w.place_ids.has(id) and not Places.is_group_home(id):
			return id
	return ""


func _a_site(w: World):
	for s in w.structures:
		if String(s.type) != "" and not w.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).has("id"):
			return s
	return w.structures[0]


func a_new_character_s_own_book() -> String:
	var w := _world()
	var pid := _other_place(w)
	if pid == "":
		return "no other village"
	var home = w.entities[w.homestead]
	Known.heard(w, {"k": "ways", "p": pid, "t": w.time, "s": "farming", "m": 9, "b": 2})
	var site = _a_site(w)
	home.ai["sites_heard"] = [int(site.id)]
	if not home.ai.get("almanac") is Dictionary:
		home.ai["almanac"] = {}
	home.ai.almanac["animal:wolf"] = w.time   # (something the family knows)
	var almanac: Dictionary = (home.ai.get("almanac", {}) as Dictionary).duplicate(true)
	if Known.of(w, pid).is_empty():
		return "the book wasn't written"
	var old_id: int = w.pc
	var e = Newcomer.arrive(w, defs)
	if e == null or w.pc != e.id:
		return "no new character"
	if not Known.of(w, pid).is_empty():
		return "the new character knows %s from the one before: %s" % [pid, Known.of(w, pid)]
	if home.ai.has("sites_heard") and int(site.id) in home.ai.sites_heard:
		return "the new character heard of the one before's site"
	var kept: Dictionary = home.ai.get(Known.OF, {}).get(str(old_id), {})
	if not kept.get("known", {}).has(pid) or not int(site.id) in kept.get("sites_heard", []):
		return "the one before's book wasn't kept aside: %s" % [home.ai.get(Known.OF, {})]
	if int(home.ai.get(Known.BY, -1)) != e.id:
		return "the book isn't marked theirs"
	if str(home.ai.get("almanac", {})) != str(almanac):
		return "the almanac changed (it stays the family's)"
	# what they hear now is theirs
	Known.heard(w, {"k": "ways", "p": pid, "t": w.time + 10, "s": "mining", "m": 4})
	if String(Known.of(w, pid).get("w", "")) != "mining":
		return "the new character's own news isn't written: %s" % [Known.of(w, pid)]
	print("  (%s's book of %s and %d site set aside; %s starts with an empty book and the family's almanac (%d entries))" % [w.entities[old_id].name, pid, 1, e.name, almanac.size()])
	return ""


func an_old_book_made_theirs() -> String:
	var w := _world()
	var pid := _other_place(w)
	var home = w.entities[w.homestead]
	var t0 := w.time
	Known.heard(w, {"k": "ways", "p": pid, "t": t0, "s": "farming", "m": 9, "b": 2})
	Known.heard(w, {"k": "raided", "p": pid, "t": t0 + 50, "n": 2})
	home.ai["sites_heard"] = [int(_a_site(w).id)]
	var b = _someone_else(w)
	var a_id: int = w.pc
	w.time = t0 + 100
	w.pc = b.id
	w.record("new_character", [b.id, a_id], {}, true)
	Known.heard(w, {"k": "prices", "p": pid, "t": t0 + 200, "f": 14})
	home.ai.erase(Known.BY)   # (as a world from before 0.94: the book went on with the new player)
	var w2 := _reload(w)
	var k := Known.of(w2, pid)
	if k.has("w") or k.has("raided") or int(k.get("f", -1)) != 14 or int(k.get("t", -1)) != t0 + 200:
		return "the book after: %s" % [k]
	var h2 = w2.entities[w2.homestead]
	var kept: Dictionary = h2.ai.get(Known.OF, {}).get(str(a_id), {})
	if String(kept.get("known", {}).get(pid, {}).get("w", "")) != "farming" or kept.get("sites_heard", []).is_empty():
		return "the one before's wasn't kept aside: %s" % [h2.ai.get(Known.OF, {})]
	if h2.ai.has("sites_heard"):
		return "the sites heard of are the one before's"
	var j1 := _json(w2)
	if j1 != _json(_reload(w2)):
		return "the book changes on every load"
	print("  (what %s heard of %s before: aside; theirs since: %s)" % [w.entities[a_id].name, pid, k])
	return ""


func a_land_left_by_another() -> String:
	var w := _world()
	var pid := _other_place(w)
	var home = w.entities[w.homestead]
	Known.heard(w, {"k": "ways", "p": pid, "t": w.time, "s": "farming", "m": 9})
	var b = _someone_else(w)
	var a_id: int = w.pc
	home.ai[Known.BY] = a_id
	w.pc = b.id   # (as the player arrives on a land the one before left)
	Known.begin(w)
	if not Known.of(w, pid).is_empty():
		return "a land left by the one before: their book is read: %s" % [Known.of(w, pid)]
	if not home.ai.get(Known.OF, {}).has(str(a_id)):
		return "their book wasn't kept aside"
	# and coming back to a land of their own changes nothing
	Known.heard(w, {"k": "ways", "p": pid, "t": w.time, "s": "mining", "m": 3})
	Known.begin(w)
	if String(Known.of(w, pid).get("w", "")) != "mining":
		return "their own book was set aside"
	return ""


## 0.94 (the designer): planting saplings and berry cuttings is spring-only, for everyone (one datum).
func planting_only_in_spring() -> String:
	for id in ["young_tree", "young_bush"]:
		if Array(defs.get_def("structures", id).build.get("seasons", [])) != ["spring"]:
			return "%s: %s" % [id, defs.get_def("structures", id).build.get("seasons", [])]
	var w := _world(7, 0)
	var g := Vector2i(-1, -1)
	var c := Places.area(w, Places.home_id(w, w.pc_entity())).get_center()
	for r in range(2, 40):
		for dx in range(-r, r + 1):
			var q := c + Vector2i(dx, r)
			if g.x < 0 and w.map.in_bounds(q) and Building.placement_problem(w, defs, "young_tree", q) == "":
				g = q
	if g.x < 0:
		return "nowhere to plant in spring"
	var bits := []
	for s in [0, 1, 2, 3]:
		_set_season(w, s)
		var why := Building.placement_problem(w, defs, "young_tree", g)
		if (s == 0) != (why == ""):
			return "%s: '%s'" % [Clock.season(w.time, defs.config.calendar), why]
		bits.append("%s %s" % [Clock.season(w.time, defs.config.calendar), "yes" if why == "" else "\"%s\"" % why])
	print("  (planting a sapling: %s)" % ", ".join(bits))
	return ""


# --- browsers -------------------------------------------------------------------------------------

## A spring world with a young bush of the player's `off` tiles from them, nobody else about (the
## others out of the bubble's minute), the browser due for it: [world, the bush, its tile].
func _browse_setup(rabbit := true) -> Array:
	var w := _world(7, 0)
	var pc = w.pc_entity()
	var at := Vector2i(-1, -1)
	for r in range(10, 30):
		for dx in range(-r, r + 1):
			var q: Vector2i = pc.pos + Vector2i(dx, r)
			if at.x < 0 and w.map.in_bounds(q) and Building.placement_problem(w, defs, "young_bush", q) == "" and _square_clear(w, q - Vector2i(2, 2), 5):
				at = q
	if at.x < 0:
		return []
	var s := w.add_structure(defs, "young_bush", at, 0.0)
	s["planted"] = w.time
	s["tended"] = w.time
	s["by"] = w.pc
	for o in w.living_people():
		if o.id != w.pc:
			o.tier = 2
	# the day's roll took it (the same draw: its fraction picks the kind, deer before rabbit by their eating)
	_rng_before = w.rng.state
	if not Wildlife._browser_due(w, defs, s, at, 0.95 if rabbit else 0.1):
		return []
	return [w, s, at]


var _rng_before := 0


func _browser_entry(w: World) -> Dictionary:
	var l: Array = w.entities[w.homestead].ai.get(Wildlife.BROWSERS, [])
	return l[0] if not l.is_empty() else {}


func _minutes(w: World, e, n: int) -> void:
	for i in n:
		w.time += Clock.MINUTE
		Animals.catch_up(w)
		if e.alive and w.entities.has(e.id):
			Animals.ai_tick(w, defs, e)


func a_browser_comes_and_eats() -> String:
	var su := _browse_setup()
	if su.is_empty():
		return "no setup"
	var w: World = su[0]
	var s: Dictionary = su[1]
	var at: Vector2i = su[2]
	var x := _browser_entry(w)
	if x.is_empty() or String(x.k) != "rabbit":
		return "no browser due: %s" % [x]
	var hour := int(x.at) % Clock.DAY / Clock.HOUR
	if int(x.at) <= w.time or not (hour in [6, 7, 8, 17, 18, 19]):
		return "due at %d (hour %d: not dawn or dusk), now %d" % [int(x.at), hour, w.time]
	if not s in w.structures:
		return "the bush went at once"
	w.time = int(x.at) + 2 * Clock.HOUR   # (late morning: awake)
	var before := w.events.size()
	Wildlife.browsers_hour(w, defs)
	x = _browser_entry(w)
	var e = w.entities.get(int(x.get("e", -1)))
	if e == null or String(e.animal) != "rabbit" or not e.ai.has(Wildlife.BROWSE):
		return "no rabbit came: %s" % [x]
	var came := false
	for ev in w.events.slice(before):
		came = came or (ev.kind == "browser_came" and int(ev.data.get("by", -1)) == w.pc)
	if not came:
		return "no browser_came event for the player's bush"
	var said := EventText.told(w.events[-1], w, defs)
	var d0 := Combat_dist(e.pos, at)
	if d0 < 5:
		return "it came in too near: %d tiles" % d0
	_minutes(w, e, 20)
	if Combat_dist(e.pos, at) > 1:
		return "it didn't reach the bush: %s, the bush at %s" % [e.pos, at]
	for h in 4:
		w.time += Clock.HOUR
		Wildlife.browsers_hour(w, defs)
	if s in w.structures:
		return "beside it hours, the bush still stands"
	var died := ""
	for ev in w.events.slice(before):
		if ev.kind == "planting_died":
			died = EventText.told(ev, w, defs)
	if not died.contains("rabbit"):
		return "the loss says: '%s'" % died
	if w.entities[w.homestead].ai.has(Wildlife.BROWSERS):
		return "the list wasn't emptied"
	print("  (came %d tiles off; \"%s\" (%s); then \"%s\")" % [d0, said, "the player's" if came else "not marked the player's", died])
	return ""


func Combat_dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func a_browser_chased_off() -> String:
	var su := _browse_setup(false)
	if su.is_empty():
		return "no setup"
	var w: World = su[0]
	var s: Dictionary = su[1]
	var at: Vector2i = su[2]
	var x := _browser_entry(w)
	if String(x.get("k", "")) != "deer":
		return "the kind by the roll: %s" % [x]
	w.time = int(x.at) + 2 * Clock.HOUR
	Wildlife.browsers_hour(w, defs)
	x = _browser_entry(w)
	var e = w.entities.get(int(x.get("e", -1)))
	if e == null:
		return "no deer came"
	_minutes(w, e, 20)
	if Combat_dist(e.pos, at) > 1:
		return "it didn't reach the bush"
	w.time += Clock.HOUR
	Wildlife.browsers_hour(w, defs)   # (it has begun eating)
	# the player walks up
	var pc = w.pc_entity()
	pc.pos = at + Vector2i(0, 2) if w.map.walkable(at + Vector2i(0, 2)) else at + Vector2i(2, 0)
	pc.action = {"type": "walk"}
	_minutes(w, e, 3)
	pc.action = null
	if e.ai.has(Wildlife.BROWSE):
		return "walked up beside it, it kept eating (%s, the player at %s)" % [e.pos, pc.pos]
	for h in 4:
		w.time += Clock.HOUR
		Wildlife.browsers_hour(w, defs)
	if not s in w.structures:
		return "chased off, the bush was still eaten"
	if w.entities[w.homestead].ai.has(Wildlife.BROWSERS):
		return "the list wasn't emptied"
	print("  (the deer bolted to %s; the bush stands)" % e.pos)
	return ""


func far_off_it_goes_as_before() -> String:
	var w := _world(7, 0)
	var pc = w.pc_entity()
	var at := Vector2i(-1, -1)
	for y in range(1, w.map.height - 1, 3):
		for x in range(1, w.map.width - 1, 3):
			var q := Vector2i(x, y)
			if at.x < 0 and Combat_dist(q, pc.pos) > 60 and Building.placement_problem(w, defs, "young_bush", q) == "":
				at = q
	if at.x < 0:
		return "nowhere far"
	var s := w.add_structure(defs, "young_bush", at, 0.0)
	s["planted"] = w.time
	if Wildlife._browser_due(w, defs, s, at, 0.5):
		return "a browser was sent where nobody can see it"
	# due, then the player gone off: eaten all the same
	var su := _browse_setup()
	var w2: World = su[0]
	var x := _browser_entry(w2)
	w2.time = int(x.at) + Clock.HOUR
	w2.pc_entity().pos = su[2] + Vector2i(60, 0) if w2.map.in_bounds(su[2] + Vector2i(60, 0)) else su[2] - Vector2i(60, 0)
	Wildlife.browsers_hour(w2, defs)
	if su[1] in w2.structures:
		return "the player away when it was due: the bush stands"
	return ""


## 0.94 (the designer): browsers come at dawn or at dusk, each visit one or the other, picked by a hash
## (the world's rng untouched), about half and half; dusk is 17:00 to 20:00.
func browsers_at_dawn_or_dusk() -> String:
	var bc := Wildlife._bc(defs)
	if int(bc.get("at_hour", -1)) != 6 or int(bc.get("dusk_hour", -1)) != 17 or int(bc.get("over_hours", -1)) != 3:
		return "the hours: %s" % [bc]
	var n := {6: 0, 17: 0}
	for id in range(1000, 1100):
		for day in [3, 4, 5, 40]:
			var h := Wildlife.browser_hour(bc, id, day * Clock.DAY + 9 * Clock.HOUR)
			if not n.has(h):
				return "hour %d" % h
			n[h] += 1
			if Wildlife.browser_hour(bc, id, day * Clock.DAY + 23 * Clock.HOUR) != h:
				return "the hour changes within the day"
	if n[6] < 150 or n[17] < 150:
		return "dawn %d, dusk %d of 400" % [n[6], n[17]]
	var su := _browse_setup()
	if su.is_empty():
		return "no setup"
	var w: World = su[0]
	if w.rng.state != _rng_before:
		return "sending a browser drew from the world's rng"
	var x := _browser_entry(w)
	var minute := int(x.at) % Clock.DAY / Clock.MINUTE
	var start := Wildlife.browser_hour(bc, int(su[1].id), int(x.at)) * 60
	if minute < start or minute >= start + 180:
		return "due at minute %d, its window from %d" % [minute, start]
	print("  (dawn %d, dusk %d of 400; the bush's due at %02d:%02d; the rng as it was)" % [n[6], n[17], minute / 60, minute % 60])
	return ""


## A browser come after dark keeps awake for the planting (a plain rabbit then lies down), reaches it
## and eats it.
func a_dusk_browser_keeps_awake() -> String:
	var su := _browse_setup()
	if su.is_empty():
		return "no setup"
	var w: World = su[0]
	var s: Dictionary = su[1]
	var at: Vector2i = su[2]
	var x := _browser_entry(w)
	var cal: Dictionary = defs.config.calendar
	var t := w.time - w.time % Clock.DAY + 19 * Clock.HOUR + 30 * Clock.MINUTE
	while Clock.daylight(t, cal) > 0.0 and t < w.time + 2 * Clock.DAY:
		t += 30 * Clock.MINUTE
	if Clock.daylight(t, cal) > 0.0:
		return "no dark"
	x["at"] = t
	w.time = t
	Wildlife.browsers_hour(w, defs)
	x = _browser_entry(w)
	var e = w.entities.get(int(x.get("e", -1)))
	if e == null:
		return "no rabbit came after dark: %s" % [x]
	var Slumber = load("res://sim/systems/slumber.gd")
	var plain = Animals.spawn_at(w, defs, "rabbit", at + Vector2i(12, 0) if w.map.walkable(at + Vector2i(12, 0)) else at - Vector2i(12, 0))
	if not Slumber.due(w, defs, plain):
		return "a plain rabbit isn't due to sleep at %02d:%02d (so this means nothing)" % [t % Clock.DAY / Clock.HOUR, t % Clock.HOUR / Clock.MINUTE]
	if Slumber.due(w, defs, e):
		return "the browser is due to sleep"
	_minutes(w, e, 20)
	if Slumber.asleep(e) or Combat_dist(e.pos, at) > 1:
		return "asleep %s, at %s (the bush at %s)" % [Slumber.asleep(e), e.pos, at]
	for h in 4:
		w.time += Clock.HOUR
		Wildlife.browsers_hour(w, defs)
	if s in w.structures:
		return "beside it after dark, the bush still stands"
	print("  (come at %02d:%02d in the dark, awake, the bush eaten)" % [t % Clock.DAY / Clock.HOUR, t % Clock.HOUR / Clock.MINUTE])
	return ""


# --- the temple's cost ----------------------------------------------------------------------------

## 0.94 (the designer): a temple costs half again: 45 stone, 15 poles, 9 thatch, 60 hours (it was 30,
## 10, 6, and 40); raised from a stone shrine, the shrine's half back as before.
func a_temple_costs_half_again() -> String:
	var b: Dictionary = defs.get_def("structures", "god_temple").build
	var got := {}
	for inp in b.inputs:
		got[String(inp.item)] = int(inp.qty)
	if got != {"stone": 45, "poles": 15, "thatch": 9} or int(b.labour_hours) != 60:
		return "the temple takes %s, %s h" % [got, b.labour_hours]
	var up := Upgrades.inputs(defs, "god_shrine", "god_temple")
	var sh: Dictionary = defs.get_def("structures", "god_shrine").build
	var back := {}
	for inp in sh.inputs:
		back[String(inp.item)] = int(floor(float(inp.qty) * Upgrades.BACK))
	for item in got:
		if int(up.get(item, 0)) != got[item] - int(back.get(item, 0)):
			return "from a shrine: %s (the shrine gives back %s)" % [up, back]
	var h := Upgrades.labour_hours(defs, "god_shrine", "god_temple")
	if absf(h - (60.0 - float(sh.labour_hours) * Upgrades.LABOUR_BACK)) > 0.01:
		return "from a shrine: %.1f h" % h
	print("  (a temple: %s, 60 h; from a stone shrine %s, %.0f h)" % [got, up, h])
	return ""


## A raising begun in a save before keeps what was carried to it and the work done; only the rest is
## wanted (more than it was). A temple standing from before stands as it was.
func a_temple_under_way_keeps_its_load() -> String:
	var w := _world()
	var p := _clear_square(w, 8) + Vector2i(2, 2)
	if p.x < 2:
		return "no clear ground"
	var t := w.add_structure(defs, "god_temple", p)
	t["god"] = "anvil"
	var sh_at := Vector2i(-1, -1)
	for r in range(8, 40):
		var c := p + Vector2i(r, 0)
		if w.map.in_bounds(c + Vector2i(4, 4)) and _square_clear(w, c - Vector2i(2, 2), 6):
			sh_at = c
			break
	if sh_at.x < 0:
		return "no second clear ground"
	var sh := _shrine(w, sh_at)
	var at := Upgrades.spot(w, defs, sh, "god_temple")
	var plan := {"id": w.new_id(), "type": "god_temple", "pos": [at.x, at.y], "delivered": {"stone": 20, "poles": 6, "thatch": 6}, "labour": 30.0 * Clock.HOUR, "on": int(sh.id), "from": "god_shrine"}
	w.plans.append(plan)
	var d: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t")))
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return r.error
	var w2: World = r.world
	var pl = null
	for x in w2.plans:
		if int(x.id) == int(plan.id):
			pl = x
	if pl == null:
		return "the raising is gone"
	if int(pl.delivered.get("stone", 0)) != 20 or int(pl.delivered.get("poles", 0)) != 6 or int(pl.delivered.get("thatch", 0)) != 6 or absf(float(pl.labour) - 30.0 * Clock.HOUR) > 1.0:
		return "what was delivered or done changed: %s, %.0f s" % [pl.delivered, float(pl.labour)]
	var up := Upgrades.inputs(defs, "god_shrine", "god_temple")
	var want := Building.missing(defs, pl)
	var expect := {}
	for item in up:
		if int(up[item]) - int(pl.delivered.get(item, 0)) > 0:
			expect[item] = int(up[item]) - int(pl.delivered.get(item, 0))
	if want != expect or int(want.get("stone", 0)) != 21 or int(want.get("thatch", 0)) != 3:
		return "still wanted %s (expected %s)" % [want, expect]
	var left := Building.hours_left(defs, pl)
	if absf(left - (Upgrades.labour_hours(defs, "god_shrine", "god_temple") - 30.0)) > 0.01:
		return "hours left %.1f" % left
	var t2 = null
	for s in w2.structures:
		if int(s.id) == int(t.id):
			t2 = s
	if t2 == null or String(t2.type) != "god_temple" or Vector2i(int(t2.pos[0]), int(t2.pos[1])) != p:
		return "the standing temple: %s" % [t2]
	print("  (under way: delivered %s kept, still wanted %s, %.0f h left; the standing temple as it was)" % [pl.delivered, want, left])
	return ""


# --- words ----------------------------------------------------------------------------------------

func a_well_is_a_well() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var ev := {"t": w.time, "kind": "satisfied", "who": [pc.id], "data": {"need": "thirst", "from": "well"}}
	var t: String = EventText.told(ev, w, defs)
	if not t.ends_with("drank from the well."):
		return t
	ev.data.from = "stream" if defs.has("terrain", "stream") else String(defs.ids("terrain")[0])
	var t2: String = EventText.told(ev, w, defs)
	if t2.contains("the water") and defs.get_def("terrain", String(ev.data.from)).has("label"):
		return t2
	print("  (%s / %s)" % [t, t2])
	return ""


func no_food_is_none() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	for s in w.structures:
		if s.has("storage") and area.grow(8).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			for st in s.storage.duplicate():
				if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					_take_all(w, s.storage, String(st.item))
	var fd := Places.food_days(w, defs, home, load("res://sim/systems/raids.gd").per_day_food(defs), true)
	if float(fd.days) > 0.0:
		return "food left: %s" % [fd]
	var lines: PackedStringArray = AwaySummary.lines(w, defs, w.time - Clock.DAY, home)
	if not "No food in the stores." in lines or "\n".join(lines).contains("less than a day"):
		return "%s" % [lines]
	return ""


# --- the fire -------------------------------------------------------------------------------------

func fire_fed_from_the_hut_store() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var area := Places.home_area(w, pc)
	var hut = null
	for s in Places.stores(w, defs, area):
		if String(s.type) == "hut":
			hut = s
			break
	if hut == null:
		return "no hut at home"
	for item in ["firewood", "charcoal"]:
		_take_all(w, pc.inventory, item)
		for s in w.structures:
			if s.has("storage"):
				_take_all(w, s.storage, item)
	_give(w, hut.storage, "firewood", 5)
	_give(w, hut.storage, "charcoal", 2)
	var fp: Array = defs.get_def("structures", "hut").footprint
	pc.pos = Vector2i(int(hut.pos[0]) + 1, int(hut.pos[1]) + int(fp[1]))   # (at its door, touching it)
	if Fire.store_for(w, defs, pc, hut, "firewood") != hut:
		return "the hut's store isn't found beside it"
	if _go(w, {"type": "feed_fire", "qty": 1, "fire": int(hut.id), "item": "firewood"}) == "":
		return "fed with nothing carried and no store named"
	var fuel0 := float(hut.get("fuel", 0.0))
	var why := _go(w, {"type": "feed_fire", "qty": 1, "fire": int(hut.id), "item": "firewood", "from": int(hut.id)})
	if why != "" or Inventory.count(hut.storage, "firewood") != 4 or float(hut.fuel) <= fuel0:
		return "from the hut's store: %s (left %d)" % [why, Inventory.count(hut.storage, "firewood")]
	why = _go(w, {"type": "feed_fire", "qty": 1, "fire": int(hut.id), "item": "charcoal", "from": int(hut.id)})
	if why == "" or Inventory.count(hut.storage, "charcoal") != 2:   # (1.3: charcoal is no fire's fuel)
		return "charcoal from the store went on the hearth: %s" % why
	_give(w, pc.inventory, "firewood", 1)   # (the pack's first)
	_go(w, {"type": "feed_fire", "qty": 1, "fire": int(hut.id), "item": "firewood", "from": int(hut.id)})
	if Inventory.count(pc.inventory, "firewood") != 0 or Inventory.count(hut.storage, "firewood") != 4:
		return "the pack's wasn't first"
	pc.pos = Vector2i(int(hut.pos[0]) - 6, int(hut.pos[1]) - 6)
	if Fire.store_for(w, defs, pc, hut, "firewood") != null:
		return "a store out of reach was found"
	var probs := Invariants.check(w, defs)
	if not probs.is_empty():
		return "%s" % [probs]
	return ""


# --- the designer's world -------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		return ""
	var raw = JSON.parse_string(FileAccess.get_file_as_string(playtest))
	if not raw is Dictionary:
		return "can't read %s" % playtest
	var before: Array = []
	var book_before := {}
	var sites_before := []
	for e in raw.entities:
		if int(e.id) == int(raw.homestead):
			before = e.ai.get("flags", [])
			book_before = e.ai.get("known", {})
			sites_before = e.ai.get("sites_heard", [])
	var temples_before := []
	for s in raw.structures:
		if String(s.type) == "god_temple":
			temples_before.append([int(s.id), Vector2i(int(s.pos[0]), int(s.pos[1]))])
	var d := Codec.from_dict(raw, defs)
	if d.world == null:
		return d.error
	var w: World = d.world
	var pc = w.pc_entity()
	var seen := Flags.all(w).map(func(f): return "%s (%s)" % [f.note, w.entities[int(f.by)].name if w.entities.has(int(f.by)) else str(f.by)])
	var kept := Flags.kept(w).map(func(f): return "%s (%s)" % [f.note, w.entities[int(f.by)].name if w.entities.has(int(f.by)) else str(f.by)])
	print("  (%s, land %s: before %d flags all seen (%s); now kept %s, seen %s)" % [pc.name, w.cell, before.size(), ", ".join(before.map(func(f): return String(f.note))), ", ".join(kept), ", ".join(seen) if not seen.is_empty() else "none"])
	var became := -1
	for ev in w.events:
		if ev.kind == "new_character" and int(ev.who[0]) == pc.id:
			became = int(ev.t)
	# (became -1: the world's log no longer holds the change of character, purged with age, so
	# whose a flag is can't be told from here: the claim was made at load in an earlier release)
	for f in (Flags.kept(w) if became >= 0 else []):
		if (int(f.t) < became) == (int(f.by) == pc.id):
			return "flag %s (t %d, became %d) given to %s" % [f.note, int(f.t), became, f.by]
	# 0.94 (2026-12-19): the book of villages and the sites heard of: Beathag's own
	var home = w.entities[w.homestead]
	var book_now: Dictionary = home.ai.get("known", {})
	var aside: Dictionary = home.ai.get(Known.OF, {})
	print("  (the book of villages: %d before, %d now (%s); sites heard of: %d before, %d now; set aside for %s)" % [book_before.size(), book_now.size(),
			", ".join(book_now.keys()), sites_before.size(), (home.ai.get("sites_heard", []) as Array).size(), ", ".join(aside.keys().map(func(k): return w.entities[int(k)].name if w.entities.has(int(k)) else str(k)))])
	if became >= 0:
		if int(home.ai.get(Known.BY, -1)) != pc.id:
			return "the book isn't marked %s's" % pc.name
		for pid in book_now:
			if int(book_now[pid].get("t", 0)) < became:
				return "a fact of %s from before %s: %s" % [pid, pc.name, book_now[pid]]
	# 0.94: its temples grown to 3x3
	var tw := []
	for tb in temples_before:
		for s in w.structures:
			if int(s.id) == int(tb[0]):
				tw.append("%s -> %s" % [tb[1], Vector2i(int(s.pos[0]), int(s.pos[1]))])
	print("  (temples: %s)" % (", ".join(tw) if not tw.is_empty() else "none on this land"))
	var probs: Array = Array(Invariants.check(w, defs)).filter(func(m): return not String(m).contains("which it doesn't take"))   # (an armoury's clothes: the world's own, from before)
	if not probs.is_empty():
		return "after loading: %s" % [probs]
	var maps_dir := playtest.get_base_dir().path_join("maps")
	var dir := DirAccess.open(maps_dir)
	if dir != null:
		for fn in dir.get_files():
			if not String(fn).ends_with(".json"):
				continue
			var r2 = JSON.parse_string(FileAccess.get_file_as_string(maps_dir.path_join(fn)))
			if not r2 is Dictionary or String(r2.get("cell", "")) == w.cell:
				continue
			var d2 := Codec.from_dict(r2, defs)
			if d2.world == null:
				return "%s: %s" % [fn, d2.error]
			var w2: World = d2.world
			var k2 := Flags.kept(w2)
			var was: int = w2.pc
			w2.pc = pc.id   # (as Beathag would come there)
			print("  (land %s: %d flags kept, all %s's; seen by %s: %d)" % [w2.cell, k2.size(), w2.entities[was].name if w2.entities.has(was) else str(was), pc.name, Flags.all(w2).size()])
			if not Flags.all(w2).is_empty():
				return "on land %s %s sees the flags of the one before" % [w2.cell, pc.name]
			var h2 = w2.entities[w2.homestead]
			var n_before: int = (h2.ai.get("known", {}) as Dictionary).size()
			Known.begin(w2)   # (as Atlas.arrive: Beathag comes to a land Yara left)
			print("  (land %s: the book of villages %d before Beathag came, %d after; set aside for %s)" % [w2.cell, n_before, (h2.ai.get("known", {}) as Dictionary).size(), ", ".join(h2.ai.get(Known.OF, {}).keys())])
			if n_before > 0 and not (h2.ai.get("known", {}) as Dictionary).is_empty():
				return "on land %s %s reads the book of the one before" % [w2.cell, pc.name]
	return ""
