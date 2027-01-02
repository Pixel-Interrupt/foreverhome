extends SceneTree
## 1.7: what maps are good for: a village uses what its watchtower shows (tower_maps_used), and nobody believes or
## passes on a false rumour about ground they know (maps_stop_rumours); and a rumoured ruin can be gone to, true or
## false, by the player and by villagers (explore_rumours). tests/test_maps170.py runs it; the Explore sheet:
## ui_explore170_check.gd.
##   godot --headless --path game --script res://tools/check_maps170.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Carto := preload("res://sim/systems/cartography.gd")
const Land := preload("res://sim/systems/land.gd")
const Work := preload("res://sim/systems/work.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Whereabouts := preload("res://sim/systems/whereabouts.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Tales := preload("res://sim/systems/tales.gd")
const News := preload("res://sim/systems/news.gd")
const Explore := preload("res://sim/systems/explore.gd")
const ExploreTrip := preload("res://sim/systems/explore_trip.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Children := preload("res://sim/systems/children.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")

const PID := "brackenford"
const CHECKS := ["foragers_go_to_ground_on_the_tower", "the_day_counts_it_too", "traders_know_the_villages_it_shows", "they_know_the_way_by_it",
		"nobody_believes_what_the_map_disproves", "posting_ends_the_false_ones", "true_ones_are_never_disbelieved", "a_look_there_ends_it",
		"the_list_has_the_rumours_untold_apart", "a_false_one_is_found_out_by_going", "a_true_one_is_searched", "villagers_go_after_rumours_too", "left_alone", "cheap"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in CHECKS:
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "it stopped part way"   # (a script error returns nothing)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world() -> Variant:
	var w = Walk.world(defs, "fresh")
	w._defs = defs
	return w


func _made(seed := 7) -> World:
	var w := World.new()
	w.found(defs, seed, "2026-11-19T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	return w


func _folk(w, pid: String) -> Array:
	return Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive and m.id != w.pc and not Children.is_child(m))


## A watchtower at `pid` with a map posted on it that shows the squares `f` (a Callable of a square's middle) says.
func _tower(w, pid: String, f: Callable) -> Dictionary:
	var s = Carto.tower_at(w, defs, Places.area(w, pid))
	if s == null:
		var at: Vector2i = Priorities.site_for(w, defs, Places.area(w, pid), "watchtower")
		if at.x < 0:
			return {}
		s = w.add_structure(defs, "watchtower", at)
	_post(w, s, pid, f)
	return s


func _key(w, pid: String, f: Callable) -> String:
	var b := Maps.blank(Maps.sq_w(w.map) * Maps.sq_h(w.map))
	for y in Maps.sq_h(w.map):
		for x in Maps.sq_w(w.map):
			if f.call(Vector2i(x * Maps.SQ + Maps.SQ / 2, y * Maps.SQ + Maps.SQ / 2)):
				Maps.set_bit(b, y * Maps.sq_w(w.map) + x)
	return "%s:w:%s:%dx%d:%s" % [Maps.KIND, Places.label(w, pid), Maps.sq_w(w.map), Maps.sq_h(w.map), b.hex_encode()]


## Posted as anyone posts one: carried to the tower's foot by one of the village, and used up.
func _post(w, s: Dictionary, pid: String, f: Callable) -> void:
	var e = _folk(w, pid)[0]
	var key := _key(w, pid, f)
	Inventory.add(e.inventory, Maps.ITEM, 1, 0.0, 0, Inventory.NO_EN, key)
	w.ledger_change(Maps.ITEM, 1)
	var was = e.pos
	e.pos = Places.beside(w, defs, s, Places.area(w, pid).get_center())
	Carto.post(w, defs, e, s, key)
	e.pos = was


## The whole reach of `pid` picked thin for `p`.
func _pick_thin(w, pid: String, p: String) -> void:
	var r: Rect2i = Land.reach_rect(w, pid)
	for y in range(r.position.y, r.end.y, 16):
		for x in range(r.position.x, r.end.x + 16, 16):
			var c := Land.cell_of(w, defs, Vector2i(mini(x, r.end.x - 1), y))
			Land.draw(w, defs, p, c, 400.0 * maxf(0.1, Land.bears(w, defs, p, c)))


func _false_site(w, at: Vector2i) -> Dictionary:
	return {"k": "site", "p": News._nearest_place(w, at), "t": w.time, "s": "ruin", "x": at.x, "y": at.y, "f": 1}


func _carries(e, it: Dictionary) -> bool:
	return News.knows(e, News.key(it))


## Open ground `d` tiles or so from the middle of `pid`, past its reach, nobody's own ground.
func _spot(w, pid: String, lo := 45, hi := 58) -> Vector2i:
	var c: Vector2i = Places.area(w, pid).get_center()
	var reach: Rect2i = Land.reach_rect(w, pid)
	for d in range(lo, hi):
		for k in 24:
			var p := c + Vector2i((Vector2.from_angle(TAU * k / 24.0) * d).round())
			if w.map.in_bounds(p) and w.map.walkable(p) and not reach.has_point(p) and w.map.place_at(p).is_empty() and w.structure_at(p) == null and not Explore.seen(w, defs, p) \
					and Explore.sites(w, defs).all(func(s): return (Explore.centre(defs, s) - p).length() > 12):
				return p
	return Vector2i(-1, -1)


# --- tower_maps_used ------------------------------------------------------------------------------

## The berries of a village's reach picked thin: with a map on the tower that shows more further out, a forager goes
## there, past the reach; without it, or with one that shows none of it, they make do.
func foragers_go_to_ground_on_the_tower():
	var tried := []
	for pid in [PID, "ashby", "eastmere"]:
		var w = _world()
		if not w.place_ids.has(pid) or _folk(w, pid).is_empty():
			continue
		var who = _folk(w, pid)[0]
		var from: Vector2i = Places.area(w, pid).get_center()
		var reach: Rect2i = Land.reach_rect(w, pid)
		for p in ["forage_berries", "hunt_small_game", "catch_fish", "cut_thatch"]:
			if not defs.has("processes", p) or not Land.wild(defs, p):
				continue
			_pick_thin(w, pid, p)
			var tag: String = Land.spec(defs, p)[0]
			var before: Vector2i = AI._nearest_tag_spot(w, defs, from, tag, p, who)
			if before.x >= 0 and not reach.grow(1).has_point(before):
				return "%s: with no map, %s already sends them past their reach" % [pid, p]
			if _tower(w, pid, func(c): return reach.has_point(c)).is_empty():
				return "no room for a watchtower at %s" % pid
			if AI._nearest_tag_spot(w, defs, from, tag, p, who) != before:
				return "%s: a map of their own ground changed where they go for %s" % [pid, p]
			_post(w, Carto.tower_at(w, defs, Places.area(w, pid)), pid, func(c): return (c - from).length() < 90)
			var after: Vector2i = AI._nearest_tag_spot(w, defs, from, tag, p, who)
			tried.append("%s %s %s -> %s" % [pid, p, before, after])
			if after != before and after.x >= 0 and not reach.has_point(after):
				if Land.mult_at(w, defs, p, after) <= (Land.mult_at(w, defs, p, before) if before.x >= 0 else 0.0):
					return "the ground they go to is no better"
				if (after - from).length() > 100:
					return "it's %d tiles off" % (after - from).length()
				print("  %s" % tried[-1])
				return ""
	return "nobody went past their reach: %s" % [tried]


## By the day: the same village's yield and supply are better for the map, and no worse for anybody.
func the_day_counts_it_too():
	var w = _world()
	var p := "forage_berries"
	var bad := []
	for pid in [PID, "ashby", "eastmere"]:
		if not w.place_ids.has(pid) or _folk(w, pid).is_empty():
			continue
		_pick_thin(w, pid, p)
		var place: Dictionary = w.map.places.filter(func(q): return String(q.id) == pid)[0]
		var pe = w.entities[int(w.place_ids[pid])]
		var y0: float = Land.abstract_yield(w, defs, pid, p)
		var s0 := int(Chronicle._supply_for(w, defs, place).get(p, 0))
		pe.ai.erase(Land.DAY_KEY)
		var c0: Vector2i = Places.area(w, pid).get_center()
		_tower(w, pid, func(c): return (c - c0).length() < 90)
		var y1: float = Land.abstract_yield(w, defs, pid, p)
		var s1 := int(Chronicle._supply_for(w, defs, place).get(p, 0))
		if s1 != int(Chronicle._supply_of(w, defs, place, p).get(p, 0)):
			return "two counts of the supply"
		print("  %s: berries a round %.2f -> %.2f, a day's supply %d -> %d" % [pid, y0, y1, s0, s1])
		if y1 < y0 - 0.001 or s1 < s0:
			return "%s is worse off for its map" % pid
		if y1 > y0 * 1.1 and s1 > s0:
			return ""
		bad.append(pid)
	return "no village gains by its map: %s" % [bad]


## Of the villages past a trader's round, one on the tower's map is gone to when it is worth the way; one that isn't
## is not.
func traders_know_the_villages_it_shows():
	var w = _made()
	for pid in w.place_ids:
		if _folk(w, String(pid)).is_empty():
			continue
		var ms: Array = Rounds.markets(w, defs)
		var mine := ms.filter(func(m): return String(m.id) == String(pid))
		if mine.is_empty():
			continue
		var m: Dictionary = mine[0]
		Rounds.aways(w, m, ms)
		for o in ms:
			var d := float(m.away.get(String(o.id), INF))
			if d <= Rounds.REACH + 1.0 or d > Rounds.FAR_REACH:
				continue
			o["spare"] = 50
			var only := [m, o]
			m["want"] = {"k": "remedy", "n": 5}
			if Rounds.target(m, "remedy", only) != "":
				return "%s is %d off and gone to with no map of it" % [o.id, d]
			var there: Vector2i = Places.area(w, String(o.id)).get_center()
			if _tower(w, String(pid), func(c): return Rect2i(c - Vector2i(8, 8), Vector2i(16, 16)).has_point(there)).is_empty():
				break
			Rounds.aways(w, m, ms)
			if Rounds.target(m, "remedy", only) != String(o.id):
				return "%s is on the map, %d off, and nobody goes" % [o.id, d]
			print("  %s's traders go to %s, %d tiles by the way there is" % [pid, o.id, d])
			return ""
	return "no two villages a long way apart"


func they_know_the_way_by_it():
	var w = _made()
	for pid in w.place_ids:
		var folk := _folk(w, String(pid))
		if folk.size() < 2:
			continue
		var knows := Whereabouts.ways_of(w, folk[0])
		for o in w.place_ids:
			if String(o) == String(pid) or String(o) in knows or Places.is_group_home(String(o)) or _folk(w, String(o)).is_empty():
				continue
			var there: Vector2i = Places.area(w, String(o)).get_center()
			if _tower(w, String(pid), func(c): return Rect2i(c - Vector2i(8, 8), Vector2i(16, 16)).has_point(there)).is_empty():
				break
			w.time += 60
			if not Whereabouts.knows_way(w, folk[1], String(o)):
				return "%s is on %s's tower and its people don't know the way" % [o, pid]
			return "" if String(o) in Whereabouts.ways_of(w, folk[0]) else "it isn't among the places they'd tell of"
	return "every village knows every other"


# --- maps_stop_rumours ----------------------------------------------------------------------------

## Told of a ruin where the tower's map shows none: nobody of the village takes it in, and nobody passes it on;
## those of a village without the map do.
func nobody_believes_what_the_map_disproves():
	var w = _world()
	var at := _spot(w, PID)
	if at.x < 0:
		return "no spot"
	for e in w.living_people():
		e.skills["social"] = 0.0   # (so nobody sees through it by themselves)
	var folk := _folk(w, PID)
	for it in [_false_site(w, at), {"k": "ore", "p": News._nearest_place(w, at), "t": w.time, "x": at.x, "y": at.y, "f": 1}]:
		if not News.learn(w, folk[0], it) or not _carries(folk[0], it):
			return "with no map they should have believed the %s" % it.k
		folk[0].ai["news"] = []
	_tower(w, PID, func(c): return Rect2i(c - Vector2i(8, 8), Vector2i(16, 16)).has_point(at))
	for it in [_false_site(w, at), {"k": "ore", "p": News._nearest_place(w, at), "t": w.time, "x": at.x, "y": at.y, "f": 1}]:
		for e in folk:
			if News.learn(w, e, it) or _carries(e, it):
				return "%s believes the %s on ground the tower shows" % [e.name, it.k]
	# one who has been there themselves, of a village with no tower
	var other = w.place_ids.keys().filter(func(p): return String(p) != PID and not _folk(w, String(p)).is_empty() and not Places.is_group_home(String(p)))[0]
	var far = _folk(w, String(other))[0]
	if not News.learn(w, far, _false_site(w, at)):
		return "somebody of %s, who knows nothing of it, wouldn't believe it" % other
	far.ai["news"] = []
	Maps.been(w, [far], at)
	return "" if not News.learn(w, far, _false_site(w, at)) else "%s has been there and believes it" % far.name


## They all carry it; a map that shows the ground is posted: it is gone from every one of them, and the true news
## they carry isn't.
func posting_ends_the_false_ones():
	var w = _world()
	var at := _spot(w, PID)
	var folk := _folk(w, PID)
	var it := _false_site(w, at)
	var real = Explore.sites(w, defs)[0]
	var true_one: Dictionary = Explore.piece(w, defs, real)
	for e in folk:
		e.skills["social"] = 0.0
		News.learn(w, e, it)
		News.learn(w, e, true_one)
	if not folk.all(func(e): return _carries(e, it)):
		return "they should all carry it"
	_tower(w, PID, func(_c): return true)
	for e in folk:
		if _carries(e, it):
			return "%s still carries it" % e.name
		if not _carries(e, true_one):
			return "%s has lost the true one" % e.name
	return ""


func true_ones_are_never_disbelieved():
	var w = _world()
	_tower(w, PID, func(_c): return true)
	var n := 0
	for s in Explore.sites(w, defs):
		for e in _folk(w, PID):
			if Tales.disproved(w, defs, e, Explore.piece(w, defs, s)):
				return "a true one disbelieved"
			n += 1
	for o in Tales.deposits(w, defs).slice(0, 10):
		if Tales.disproved(w, defs, _folk(w, PID)[0], {"k": "ore", "x": o.x, "y": o.y, "t": w.time}):
			return "true ore disbelieved"
	return "" if n > 0 else "no sites"


## A village that only hears that somebody looked and found nothing stops believing it.
func a_look_there_ends_it():
	var w = _world()
	var at := _spot(w, PID)
	var e = _folk(w, PID)[0]
	e.skills["social"] = 0.0
	var it := _false_site(w, at)
	News.learn(w, e, it)
	News.learn(w, e, {"k": "trip", "p": "ashby", "t": w.time, "a": _folk(w, PID)[1].id, "nm": "Somebody", "s": "nothing", "n": 1, "o": "explore", "wn": "ruin", "x": at.x, "y": at.y})
	if _carries(e, it):
		return "told that there was nothing there, they still carry it"
	return "" if not News.learn(w, e, it) else "and believe it again the next time"


# --- explore_rumours ------------------------------------------------------------------------------

## A true and a false ruin, both only heard of, and both listed: the same kind of row, in the same words, with
## nothing on either that the other hasn't. A band can be set to both, and on patrol too.
func the_list_has_the_rumours_untold_apart():
	var w = _world()
	var pc = w.pc_entity()
	pc.skills["social"] = 0.0
	var at := _spot(w, PID)
	var real = null
	for s in Explore.sites(w, defs):
		if String(s.type) == "ruin" and not Explore.site_seen(w, defs, s):
			real = s
	if real == null:
		for s in Explore.sites(w, defs):
			if not Explore.site_seen(w, defs, s):
				real = s
	if real == null:
		return "every ruin is seen"
	var fake := _false_site(w, at)
	fake["s"] = String(real.type)
	News.learn(w, pc, Explore.piece(w, defs, real))
	News.learn(w, pc, fake)
	Explore.look(w, defs)
	for k in ["explore", "patrol"]:
		var rows := Trip.targets(w, defs, pc, k).filter(func(t): return t.has("rumour"))
		var rt := rows.filter(func(t): return String(t.to) in ["ruin:%d" % int(real.id), "site:%d" % int(real.id)])
		var rf := rows.filter(func(t): return String(t.to) == "tale:%d,%d" % [at.x, at.y])
		if rt.size() != 1 or rf.size() != 1:
			return "%s: %d rows of the true one, %d of the false" % [k, rt.size(), rf.size()]
		if String(rt[0].nm) != String(rf[0].nm) or rt[0].has("left") or rf[0].has("left"):
			return "%s: told apart: %s, %s" % [k, rt[0], rf[0]]
		for key in rt[0]:
			if not rf[0].has(key) and k == "explore":
				return "the false one's row has no %s" % key
		if Trip.set_refusal(w, defs, pc, k, String(rf[0].to)) != Trip.set_refusal(w, defs, pc, k, String(rt[0].to)):
			return "one can be gone to and the other not: %s" % Trip.set_refusal(w, defs, pc, k, String(rf[0].to))
	# somebody else picks the true one over: the player can't know, so it is still on the list
	real["searched"] = 99
	if not Trip.targets(w, defs, pc, "explore").any(func(t): return String(t.to) == "ruin:%d" % int(real.id) and t.has("rumour") and not t.has("left")):
		return "the true one left the list when somebody else had searched it"
	return ""


func a_false_one_is_found_out_by_going():
	var w = _world()
	var pc = w.pc_entity()
	pc.skills["social"] = 0.0
	var at := _spot(w, Places.home_id(w, pc))
	var it := _false_site(w, at)
	News.learn(w, pc, it)
	Explore.look(w, defs)
	if not Tales.unseen(w).any(func(r): return int(r[0]) == at.x and int(r[1]) == at.y):
		return "it isn't noted"
	var to := "tale:%d,%d" % [at.x, at.y]
	var why := Trip.set_trip(w, defs, pc, "explore", to)
	if why != "":
		return "can't be set: " + why
	why = Trip.set_out(w, defs, pc)
	if why != "":
		return "can't set out: " + why
	var n0: int = w.events.size()
	var g = Trip.band_of(w, pc)
	var tr: Dictionary = Trip.state(g)
	pc.pos = Vector2i(int(tr.x), int(tr.y))
	Explore.look(w, defs)
	for i in 5:
		Sim.run(w, defs, 60)
	var over: Array = w.events.slice(n0).filter(func(ev): return ev.kind == "trip_over")
	if over.size() != 1 or String(over[0].data.outcome) != "nothing":
		return "the trip's end: %s" % [over]
	if w.events.slice(n0).any(func(ev): return ev.kind == "tale_false"):
		return "told twice that it was only a tale"
	print("  " + EventText.sentence(over[0], w, defs))
	if _carries(pc, it) or not Tales.unseen(w).is_empty() and Tales.unseen(w).any(func(r): return int(r[0]) == at.x and int(r[1]) == at.y):
		return "it is still on their list"
	if Trip.targets(w, defs, pc, "explore").any(func(t): return String(t.to) == to):
		return "it can still be gone to"
	News.learn(w, pc, it)
	return "" if not _carries(pc, it) else "told again, they believe it again"


func a_true_one_is_searched():
	var w = _world()
	var pc = w.pc_entity()
	var real = null
	for s in Explore.sites(w, defs):
		if not Explore.site_seen(w, defs, s):
			real = s
			break
	News.learn(w, pc, Explore.piece(w, defs, real))
	Explore.look(w, defs)
	var why := Trip.set_trip(w, defs, pc, "explore", "ruin:%d" % int(real.id))
	if why == "":
		why = Trip.set_out(w, defs, pc)
	if why != "":
		return why
	var tr: Dictionary = Trip.state(Trip.band_of(w, pc))
	pc.pos = Vector2i(int(tr.x), int(tr.y))
	Explore.look(w, defs)
	Sim.run(w, defs, 180)
	if Trip.band_of(w, pc) == null or String(Trip.state(Trip.band_of(w, pc)).get("stage", "")) != "there":
		return "they aren't at it"
	var rows := Trip.targets(w, defs, pc, "explore").filter(func(t): return String(t.to) == "ruin:%d" % int(real.id))
	return "" if rows.size() == 1 and rows[0].has("left") and not rows[0].has("rumour") else "seen, and still a rumour: %s" % [rows]


## A village's own band: told of a ruin that isn't there, nearer than any real one, its head goes after it, finds
## nothing, and the village stops believing it; word of it goes round.
func villagers_go_after_rumours_too():
	var w = _world()
	for pid in w.place_ids:
		if String(pid) == Places.home_id(w, w.pc_entity()) or Places.is_group_home(String(pid)) or _folk(w, String(pid)).size() < 2:
			continue
		var at := _spot(w, String(pid), 38, 58)
		if at.x < 0:
			continue
		var head = _folk(w, String(pid))[0]
		var it := _false_site(w, at)
		for e in _folk(w, String(pid)):
			e.skills["social"] = 0.0
			News.learn(w, e, it)
		var rows: Array = ExploreTrip.targets(w, defs, head)
		if not rows.any(func(t): return String(t.to) == "tale:%d,%d" % [at.x, at.y]):
			return "%s was told of it and it isn't among where they'd go: %s" % [head.name, rows]
		for s in Explore.sites(w, defs):
			s["searched"] = 99   # (the real ones picked over: this is the one left)
		var n0: int = w.events.size()
		var why := ExploreTrip.send(w, defs, head)
		if why != "":
			continue
		Sim.run(w, defs, 3 * Clock.DAY)
		var over: Array = w.events.slice(n0).filter(func(ev): return ev.kind == "trip_over" and String(ev.data.get("k", "")) == "explore")
		if over.is_empty() or String(over[0].data.outcome) != "nothing":
			return "%s's band: %s" % [pid, over]
		for e in _folk(w, String(pid)):
			if _carries(e, it):
				return "%s still believes it" % e.name
		print("  " + EventText.sentence(over[0], w, defs))
		return ""
	return "no village to send one"


# --- all of it ------------------------------------------------------------------------------------

## A made world left alone: two weeks, a tower with a map of all the land at two villages. Nobody of those carries a
## false rumour; others do. Nothing in the save is out of the ordinary.
func left_alone():
	var w := _made(11)
	var with := []
	for pid in w.place_ids:
		if with.size() < 2 and not _folk(w, String(pid)).is_empty() and not Places.is_group_home(String(pid)) and not _tower(w, String(pid), func(_c): return true).is_empty():
			with.append(String(pid))
	if with.size() < 2:
		return "no room for two towers"
	Sim.run(w, defs, 14 * Clock.DAY)
	var believed := 0
	for e in w.living_people():
		if e.id == w.pc:
			continue
		var tales: Array = e.ai.get("news", []).filter(func(it): return String(it.get("k", "")) in ["site", "ore"] and int(it.get("f", 0)) == 1)
		if Places.home_id(w, e) in with and not Children.is_child(e) and not tales.is_empty():
			return "%s of %s carries %s" % [e.name, Places.home_id(w, e), tales[0]]
		believed += tales.size()
	if believed == 0:
		return "no false rumour went round anywhere in two weeks"
	var got: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if got.get("world") == null:
		return "the save doesn't load: %s" % got.get("error", "")
	print("  false rumours believed elsewhere: %d" % believed)
	return ""


## What the tower costs: every village's lookups, cold, and then a forager's search with and without.
func cheap():
	var w := _made(11)
	var n := 0
	for pid in w.place_ids:
		if not Places.is_group_home(String(pid)) and not _tower(w, String(pid), func(_c): return true).is_empty():
			n += 1
	while Land.warm(w, defs):   # (as AI.prewarm does before play)
		pass
	for p in w.map.places:   # (what every day asks of every village anyway: its ground, its reach, its supply)
		Land.reach_rect(w, String(p.id))
		Chronicle._supply_for(w, defs, p)
	Carto._tower_key = []
	Land._tower_rows = {}
	Land._tower_supply = {}
	var worst := 0
	var all := 0
	for p in w.map.places:
		var t := Time.get_ticks_usec()
		Carto.shown(w, defs, String(p.id))
		Land.tower_supply(w, defs, p, {})
		var us := Time.get_ticks_usec() - t
		worst = maxi(worst, us)
		all += us
	var t1 := Time.get_ticks_usec()
	for i in 1000:
		Carto.shown(w, defs, String(w.map.places[i % w.map.places.size()].id))
	var per := (Time.get_ticks_usec() - t1) / 1000.0
	var again := 0
	Carto._tower_key = []   # (a new day, or something built)
	for p in w.map.places:
		var t2 := Time.get_ticks_usec()
		Carto.shown(w, defs, String(p.id))
		Land.tower_supply(w, defs, p, {})
		again = maxi(again, Time.get_ticks_usec() - t2)
	print("  a new day's look: %.2f ms at worst a village" % (again / 1000.0))
	if again > 2000:
		return "a new day's look is too dear"
	print("  %d towers: first look %.1f ms at worst a village, %.1f ms for all; after that %.1f us a look" % [n, worst / 1000.0, all / 1000.0, per])
	return "" if worst < 10000 and per < 100.0 else "too dear"
