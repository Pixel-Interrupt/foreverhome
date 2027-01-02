extends SceneTree
## Exploring (0.40, piece E; systems/explore.gd, ruins.gd): sites in the wilds holding plans,
## a map that fills in as the player walks, rumours that point the way. tests/test_explore.py
## runs it. `-- --export /abs/x.json` also loads a real world (an export) and reports on it.
##
## B's buildings (storehouse, granary, ...) are built in parallel: where one isn't in the
## data yet, this check stands a plain plan-gated definition in for it (and says so), so a
## site's plan finds can be tested either way. After the merge the real ones are used.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Plans := preload("res://sim/systems/plans.gd")
const News := preload("res://sim/systems/news.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")
const Minimap := preload("res://view/minimap.gd")
const UI := preload("res://view/ui_theme.gd")

const SITES := ["abandoned_farmstead", "hunters_lodge", "old_mill", "fallen_watchtower", "healers_hut", "masons_ruin", "cave"]
const B_PLANS := ["storehouse", "stone_storehouse", "granary", "stone_granary", "root_cellar", "smokehouse", "workshop", "infirmary", "watchtower"]

var defs: Defs
var failed := 0
var stand_ins := []
var frames := 0
var mm
var shot_world


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	for id in B_PLANS:   # B's buildings, until they are merged
		if not defs.has("structures", id):
			defs.by_kind["structures"][id] = {"id": id, "label": id.capitalize(), "footprint": [2, 2],
					"build": {"inputs": [], "labour_hours": 1.0, "plan": true}}
			stand_ins.append(id)
	if not stand_ins.is_empty():
		print("  (not in the data yet, stood in for this check: %s)" % ", ".join(stand_ins))
	for name in ["every_site_holds_a_building_plan", "sites_stand_on_open_ground_far_from_villages_and_can_be_reached",
			"an_old_world_gains_the_sites_once", "a_search_gives_the_sites_plan_by_the_last_at_latest",
			"a_known_plan_or_one_not_in_the_data_is_passed_over", "finds_by_weight_keep_the_ledger",
			"the_further_the_better", "the_player_sees_as_they_walk", "a_tower_sees_further",
			"a_new_world_knows_home_and_the_next_village", "an_old_world_knows_home_the_villages_and_the_roads",
			"the_explored_map_round_trips_exactly_and_stays_small", "rumours_of_sites_spread_and_point_the_way",
			"a_site_searched_out_is_no_longer_talked_of", "words_for_finds"]:
		_run(name)
	var args := Args.parse()
	if args.has("export"):
		_run_export(String(args.export))


func _run(name: String) -> void:
	var msg: String = call(name)
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


## The minimap is drawn over a few frames after the checks above.
func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		var w := _world()
		Explore.reveal(w, defs, Vector2i(200, 200), 30)
		var home = w.entities[w.homestead]
		home.ai["sites_heard"] = [int(_site(w, "old_mill").id)]
		mm = Minimap.new()
		mm.theme = UI.make()
		root.add_child(mm)
		mm.build(w, defs)
		mm.toggle()
		shot_world = w
	elif frames == 6:
		var ok: bool = mm.visible and mm._fog.texture != null and mm._fog.texture.get_size() == Vector2(Explore.cells_w(shot_world.map), Explore.cells_h(shot_world.map))
		_report("the_minimap_draws_with_fog", "" if ok else "the fog texture should be the explored cells")
		var before: String = mm._fog_s
		Explore.reveal(shot_world, defs, Vector2i(300, 40), 20)
		mm.refresh_fog()
		_report("the_minimap_fog_follows_the_walk", "" if mm._fog_s != before else "the fog should be made again when more is seen")
		_report("the_minimap_title_says_how_much_is_explored", "" if "explored" in String(mm._explored_words.text) else mm._title.text + " / " + mm._explored_words.text)   # 0.92: the share on its own line under the region's title
	elif frames >= 8:
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return true
	return false


func _report(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _again(w: World) -> World:
	return Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world


func _site(w: World, type: String) -> Variant:
	for s in w.structures:
		if s.type == type:
			return s
	return null


func _beside(w: World, s) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if not r.has_point(p) and w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return Vector2i(-1, -1)


func _at(w: World, s) -> void:
	w.pc_entity().pos = _beside(w, s)


## Everything in the pack set aside (out of the world, through the ledger).
func _unpack(w: World, pc) -> void:
	for st in pc.inventory:
		w.ledger_change(st.item, -int(st.qty))
	pc.inventory.clear()


func _search(w: World) -> Dictionary:
	Work._complete(w, defs, w.pc_entity(), "search_ruin", null)
	return w.events.filter(func(e): return e.kind == "searched_ruin")[-1]


# --- sites ---------------------------------------------------------------------------------

func every_site_holds_a_building_plan() -> String:
	var held := {}
	for id in SITES:
		var d: Dictionary = defs.get_def("structures", id)
		if d.is_empty():
			return "no site %s in the data" % id
		if not "ruin" in d.get("station_tags", []) or String(d.get("told_as", "")) == "":
			return "%s can be searched and is told of" % id
		var plans := []
		for f in d.finds:
			plans.append_array(f.get("plans", []))
		if plans.is_empty():
			return "%s holds a plan" % id
		for p in plans:
			held[p] = true
	for id in B_PLANS:
		if not held.has(id):
			return "no site holds the %s's plan" % id
	return ""


func sites_stand_on_open_ground_far_from_villages_and_can_be_reached() -> String:
	var w := _world()
	for id in SITES:
		var s = _site(w, id)
		if s == null:
			return "a new world has the %s" % id
		var fp: Array = defs.get_def("structures", id).footprint
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				if not w.map.terrain_at(p) in ["grass", "meadow"]:
					return "the %s stands on %s at %s" % [id, w.map.terrain_at(p), p]
		var c := Explore.centre(defs, s)
		for pl in w.map.places:
			var r: Rect2i = pl.area
			var d := maxi(maxi(r.position.x - c.x, c.x - r.end.x), maxi(r.position.y - c.y, c.y - r.end.y))
			if d < 35:
				return "the %s is %d tiles from %s: sites are in the wilds" % [id, d, pl.id]
		var at := _beside(w, s)
		if at.x < 0 or Pathing.find(w.map, w.map.spawn, at).is_empty():
			return "the %s can't be walked to from the homestead" % id
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func an_old_world_gains_the_sites_once() -> String:
	var w := _world()
	var n := Explore.sites(w, defs).size()
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.structures = d.structures.filter(func(s): return not String(s.type) in SITES)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs).world
	if Explore.sites(again, defs).size() != n:
		return "an older world gains the sites on load: %d of %d" % [Explore.sites(again, defs).size(), n]
	var twice := _again(again)
	if Explore.sites(twice, defs).size() != n:
		return "and only once: %d" % Explore.sites(twice, defs).size()
	# Something of the player's standing on a site's ground: the site waits rather than overlap.
	var mill = _site(w, "old_mill")
	var d2: Dictionary = Codec.to_dict(w, defs, "t")
	d2.structures = d2.structures.filter(func(s): return String(s.type) != "old_mill")
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(d2, "", true, true)), defs).world
	w2.structures = w2.structures.filter(func(s): return String(s.type) != "old_mill")
	w2.add_structure(defs, "standing_torch", Vector2i(int(mill.pos[0]) + 1, int(mill.pos[1]) + 1))
	var w3 := _again(w2)
	if _site(w3, "old_mill") != null:
		return "a site isn't put down over something standing on its ground"
	return ""


func a_search_gives_the_sites_plan_by_the_last_at_latest() -> String:
	for id in SITES:
		for k in 6:
			var w := _world(40 + k)
			var s = _site(w, id)
			_at(w, s)
			var pc := w.pc_entity()
			var held: Array = Explore.plans_at(defs, s)
			var searches := int(defs.get_def("structures", id).searches)
			for i in searches:
				_unpack(w, pc)   # (0.48: what earlier searches turned up isn't the point; a full pack would refuse the next)
				if Work.check(w, defs, pc, "search_ruin").why != "":
					return "%s: search %d can start: %s" % [id, i + 1, Work.check(w, defs, pc, "search_ruin").why]
				_search(w)
			var learned: Array = held.filter(func(p): return Plans.knows(pc, p))
			if learned.is_empty():
				return "%s (seed %d): %d searches and no plan of %s learned" % [id, 40 + k, searches, held]
			if w.events.filter(func(e): return e.kind == "learned_recipe" and String(e.data.how) == "found").size() != learned.size():
				return "%s: each plan found is learned, and recorded as found" % id
			if not "Picked over" in String(Work.check(w, defs, pc, "search_ruin").why):
				return "%s is picked over after %d searches" % [id, searches]
			var p := Invariants.check(w, defs)
			if not p.is_empty():
				return "%s: %s" % [id, p]
	return ""


func a_known_plan_or_one_not_in_the_data_is_passed_over() -> String:
	var w := _world()
	var s = _site(w, "fallen_watchtower")
	_at(w, s)
	var pc := w.pc_entity()
	pc.ai["plans"] = Explore.plans_at(defs, s)
	for i in 3:
		var ev := _search(w)
		if String(ev.data.what) == "plan":
			return "a plan the searcher knows isn't found again"
	if not Ruins._open_plans(defs, pc, {"plans": ["no_such_building"]}).is_empty():
		return "a building not in the data is passed over"
	if Ruins._open(defs, pc, {"what": "plan", "plans": ["no_such_building"]}):
		return "a find of a plan not in the data can't be had"
	return ""


func finds_by_weight_keep_the_ledger() -> String:
	var tally := {}
	for k in 160:
		var w := _world(300 + k)
		var s = _site(w, SITES[k % SITES.size()])
		_at(w, s)
		var pc := w.pc_entity()
		pc.skills["magic"] = 1.0
		var ev := _search(w)
		var what := String(ev.data.what)
		tally[what] = int(tally.get(what, 0)) + 1
		if what == "hurt" and pc.injuries.filter(func(i): return i.id == String(ev.data.injury)).is_empty():
			return "a hurt find gives the injury"
		if what == "goods" and int(ev.data.qty) <= 0:
			return "goods are a few things"
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "after a %s find: %s" % [what, p]
	print("  160 first searches: %s" % [tally])
	for kk in ["nothing", "coin", "gear", "goods", "plan", "hurt", "guardian"]:
		if int(tally.get(kk, 0)) == 0:
			return "each kind of find turns up: %s" % [tally]
	return ""


## Deeper and further, better: more searches, more coin, and the stone plans only far off.
func the_further_the_better() -> String:
	var w := _world()
	var home := Vector2(50, 128)
	var rows := []
	for id in SITES:
		var s = _site(w, id)
		var d: Dictionary = defs.get_def("structures", id)
		var coin := 0
		for f in d.finds:
			if f.what == "coin":
				coin = int(f.qty[-1])
		rows.append([Vector2(Explore.centre(defs, s)).distance_to(home), int(d.searches), coin, id])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	print("  sites by distance from home: %s" % [rows.map(func(r): return "%s %d tiles, %d searches, coin to %d" % [r[3], int(r[0]), r[1], r[2]])])
	if rows[-1][1] <= rows[0][1] or rows[-1][2] <= rows[0][2]:
		return "the furthest site has more searches and more coin than the nearest"
	for r in rows.slice(0, 3):
		var plans: Array = []
		for f in defs.get_def("structures", r[3]).finds:
			plans.append_array(f.get("plans", []))
		for p in plans:
			if String(p).begins_with("stone_"):
				return "the stone plans are found far off, not at the %s" % r[3]
	return ""


# --- the map fills in ----------------------------------------------------------------------

func the_player_sees_as_they_walk() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var far := Vector2i(200, 240)
	if Explore.seen(w, defs, far):
		return "the deep south is unknown in a new world"
	pc.pos = far
	Explore.look(w, defs)
	if not Explore.seen(w, defs, far) or not Explore.seen(w, defs, far + Vector2i(Explore.SIGHT - 2, 0)):
		return "standing there, it is seen, and %d tiles about" % Explore.SIGHT
	if Explore.seen(w, defs, far + Vector2i(Explore.SIGHT + 4, 0)):
		return "but not further"
	# It is the sim that looks, once a game minute, as time runs.
	pc.pos = Vector2i(200, 290)
	var Sim = load("res://sim/sim.gd")
	for i in 12:
		Sim.step(w, defs)
	return "" if Explore.seen(w, defs, Vector2i(200, 290)) else "the sim's minute looks about"


func a_tower_sees_further() -> String:
	var w := _world()
	var t = _site(w, "fallen_watchtower")
	var at := _beside(w, t)
	var far := at + Vector2i(30, 0)
	if Explore.seen(w, defs, far):
		return "out there is unknown at first"
	w.pc_entity().pos = at
	Explore.look(w, defs)
	return "" if Explore.seen(w, defs, far) else "from beside the old tower you see %d tiles" % int(defs.get_def("structures", "fallen_watchtower").sight)


func a_new_world_knows_home_and_the_next_village() -> String:
	var w := _world()
	for p in [Vector2i(50, 128), Vector2i(205, 122), Vector2i(120, 125)]:
		if not Explore.seen(w, defs, p):
			return "a new world knows home, Brackenford and the road between: %s" % p
	for p in [Vector2i(318, 124), Vector2i(78, 72), Vector2i(288, 272), Vector2i(105, 200)]:
		if Explore.seen(w, defs, p):
			return "...and nothing far off: %s is known" % p
	var share := Explore.share(w, defs)
	print("  a new world knows %.1f%% of the map" % (share * 100.0))
	return "" if share < 0.15 else "a new world knows too much: %.2f" % share


func an_old_world_knows_home_the_villages_and_the_roads() -> String:
	var w := _world()
	w.time += 20 * Clock.DAY
	var home = w.entities[w.homestead]
	home.ai.erase("seen")
	Explore._memo = {}
	for p in [Vector2i(50, 128), Vector2i(205, 122), Vector2i(318, 124), Vector2i(78, 72), Vector2i(260, 123)]:
		if not Explore.seen(w, defs, p):
			return "an older world knows home, every village and the roads to them: %s" % p
	for id in ["cave", "masons_ruin", "healers_hut"]:
		if Explore.site_seen(w, defs, _site(w, id)):
			return "...but not the far sites: the %s" % id
	var share := Explore.share(w, defs)
	print("  an older world starts knowing %.1f%% of the map" % (share * 100.0))
	return "" if share < 0.4 else "an older world knows too much: %.2f" % share


func the_explored_map_round_trips_exactly_and_stays_small() -> String:
	var w := _world()
	var pc := w.pc_entity()
	# A long wander: down the road, east, a loop south.
	var route: Array = Pathing.find(w.map, pc.pos, Vector2i(300, 230))
	route.append_array(Pathing.find(w.map, Vector2i(300, 230), Vector2i(60, 280)))
	for i in route.size():
		pc.pos = route[i]
		Explore.look(w, defs)
	var before: PackedByteArray = Explore.grid(w, defs).duplicate()
	var s := String(w.entities[w.homestead].ai.seen)
	var again := _again(w)
	var after: PackedByteArray = Explore.grid(again, defs)
	if after != before or String(again.entities[again.homestead].ai.seen) != s:
		return "the explored map comes back exactly"
	print("  after a %d-step wander: %.1f%% seen, saved in %d letters" % [route.size(), Explore.share(w, defs) * 100.0, s.length()])
	if s.length() > 3000:
		return "the explored map stays small: %d letters" % s.length()
	var all := PackedByteArray()
	all.resize(before.size())
	all.fill(255)
	var full := Explore.encode(all, Explore.cells_w(w.map), Explore.cells_h(w.map))
	if full.length() > 400 or Explore.decode(full, Explore.cells_w(w.map), Explore.cells_h(w.map)) != all:
		return "the whole map known is small and exact: %d letters" % full.length()
	# A grid from a smaller map is laid in where it fits (a map that grows keeps what was seen).
	var small := PackedByteArray()
	small.resize(4 * 3)
	small[5] = 255
	var grown := Explore.decode(Explore.encode(small, 4, 3), 6, 5)
	if grown.size() != 30 or grown[1 * 6 + 1] != 255 or grown.count(255) != 1:
		return "an older, smaller grid is laid into a bigger one"
	if not Explore.decode("nonsense", 4, 3).is_empty():
		return "anything else is no explored map"
	return ""


# --- rumours -------------------------------------------------------------------------------

func _knows_site(e, type: String) -> bool:
	for it in e.ai.get("news", []):
		if String(it.k) == "site" and String(it.s) == type:
			return true
	return false


func rumours_of_sites_spread_and_point_the_way() -> String:
	var w := _world()
	for d in 7:   # 1.7: a village's are told twice a week, each on its own nights (Explore.TOLD_ON)
		News.day(w, defs)
		w.time += Clock.DAY
	var hale = Places.map_person(w, "Hale", "homestead")
	var orrin = Places.map_person(w, "Orrin", "brackenford")
	if hale == null or orrin == null:
		return "the map's people are there"
	if not _knows_site(hale, "abandoned_farmstead"):
		return "the homestead's people know the farmstead near home: %s" % [hale.ai.get("news", [])]
	if not _knows_site(orrin, "old_mill") or not _knows_site(orrin, "masons_ruin"):
		return "Brackenford's people know the mill and the mason's ruin in the south"
	if _knows_site(hale, "cave"):
		return "the homestead knows nothing of the cave"
	var pc := w.pc_entity()
	var n0 := w.events.size()
	News.tell(w, defs, orrin, pc, News.MAX_CARRIED)
	if not _knows_site(pc, "old_mill"):
		return "told by Orrin, the player knows of the mill"
	var heard: Array = w.events.slice(n0).filter(func(e): return e.kind == "heard" and String(e.data.k) == "site")
	if heard.is_empty() or not heard.any(func(e): return bool(e.data.loud)):
		return "a site not yet seen is said aloud"
	var piece: Dictionary = pc.ai.news.filter(func(it): return String(it.k) == "site" and String(it.s) == "old_mill")[0]
	var words := NewsText.words(w, defs, piece, pc)
	print("  heard: %s" % words)
	if not "old mill" in words or not " hour" in words or not "north" in words:
		return "the words say what, how far and which way: %s" % words
	# Told again tomorrow, it is the same news: not heard twice.
	w.time += Clock.DAY
	News.day(w, defs)
	var n1 := w.events.size()
	News.tell(w, defs, orrin, pc, News.MAX_CARRIED)
	if w.events.slice(n1).any(func(e): return e.kind == "heard" and String(e.data.k) == "site" and String(e.data.s) == "old_mill"):
		return "the same site is not news twice"
	# The player's household keeps what they heard: the minimap marks it until seen.
	pc.pos = Vector2i(pc.pos.x + 1, pc.pos.y)
	Explore.look(w, defs)
	var unseen: Array = Explore.heard_unseen(w, defs).map(func(s): return String(s.type))
	if not "old_mill" in unseen:
		return "a site heard of is marked until seen: %s" % [unseen]
	pc.pos = _beside(w, _site(w, "old_mill"))
	Explore.look(w, defs)
	if "old_mill" in Explore.heard_unseen(w, defs).map(func(s): return String(s.type)):
		return "once seen, it is no longer a ?"
	# A trader on the road knows of the sites nearest their gate.
	var tr = w.entities[hale.id]
	tr.ai["trader"] = {"gate": "south"}
	var Far = load("res://sim/systems/far.gd")
	w.far["trader"] = {"id": tr.id}
	News.day(w, defs)
	var south: Array = tr.ai.get("news", []).filter(func(it): return String(it.k) == "site").map(func(it): return String(it.s))
	w.far.erase("trader")
	tr.ai.erase("trader")
	if Far.trader(w) != null or south.is_empty():
		return "a trader knows the sites by their road: %s" % [south]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func a_site_searched_out_is_no_longer_talked_of() -> String:
	var w := _world()
	var s = _site(w, "abandoned_farmstead")
	s["searched"] = int(defs.get_def("structures", s.type).searches)
	News.day(w, defs)
	var hale = Places.map_person(w, "Hale", "homestead")
	return "" if not _knows_site(hale, "abandoned_farmstead") else "a picked-over site is not talked of"


func words_for_finds() -> String:
	var w := _world()
	for d in [{"what": "plan", "plan": "granary", "site": "old_mill"}, {"what": "goods", "item": "iron", "qty": 3, "site": "cave"},
			{"what": "hurt", "injury": "limp", "site": "masons_ruin"}, {"what": "plan", "item": "written_plan_well", "site": "ruin"}]:
		var t := EventText.sentence({"t": w.time, "kind": "searched_ruin", "who": [w.pc], "data": d}, w, defs)
		print("  %s" % t)
		if "found nothing" in t:
			return "a %s find has words: %s" % [d.what, t]
	return ""


# --- a real world ----------------------------------------------------------------------------

func _run_export(path: String) -> void:
	var t0 := Time.get_ticks_msec()
	var r := Store.read_world_file(path, defs)
	if r.world == null:
		_report("an_export_loads", String(r.error))
		return
	var w = r.world
	w._defs = defs
	var have := SITES.filter(func(id): return _site(w, id) != null)
	_report("the_export_gains_every_site", "" if have.size() == SITES.size() else "only %s" % [have])
	Explore._memo = {}
	var t1 := Time.get_ticks_msec()
	var share := Explore.share(w, defs)
	var t2 := Time.get_ticks_msec()
	var s := String(w.entities[w.homestead].ai.seen)
	print("  export: loaded in %d ms; explored map made in %d ms: %.1f%% known, %d letters" % [t1 - t0, t2 - t1, share * 100.0, s.length()])
	var seen_sites := Explore.sites(w, defs).filter(func(x): return Explore.site_seen(w, defs, x)).map(func(x): return "%s %s" % [x.type, x.pos])
	print("  sites already known there: %s" % [seen_sites])
	var before := JSON.stringify(Codec.to_dict(w, defs, "t")).length()
	_report("the_export_round_trips_its_explored_map", "" if Explore.grid(_again(w), defs) == Explore.grid(w, defs) else "differs after a reload")
	print("  the save is %d letters (the explored map is %.2f%% of it)" % [before, 100.0 * s.length() / before])
	var p := Invariants.check(w, defs)
	_report("the_export_passes_its_invariants", "" if p.is_empty() else "%s" % [p])
