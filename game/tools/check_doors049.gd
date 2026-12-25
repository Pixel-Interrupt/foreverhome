extends SceneTree
## 0.49 doors (the player, playtesting 0.48.0: "I shouldn't be able to sleep in huts at villages
## unless they let me, atm I think I just can. Maybe stop me walking inside at all unless they
## specifically open the hut and/or regard."): systems/doors.gd. A dwelling is shut to anyone
## who doesn't live there, unless regard, a friend, a guests door or "Could I stay the night?"
## opens it; nobody steps in from outside, routes go round, nobody sleeps in one; walking out is
## always allowed; deserted places are open. tests/test_doors049.py runs it.
##   godot --headless --path game --script res://tools/check_doors049.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Places := preload("res://sim/systems/places.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Far := preload("res://sim/systems/far.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Peoples := preload("res://sim/systems/peoples.gd")

const BREE_HUT := Vector2i(206, 113)
const ORRIN_HUT := Vector2i(197, 116)
const HUT2_AT := Vector2i(54, 120)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in [
			# the player at a stranger's door
			"the_pad_wont_step_into_a_strangers_hut", "a_route_goes_round_and_wont_end_inside", "you_can_always_walk_out",
			"you_cant_sleep_in_one_but_can_beside_it",
			# what opens it
			"regard_opens_it", "a_friend_opens_it", "living_there_opens_it", "a_guests_door_opens_it",
			"a_deserted_village_is_open",
			# Could I stay the night?
			"ask_stay_is_offered_and_says_whats_missing", "ask_stay_yes_lets_you_in_until_noon", "ask_stay_no_rests_a_day",
			"no_free_bed_no_stay",
			# villagers
			"a_homeless_traveller_never_warms_in_a_shut_hut", "a_traveller_walks_round_not_through",
			"a_trader_staying_in_a_village_stays_out_of_its_huts", "guests_still_sleep_in_an_open_hut",
			"someone_inside_a_shut_hut_goes_out_to_sleep",
			# the world
			"a_reload_continues_exactly"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

## A fresh world at `hour` of a spring day, nobody passing by, the far world quiet, and
## Brackenford's people thinking nothing of the player (no friend there either).
func _world(hour := 10, day := 3) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.far = {}
	w.time = day * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	var pc := w.pc_entity()
	for m in Doors.members(w, "brackenford"):
		w.opinions[Vector2i(m.id, pc.id)] = 0.0
		for b in Social.bonds_between(w, m.id, pc.id):
			Social.end(w, b, "a check")
	return w


func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _hut(w: World, at: Vector2i) -> Dictionary:
	for s in w.structures:
		if Doors.is_dwelling(defs, s) and s.pos[0] == at.x and s.pos[1] == at.y:
			return s
	return {}


func _rect(s: Dictionary) -> Rect2i:
	return Doors.rect(defs, s)


## The player set down on `at` (in the bubble), standing still and well.
func _put(w: World, at: Vector2i) -> void:
	var pc := w.pc_entity()
	pc.pos = at
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	Tiers.update(w, defs)


## The tile west of a dwelling's middle row (outside it, open ground), and the step east into it.
func _west_door(w: World, s: Dictionary) -> Vector2i:
	var r := _rect(s)
	return Vector2i(r.position.x - 1, r.position.y + r.size.y / 2)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		seconds -= s


## Walks the d-pad one step (dx, dy) and lets the step's time pass: [refusal, where they stand].
func _pad(w: World, dx: int, dy: int) -> Array:
	var why := _go(w, {"type": "walk_dir", "dx": dx, "dy": dy})
	Sim.run(w, defs, 3 * Clock.MINUTE)
	var pc := w.pc_entity()
	var at: Vector2i = pc.pos
	pc.action = null
	return [why, at]


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d)   # (keys sorted: a reload's dictionaries come back in the file's order)


func _last_reply(w: World) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if w.events[i].kind == "reply":
			return w.events[i].data
	return {}


## Whether anyone in `people` stands inside a Brackenford dwelling shut to them: "" or who and where.
func _inside_shut(w: World, people: Array) -> String:
	for e in people:
		if e == null or not e.alive or e.pos == null:
			continue
		var s = w.dwelling_at(e.pos)
		if s != null and Doors.is_shut(w, defs, s, e):
			return "%s inside %s at %s (%s)" % [e.name, Doors.whose_words(w, defs, s), e.pos, e.action]
	return ""


## A homeless wanderer at `at`: tired, cold, visiting Brackenford.
func _traveller(w: World, at: Vector2i, rest := 40.0) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.persistent = false
	e.name = "Floris"
	e.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	e.needs["rest"] = rest
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	Peoples.become(defs, e, Peoples.default_id(defs))
	e.pos = at
	e.tier = 1
	var area := Places.area(w, "brackenford")
	e.ai["visit"] = [area.position.x, area.position.y, area.size.x, area.size.y]
	w.add(e)
	return e


# --- the player at a stranger's door ------------------------------------------------------------

func the_pad_wont_step_into_a_strangers_hut() -> String:
	var w := _world()
	var hut := _hut(w, BREE_HUT)
	var at := _west_door(w, hut)
	if not w.map.walkable(at) or w.structure_at(at) != null:
		return "the check's door tile is open ground: %s" % at
	_put(w, at)
	var r := _pad(w, 1, 0)
	if r[1] != at:
		return "the step into Bree's hut doesn't happen: at %s" % r[1]
	if String(r[0]) != "The door's shut: that's Bree's hut.":
		return "and says whose it is: %s" % r[0]
	_go(w, {"type": "walk_dir", "dx": 1, "dy": 0})
	var a = w.pc_entity().action
	if a == null or not bool(a.get("blocked", false)) or String(a.get("why", "")) != String(r[0]) or not a.path.is_empty():
		return "the walk is marked blocked, with why (the status line): %s" % [a]
	w.pc_entity().action = null
	# Orrin's hut: two names would read "X and Y's"; one is his.
	var oh := _hut(w, ORRIN_HUT)
	if Doors.shut_words(w, defs, oh) != "The door's shut: that's Orrin's hut.":
		return "Orrin's: %s" % Doors.shut_words(w, defs, oh)
	if Doors.whose_words(w, defs, _hut(w, Vector2i(213, 119))) != "Brackenford's hut":
		return "an empty hut of a lived-in village is the village's: %s" % Doors.whose_words(w, defs, _hut(w, Vector2i(213, 119)))
	return _problems(w)


func a_route_goes_round_and_wont_end_inside() -> String:
	var w := _world()
	var hut := _hut(w, BREE_HUT)
	var r := _rect(hut)
	var from := _west_door(w, hut)
	var to := Vector2i(r.end.x, from.y)   # straight through it, east side
	if not w.map.walkable(to) or w.structure_at(to) != null:
		return "the far side is open ground: %s" % to
	var plain: Array = Pathing.find(w.map, from, to)
	if not plain.any(func(p): return r.has_point(p)):
		return "the shortest way runs through the hut (so going round means something): %s" % [plain]
	_put(w, from)
	if _go(w, {"type": "walk_to", "x": r.position.x + 1, "y": r.position.y + 1}) != "The door's shut: that's Bree's hut.":
		return "a route into Bree's hut is refused"
	if _go(w, {"type": "walk_to", "x": to.x, "y": to.y}) != "":
		return "a route past it is planned"
	var pc := w.pc_entity()
	for p in pc.action.path:
		if r.has_point(Vector2i(p[0], p[1])):
			return "the route goes round the hut, not through: %s" % [pc.action.path]
	if pc.action.path.size() <= plain.size():
		return "round is longer than through: %d vs %d" % [pc.action.path.size(), plain.size()]
	for i in 30:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if r.has_point(pc.pos):
			return "walked into the hut at %s" % pc.pos
	if pc.pos != to:
		return "and gets there: %s" % pc.pos
	# The shared route grid is as it was (the hut's tiles opened again).
	if Pathing.find(w.map, from, to) != plain:
		return "the shared route grid is unchanged by a walker's doors"
	# A route already under way when a door shuts stops at it (Movement's step check).
	w.opinions[Vector2i(_who(w, "Bree").id, pc.id)] = 50.0
	_put(w, from)
	_go(w, {"type": "walk_to", "x": to.x, "y": to.y})
	if not pc.action.path.any(func(p): return r.has_point(Vector2i(p[0], p[1]))):
		return "with the door open the route goes through: %s" % [pc.action.path]
	w.opinions[Vector2i(_who(w, "Bree").id, pc.id)] = 0.0
	Sim.run(w, defs, 30 * Clock.MINUTE)
	if r.has_point(pc.pos) or pc.pos != from:
		return "the door shut on the way stops the walk at it: %s, %s" % [pc.pos, pc.action]
	return _problems(w)


func you_can_always_walk_out() -> String:
	var w := _world()
	var hut := _hut(w, BREE_HUT)
	var r := _rect(hut)
	var inside := Vector2i(r.position.x, r.position.y + 1)
	_put(w, inside)
	var res := _pad(w, 1, 0)
	if res[0] != "" or res[1] != inside + Vector2i(1, 0):
		return "about inside is allowed: %s" % [res]
	_put(w, inside)
	res = _pad(w, -1, 0)
	if res[0] != "" or res[1] != inside + Vector2i(-1, 0):
		return "and out: %s" % [res]
	_put(w, inside + Vector2i(1, 0))
	var out := Vector2i(r.end.x + 3, r.position.y + 1)
	if _go(w, {"type": "walk_to", "x": out.x, "y": out.y}) != "":
		return "a route out from inside is planned"
	Sim.run(w, defs, Clock.HOUR)
	if w.pc_entity().pos != out:
		return "and walked: %s" % w.pc_entity().pos
	return _problems(w)


func you_cant_sleep_in_one_but_can_beside_it() -> String:
	var w := _world(22)
	var pc := w.pc_entity()
	var hut := _hut(w, BREE_HUT)
	var r := _rect(hut)
	_put(w, r.position + Vector2i(1, 1))
	pc.needs["rest"] = 40.0
	var why := Commands.sleep_refusal(w, defs)
	if not why.begins_with("You'd need to be asked in to sleep here"):
		return "sleep inside is refused: %s" % why
	if _go(w, {"type": "sleep"}) != why or (pc.action != null and pc.action.type == "sleep"):
		return "the sleep command says so, and doesn't sleep"
	if _go(w, {"type": "relax", "hours": 1.0}) != why:
		return "nor rest there"
	_put(w, _west_door(w, hut))
	pc.needs["rest"] = 40.0
	if Commands.sleep_refusal(w, defs) != "":
		return "outside beside it is fine: %s" % Commands.sleep_refusal(w, defs)
	if _go(w, {"type": "sleep", "begin": true}) != "" or pc.action == null or pc.action.type != "sleep":
		return "and sleeps"
	return _problems(w)


# --- what opens it ---------------------------------------------------------------------------------

func _steps_in(w: World) -> bool:
	var hut := _hut(w, BREE_HUT)
	var at := _west_door(w, hut)
	_put(w, at)
	var r := _pad(w, 1, 0)
	return r[0] == "" and _rect(hut).has_point(r[1])


func regard_opens_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = Doors.DOOR_REGARD - 1.0
	if _steps_in(w):
		return "29 isn't enough"
	w.opinions[Vector2i(bree.id, pc.id)] = Doors.DOOR_REGARD
	if not _steps_in(w):
		return "Bree at 30: her door is open"
	if Doors.door_words(w, defs, _hut(w, BREE_HUT), pc) != "Open to you: Bree thinks well of you.":
		return "the words: %s" % Doors.door_words(w, defs, _hut(w, BREE_HUT), pc)
	# One of the household is enough: Orrin's regard opens Bree's hut too.
	w.opinions[Vector2i(bree.id, pc.id)] = 0.0
	w.opinions[Vector2i(_who(w, "Orrin").id, pc.id)] = 40.0
	if not _steps_in(w):
		return "Orrin thinking well of you opens his household's doors"
	pc.needs["rest"] = 40.0
	if Commands.sleep_refusal(w, defs) != "":
		return "and you may sleep there: %s" % Commands.sleep_refusal(w, defs)
	return _problems(w)


func a_friend_opens_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	Social.form(w, "friend", bree.id, pc.id)
	w.opinions[Vector2i(bree.id, pc.id)] = 5.0
	if not _steps_in(w):
		return "a friend's door is open whatever the regard"
	if Doors.door_words(w, defs, _hut(w, BREE_HUT), pc) != "Open to you: Bree is your friend.":
		return "the words: %s" % Doors.door_words(w, defs, _hut(w, BREE_HUT), pc)
	return _problems(w)


func living_there_opens_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := _hut(w, Vector2i(46, 124))
	if Doors.door(w, defs, home, pc).why != "home":
		return "your own home's hut is yours (no bed of your own): %s" % [Doors.door(w, defs, home, pc)]
	Moving.move(w, defs, pc, "brackenford", "a check")
	if not _steps_in(w):
		return "living in Brackenford, its huts are yours"
	if Doors.door(w, defs, home, pc).why == "home":
		return "moved away, the homestead's huts are its household's (Hale, a friend, keeps the door open): %s" % [Doors.door(w, defs, home, pc)]
	# A homeless sleeper's own lean-to is theirs: the bed is what makes it home.
	var wild := Vector2i(120, 150)
	var lt := w.add_structure(defs, "lean_to", wild, 5.0)
	var f := _traveller(w, wild + Vector2i(-2, 0))
	f.bed = wild
	if Doors.household(w, defs, lt) != Doors.BED + str(f.id) or Doors.door(w, defs, lt, f).why != "home":
		return "a homeless sleeper's lean-to is theirs: %s %s" % [Doors.household(w, defs, lt), Doors.door(w, defs, lt, f)]
	if not Doors.is_shut(w, defs, lt, pc):
		return "and shut to a stranger"
	if Doors.shut_words(w, defs, lt) != "The door's shut: that's Floris's lean-to.":
		return "whose: %s" % Doors.shut_words(w, defs, lt)
	return _problems(w)


func a_guests_door_opens_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hut := _hut(w, BREE_HUT)
	hut["guests"] = 1   # (the player can't open Brackenford's doors; a household could, by hospitality's rules)
	if not _steps_in(w):
		return "a dwelling left open to guests is open to a traveller in peace"
	if Doors.door_words(w, defs, hut, pc) != "Open to you: left open to travellers.":
		return "the words: %s" % Doors.door_words(w, defs, hut, pc)
	pc.hostile = true
	if not Doors.is_shut(w, defs, hut, pc):
		return "but not to someone who comes in anger"
	pc.hostile = false
	return _problems(w)


func a_deserted_village_is_open() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for m in Doors.members(w, "brackenford"):
		Moving.move(w, defs, m, "homestead", "a check")
		m.bed = null
	var hut := _hut(w, BREE_HUT)
	if Doors.household(w, defs, hut) != "" or Doors.door(w, defs, hut, pc).why != "nobody":
		return "nobody lives at Brackenford: its huts are nobody's: %s" % [Doors.door(w, defs, hut, pc)]
	if not _steps_in(w):
		return "and open"
	pc.needs["rest"] = 40.0
	if Commands.sleep_refusal(w, defs) != "":
		return "and may be slept in: %s" % Commands.sleep_refusal(w, defs)
	if Doors.door_words(w, defs, hut, pc) != "Nobody lives here: the door is open.":
		return "the words: %s" % Doors.door_words(w, defs, hut, pc)
	return _problems(w)


# --- Could I stay the night? ------------------------------------------------------------------------

func _row(w: World, target) -> Array:
	for o in Requests.options(w, defs, w.pc_entity(), target):
		if o[0] == "ask_stay":
			return o
	return []


func _beside_bree(w: World) -> void:
	var bree = _who(w, "Bree")
	bree.action = null
	bree.pos = Places.free_beside(w, Rect2i(_west_door(w, _hut(w, BREE_HUT)), Vector2i.ONE), bree.pos)
	_put(w, _west_door(w, _hut(w, BREE_HUT)))
	bree.pos = Places.free_beside(w, Rect2i(w.pc_entity().pos, Vector2i.ONE), w.pc_entity().pos)


func ask_stay_is_offered_and_says_whats_missing() -> String:
	var w := _world(19)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 5.0
	var row := _row(w, bree)
	if row.is_empty() or row[1] != "Could I stay the night?":
		return "the Talk sheet offers it: %s" % [row]
	if not String(row[2]).contains("regard 5, needs 10"):
		return "under regard 10, refused, and says so: %s" % row[2]
	w.opinions[Vector2i(bree.id, pc.id)] = 12.0
	if _row(w, bree)[2] != "":
		return "at 12 it can be asked: %s" % _row(w, bree)[2]
	w.opinions[Vector2i(bree.id, pc.id)] = 35.0
	if not String(_row(w, bree)[2]).begins_with("No need to ask: Bree thinks well of you"):
		return "an open door needs no asking: %s" % _row(w, bree)[2]
	if not _row(w, _who(w, "Hale")).is_empty():
		return "not offered to your own household"
	_beside_bree(w)
	w.opinions[Vector2i(bree.id, pc.id)] = 5.0
	var why := _go(w, {"type": "ask_stay", "of": bree.id})
	if not why.contains("needs 10") or pc.ai.has("let_in"):
		return "asked anyway, it is refused with the reason: %s" % why
	return _problems(w)


func ask_stay_yes_lets_you_in_until_noon() -> String:
	for attempt in 20:
		var w := _world(19, 3 + attempt)
		var pc := w.pc_entity()
		var bree = _who(w, "Bree")
		w.opinions[Vector2i(bree.id, pc.id)] = 12.0
		for j in attempt:
			w.rng.randf()   # (each evening a different roll)
		_beside_bree(w)
		var at := w.time
		if _go(w, {"type": "ask", "of": bree.id, "request": "ask_stay"}) != "":
			return "asked through the Talk sheet's ask"
		if String(_last_reply(w).get("kind", "")) != "agreed":
			continue   # a "not tonight": another evening
		var let: Dictionary = pc.ai.get("let_in", {})
		var noon := (Clock.day(at) + 1) * Clock.DAY + 12 * Clock.HOUR
		if String(let.get("place", "")) != "brackenford" or int(let.get("until", 0)) != noon or int(let.get("by", -1)) != bree.id:
			return "let in to Brackenford until tomorrow's noon, by Bree: %s" % [let]
		if w.events.filter(func(ev): return ev.kind == "let_in").size() != 1:
			return "recorded"
		if not _steps_in(w):
			return "Bree's door is open to you now"
		pc.needs["rest"] = 40.0
		if Commands.sleep_refusal(w, defs) != "":
			return "and you may sleep there: %s" % Commands.sleep_refusal(w, defs)
		if not Doors.is_dwelling(defs, _hut(w, ORRIN_HUT)) or Doors.is_shut(w, defs, _hut(w, ORRIN_HUT), pc):
			return "every hut of the household: Orrin's too"
		if not Doors.door_words(w, defs, _hut(w, BREE_HUT), pc).begins_with("Open to you: Bree asked you in, until noon tomorrow"):
			return "the words: %s" % Doors.door_words(w, defs, _hut(w, BREE_HUT), pc)
		if not String(_row(w, bree)[2]).begins_with("You're asked in already"):
			return "asked in, the row says so: %s" % _row(w, bree)[2]
		# Asked before dawn, the night is the one under way: today's noon.
		if Doors.stay_until(Clock.day(at) * Clock.DAY + 3 * Clock.HOUR) != Clock.day(at) * Clock.DAY + 12 * Clock.HOUR:
			return "at 03:00, until noon today"
		# Noon comes: shut again; inside, you can still walk out, not sleep.
		w.time = noon - Clock.MINUTE
		if Doors.is_shut(w, defs, _hut(w, BREE_HUT), pc):
			return "open until noon"
		w.time = noon
		if not Doors.is_shut(w, defs, _hut(w, BREE_HUT), pc):
			return "shut at noon"
		var inside := _rect(_hut(w, BREE_HUT)).position + Vector2i(0, 1)
		_put(w, inside)
		pc.needs["rest"] = 40.0
		if Commands.sleep_refusal(w, defs) == "":
			return "the stay over, no sleeping there"
		var out := _pad(w, -1, 0)
		if out[0] != "" or _rect(_hut(w, BREE_HUT)).has_point(out[1]):
			return "but walking out is fine: %s" % [out]
		if _steps_in(w):
			return "nor back in"
		return _problems(w)
	return "Bree never said yes in 20 evenings at regard 12 (a 56% chance each)"


func ask_stay_no_rests_a_day() -> String:
	for attempt in 30:
		var w := _world(19, 3 + attempt)
		var pc := w.pc_entity()
		var bree = _who(w, "Bree")
		w.opinions[Vector2i(bree.id, pc.id)] = 10.0
		for j in attempt:
			w.rng.randf()   # (each evening a different roll)
		_beside_bree(w)
		_go(w, {"type": "ask_stay", "of": bree.id})
		if String(_last_reply(w).get("kind", "")) != "declined":
			continue
		if pc.ai.has("let_in"):
			return "a no lets nobody in"
		if not _last_reply(w).text.contains("Not tonight"):
			return "the words: %s" % _last_reply(w).text
		if not String(_row(w, bree)[2]).begins_with("Bree has said not tonight"):
			return "can't be asked again at once: %s" % _row(w, bree)[2]
		var n := w.events.size()
		if not _go(w, {"type": "ask_stay", "of": bree.id}).begins_with("Bree has said not tonight") or w.events.size() != n:
			return "asking again is refused, no roll"
		w.time += Clock.DAY
		if _row(w, bree)[2] != "":
			return "a day later it can be asked: %s" % _row(w, bree)[2]
		if not Doors.is_shut(w, defs, _hut(w, BREE_HUT), pc):
			return "the door stayed shut"
		return _problems(w)
	return "Bree never said no in 30 evenings at regard 10 (a 45% chance each)"


func no_free_bed_no_stay() -> String:
	var w := _world(19)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 20.0
	var area := Places.area(w, "brackenford")
	var place_id: int = w.place_ids["brackenford"]
	var k := 0
	while Places.free_bed(w, defs, area).x >= 0 and k < 60:
		var e := _traveller(w, area.get_center())
		e.name = "Lodger%d" % k
		e.bed = Places.free_bed(w, defs, area)
		Social.form(w, "home", e.id, place_id)
		w._home_cache.clear()
		k += 1
	if not String(_row(w, bree)[2]).begins_with("There's no bed free at Brackenford"):
		return "every bed taken: %s" % _row(w, bree)[2]
	return ""


# --- villagers ----------------------------------------------------------------------------------------

## Winter night at Brackenford, the huts' hearths lit, a cold, tired homeless traveller among
## them: they warm and sleep by a fire outside, never inside a hut shut to them.
func a_homeless_traveller_never_warms_in_a_shut_hut() -> String:
	var w := _world(21, 3 * int(defs.config.calendar.season_days) + 2)   # winter
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	for s in w.structures:
		if Doors.is_dwelling(defs, s) and area.has_point(Vector2i(s.pos[0], s.pos[1])):
			s["fuel"] = 30.0
	w.index_structures(defs)
	_put(w, area.get_center() + Vector2i(0, 6))
	var f := _traveller(w, area.get_center() + Vector2i(-2, 5), 30.0)
	f.needs["warmth"] = 30.0
	var spot := Places.warm_spot(w, defs, f, Rect2i())
	var at = w.dwelling_at(spot)
	if at != null and Doors.is_shut(w, defs, at, f):
		return "the warm spot for a homeless traveller isn't inside a shut hut: %s" % spot
	# Somebody there thinking well of them: a lit hut is where they'd warm (so the door is what kept them out).
	w.opinions[Vector2i(_who(w, "Bree").id, f.id)] = 40.0
	var open_spot := Places.warm_spot(w, defs, f, Rect2i())
	if w.dwelling_at(open_spot) == null:
		return "welcome, they'd warm in a lit hut: %s" % open_spot
	w.opinions[Vector2i(_who(w, "Bree").id, f.id)] = 0.0
	for i in 48:
		Sim.run(w, defs, 10 * Clock.MINUTE)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		var bad := _inside_shut(w, [f])
		if bad != "":
			return bad
	return _problems(w)


func a_traveller_walks_round_not_through() -> String:
	var w := _world()
	var hut := _hut(w, BREE_HUT)
	var r := _rect(hut)
	var from := _west_door(w, hut)
	var to := Vector2i(r.end.x, from.y)
	_put(w, from + Vector2i(-6, 0))
	var f := _traveller(w, from, 95.0)
	if _go(w, {"type": "walk_to", "x": to.x, "y": to.y, "who": f.id, "ai": true}) != "":
		return "a villager's route past the hut is planned"
	for p in f.action.path:
		if r.has_point(Vector2i(p[0], p[1])):
			return "round it: %s" % [f.action.path]
	if _go(w, {"type": "walk_to", "x": r.position.x + 1, "y": r.position.y + 1, "who": f.id, "ai": true}) == "":
		return "nor may a villager's route end in it"
	return _problems(w)


func a_trader_staying_in_a_village_stays_out_of_its_huts() -> String:
	var w := _world(17)
	Far.ensure(w, defs)
	var p = w.far.places[0]
	p["people"] = maxi(4, int(p.get("people", 4)))
	Far._arrive(w, defs, p)
	var tr = Far.trader(w)
	if tr == null:
		return "a trader came"
	var stops: Array = tr.ai.trader.stops
	var at := stops.find("brackenford")
	if at < 0:
		return "the round calls at Brackenford: %s" % [stops]
	tr.ai.trader.at = at
	var area := Places.area(w, "brackenford")
	tr.pos = area.get_center() + Vector2i(0, 5)
	Far._reach(w, defs, tr)
	tr.needs["rest"] = 45.0
	_put(w, area.get_center() + Vector2i(1, 6))
	var slept := false
	for i in 30:
		_run(w, 30 * Clock.MINUTE)
		if tr.action != null and tr.action.type == "sleep":
			slept = true
		var bad := _inside_shut(w, [tr])
		if bad != "":
			return bad
	if not slept:
		return "the trader slept the night there (outside)"
	return _problems(w)


## 0.45 kept: a traveller at the player's homestead, with a hut left open to guests, sleeps in it.
func guests_still_sleep_in_an_open_hut() -> String:
	var w := _world(20)
	var pc := w.pc_entity()
	var hut2 := w.add_structure(defs, "hut", HUT2_AT, 10.0)
	load("res://sim/systems/trouble.gd").place_entity(w, "homestead").ai["head"] = pc.id   # (0.97: a world begins by joining; only the head opens a village's huts to guests)
	var why := _go(w, {"type": "set_open", "structure": int(hut2.id), "key": "guests", "on": true})
	if why != "":
		return "the player, its head, opens their hut: %s" % why
	var home := Places.area(w, "homestead")
	_put(w, home.get_center())
	var f := _traveller(w, home.get_center() + Vector2i(-3, 3))
	f.ai["visit"] = [home.position.x, home.position.y, home.size.x, home.size.y]
	_run(w, 4 * Clock.HOUR)
	if f.action == null or f.action.type != "sleep" or not _rect(hut2).has_point(f.pos):
		return "the traveller sleeps in the open hut: at %s doing %s" % [f.pos, f.action]
	if _inside_shut(w, [f]) != "":
		return "an open door isn't shut"
	if Doors.door(w, defs, _hut(w, Vector2i(46, 124)), f).open:
		return "the homestead's other hut stays shut to them"
	return _problems(w)


## Someone inside a shut dwelling who wants to sleep (a world from before doors) goes out to.
func someone_inside_a_shut_hut_goes_out_to_sleep() -> String:
	var w := _world(22)
	var hut := _hut(w, BREE_HUT)
	var r := _rect(hut)
	_put(w, r.position + Vector2i(1, 5))
	var f := _traveller(w, r.position + Vector2i(2, 1), 20.0)
	var slept_out := false
	for i in 24:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		if f.action != null and f.action.type == "sleep":
			if r.has_point(f.pos):
				return "asleep inside the shut hut at %s" % f.pos
			slept_out = true
			break
	if not slept_out:
		return "they went out and slept: at %s doing %s" % [f.pos, f.action]
	return _problems(w)


# --- the world -------------------------------------------------------------------------------------

func a_reload_continues_exactly() -> String:
	var w := _world(19)
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	w.opinions[Vector2i(bree.id, pc.id)] = 15.0
	_beside_bree(w)
	_go(w, {"type": "ask_stay", "of": bree.id})
	var area := Places.area(w, "brackenford")
	_traveller(w, area.get_center() + Vector2i(-2, 5), 35.0)
	_run(w, 2 * Clock.HOUR)
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	if w2 == null:
		return "load: %s" % [r]
	w2._defs = defs
	w2.checks = true
	if _form(w) != _form(w2):
		var a := _form(w)
		var b := _form(w2)
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "the save form round-trips (let_in, asked_stay): ...%s... vs ...%s..." % [a.substr(maxi(0, i - 200), 300), b.substr(maxi(0, i - 200), 300)]
	if pc.ai.has("let_in") and not w2.pc_entity().ai.has("let_in"):
		return "let_in rides on the player"
	_run(w, 12 * Clock.HOUR)
	_run(w2, 12 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "the reloaded world went differently"
	return _problems(w2)
