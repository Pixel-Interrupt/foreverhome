extends SceneTree
## 1.3 Mercantile: the cartographer and maps on the watchtower (docs/MERCANTILE_130_PLAN.md pieces 8
## and 9; docs/ASKS.md `cartographer`, `tower_maps`; sim/systems/cartography.gd):
##  - cartographer: of a household with a watchtower, an explorer weighted by calligraphy (or someone
##    with calligraphy) writes maps and posts them on the tower; a chore on the board; away and in the
##    bubble; marked, they roam as an explorer does.
##  - tower_maps: posted maps merge on the tower, shared sight for everyone who lives there, read by
##    the player beside it, never taken down; only the village's own people post.
## tests/test_maps130.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_maps130.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Cartography := preload("res://sim/systems/cartography.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs

const SCENARIOS := [
	"watchtowers_take_maps", "the_cartographer_is_an_explorer_weighted_by_calligraphy",
	"the_player_posts_a_map_and_the_village_shares_it", "posted_maps_are_only_added_to",
	"only_the_villages_own_people_post", "the_player_reads_the_maps_on_a_tower",
	"the_cartographer_writes_and_posts_away", "the_cartographer_carries_a_map_to_the_tower",
	"the_cartographer_roams", "newcomers_learn_the_tower_maps", "a_villagers_map_is_on_yours_at_once", "the_chore_board_lists_the_maps",
	"a_save_keeps_the_tower_maps", "what_is_written_is_said_in_words",
]


## 1.3.2 (map_words; the designer: "Writing the plan of a all the land seen from aardbak").
func what_is_written_is_said_in_words() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	var EventText = load("res://view/event_text.gd")
	var sz := "%dx%d" % [Maps.sq_w(w.map), Maps.sq_h(w.map)]
	var none := PackedByteArray()
	none.resize(Maps.own_bits(w, w.pc_entity()).size())
	var want := {
		"map:w:Ardbakk:%s:%s" % [sz, none.hex_encode()]: "a map of all the land seen from Ardbakk",
		"map:a:Ardbakk:%s:%s" % [sz, none.hex_encode()]: "a map of the land about Ardbakk",
		"spell:firebolt": "a scroll of firebolt", "structure:infirmary": "a plan of an infirmary", "structure:stone_house": "a plan of a stone house"}
	for key in want:
		if Calligraphy.written(defs, key).to_lower() != String(want[key]).to_lower():
			return "%s, not: %s" % [want[key], Calligraphy.written(defs, key)]
		for kind in ["wrote_plan", "plan_ruined", "read_plan", "took_apart"]:
			var said: String = EventText.sentence({"kind": kind, "who": [w.pc], "t": 0, "data": {"plan": key, "item": "written_map"}}, w, defs)
			for bad in ["a all", "a the ", "a an ", "plan of a map", "plan of all", "plan of the"]:
				if bad in said:
					return "%s: %s" % [kind, said]
	return ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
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
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _give_map(w: World, stacks: Array, key: String) -> void:
	Inventory.add(stacks, Maps.ITEM, 1, 0.0, 0, Inventory.NO_EN, key)
	w.ledger_change(Maps.ITEM, 1)


func _ledger_problems(w: World) -> String:
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _person(w: World, name: String, place: String, skills := {}):
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	e.ai["offered_at"] = 1 << 40
	return e


func _site(w: World, type: String, near: Vector2i) -> Vector2i:
	for r in range(2, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := near + Vector2i(dx, dy)
				if Building.placement_problem(w, defs, type, p) == "":
					return p
	return Vector2i(-1, -1)


## A watchtower raised at `place` (inside its area: the area is grown to take it if need be).
func _tower(w: World, place: String) -> Dictionary:
	var home: Rect2i = Places.area(w, place)
	var at := _site(w, "watchtower", home.get_center())
	var s: Dictionary = w.add_structure(defs, "watchtower", at)
	if not s in Places.in_area(w, home):
		push_error("the tower at %s is outside %s's area %s" % [at, place, home])
	return s


## A map key of squares [x0..x1] x [y0..y1] (the map's squares), caches `cs`.
func _key(w: World, x0: int, y0: int, x1: int, y1: int, cs := []) -> String:
	var sw := Maps.sq_w(w.map)
	var b := Maps.blank(sw * Maps.sq_h(w.map))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			Maps.set_bit(b, y * sw + x)
	var k := "%s:w:Test:%dx%d:%s" % [Maps.KIND, sw, Maps.sq_h(w.map), b.hex_encode()]
	if not cs.is_empty():
		k += ":c" + ".".join(cs.map(func(i): return str(i)))
	return k


func _beside(w: World, e, s: Dictionary) -> void:
	e.pos = Places.beside(w, defs, s, e.pos)


# --- the tower --------------------------------------------------------------------------------

func watchtowers_take_maps() -> String:
	for t in ["watchtower", "stone_watchtower"]:
		if not bool(defs.get_def("structures", t).get("posts_maps", false)):
			return "%s should take maps" % t
	for t in ["hut", "loom", "well"]:
		if defs.has("structures", t) and bool(defs.get_def("structures", t).get("posts_maps", false)):
			return "%s takes maps" % t
	return ""


## An explorer counts three times over someone who only writes, x (1 + calligraphy): a scribe of 3
## beats an explorer with none; the explorer with 2 beats the scribe; nobody without either; never the player.
func the_cartographer_is_an_explorer_weighted_by_calligraphy() -> String:
	var w := _world()
	var a = _person(w, "Ansel", "brackenford", {"calligraphy": 0})
	var b = _person(w, "Berit", "brackenford", {"calligraphy": 3})
	var c = _person(w, "Cole", "brackenford", {})
	Purpose.take_up(w, defs, a, "explore")
	if Cartography.weight(w, defs, c) != 0.0:
		return "Cole (no calligraphy, no exploring) could map"
	var first = Cartography.cartographer(w, defs, [a, b, c])
	if first != b:
		return "the scribe of 3 (%.1f) should beat the explorer with none (%.1f): %s" % [Cartography.weight(w, defs, b), Cartography.weight(w, defs, a), first.name if first != null else "nobody"]
	a.skills["calligraphy"] = 2.0
	var second = Cartography.cartographer(w, defs, [a, b, c])
	if second != a:
		return "the explorer with 2 (%.1f) should beat the scribe (%.1f)" % [Cartography.weight(w, defs, a), Cartography.weight(w, defs, b)]
	var pc = w.pc_entity()
	pc.skills["calligraphy"] = 20.0
	if Cartography.weight(w, defs, pc) != 0.0:
		return "the player was made a cartographer"
	print("   weights: explorer %.1f, scribe %.1f" % [Cartography.weight(w, defs, a), Cartography.weight(w, defs, b)])
	return ""


## The player posts a map on their own village's tower: it is merged on the tower, the map used up,
## and everyone living there knows its squares and its cache; the same map again adds nothing.
func the_player_posts_a_map_and_the_village_shares_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "homestead")
	var all: Array = Maps.caches(w, defs)
	var k := _key(w, 2, 2, 4, 4, [all.size() - 1] if not all.is_empty() else [])
	_give_map(w, pc.inventory, k)
	_beside(w, pc, s)
	var why := _go(w, {"type": "post_map", "structure": int(s.id)})
	if why != "":
		return "posting refused: %s" % why
	if Cartography.posted(s) == "" or Maps.squares(Cartography.posted(s)) != 9:
		return "the tower shows %d squares" % Maps.squares(Cartography.posted(s))
	if Inventory.count(pc.inventory, Maps.ITEM) != 0:
		return "the map wasn't used up"
	var hale = _who(w, "Hale")
	var sw := Maps.sq_w(w.map)
	if not Maps.has_bit(Maps.own_bits(w, hale), 3 * sw + 3):
		return "Hale doesn't know the tower's land"
	if not all.is_empty() and not (all.size() - 1) in Maps.found_by(hale):
		return "Hale doesn't know the cache it marks"
	_give_map(w, pc.inventory, k)
	var again := _go(w, {"type": "post_map", "structure": int(s.id)})
	if again == "":
		return "the same map posted twice"
	print("   again: \"%s\"" % again)
	return _ledger_problems(w)


## Two maps posted: the tower shows both; reading it leaves it as it was; nothing takes a map off.
func posted_maps_are_only_added_to() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "homestead")
	_beside(w, pc, s)
	_give_map(w, pc.inventory, _key(w, 1, 1, 2, 2))
	_go(w, {"type": "post_map", "structure": int(s.id)})
	_give_map(w, pc.inventory, _key(w, 10, 10, 11, 11))
	var why := _go(w, {"type": "post_map", "structure": int(s.id)})
	if why != "" or Maps.squares(Cartography.posted(s)) != 8:
		return "two maps of 4 posted: %d squares (%s)" % [Maps.squares(Cartography.posted(s)), why]
	var before := Cartography.posted(s)
	_go(w, {"type": "read_tower", "structure": int(s.id)})
	_go(w, {"type": "take", "item": Maps.ITEM, "qty": 1})
	if Cartography.posted(s) != before:
		return "the tower's maps changed on reading or taking"
	if Inventory.count(pc.inventory, Maps.ITEM) != 0:
		return "a map was taken off the tower"
	return _ledger_problems(w)


## At Brackenford's tower the player (not of Brackenford) is refused posting, but may read it.
func only_the_villages_own_people_post() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "brackenford")
	_give_map(w, pc.inventory, _key(w, 1, 1, 2, 2))
	_beside(w, pc, s)
	var why := _go(w, {"type": "post_map", "structure": int(s.id)})
	if why == "":
		return "the player posted on Brackenford's tower"
	print("   \"%s\"" % why)
	return ""


## A Brackenford villager posts a map of the far corner; the player beside the tower reads it: the
## far corner is on their map, the tower's maps stay, and a second read is refused.
func the_player_reads_the_maps_on_a_tower() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "brackenford")
	var orrin = _who(w, "Orrin")
	var far := Vector2i(Maps.sq_w(w.map) - 3, Maps.sq_h(w.map) - 3)
	_give_map(w, orrin.inventory, _key(w, far.x - 1, far.y - 1, far.x + 1, far.y + 1))
	_beside(w, orrin, s)
	if Cartography.post(w, defs, orrin, s) <= 0:
		return "Orrin couldn't post: %s" % Cartography.post_refusal(w, defs, orrin, s)
	var tile := Vector2i(far.x * Maps.SQ + 4, far.y * Maps.SQ + 4)
	if Explore.seen(w, defs, tile):
		return "(the far corner already seen)"
	_beside(w, pc, s)
	var why := _go(w, {"type": "read_tower", "structure": int(s.id)})
	if why != "" or not Explore.seen(w, defs, tile):
		return "reading the tower (%s): far corner seen %s" % [why, Explore.seen(w, defs, tile)]
	if Cartography.posted(s) == "":
		return "the maps went with the reading"
	if _go(w, {"type": "read_tower", "structure": int(s.id)}) == "":
		return "read again with nothing new"
	return ""


## Brackenford with a tower, a scribe (calligraphy 20, the best placed there) who has seen much, and paper and ink at home:
## the household wants a map written; the day step writes it and posts it; the village knows it.
func the_cartographer_writes_and_posts_away() -> String:
	var w := _world()
	var s := _tower(w, "brackenford")
	var home: Rect2i = Places.area(w, "brackenford")
	var v = _person(w, "Mara", "brackenford", {"calligraphy": 20})
	v.ai["seen16"] = Maps.parse(_key(w, 5, 5, 9, 9)).bits.hex_encode()
	var st = Places.stores(w, defs, home)[0]
	_give(w, st.storage, "paper", 3)
	_give(w, st.storage, "ink", 3)
	var pri: Dictionary = Priorities.of(w, defs, v)
	if String(pri.get("maps", {}).get("do", "")) != "write" or int(pri.maps.by) != int(v.id):
		return "Brackenford's wants: %s" % [pri.get("maps", {})]
	var tries := 0
	while Cartography.posted(s) == "" and tries < 6:
		v.ai.erase(Cartography.MAPPED)
		w.time += Clock.HOUR
		Cartography.member_day(w, defs, v, home, 8.0)
		tries += 1
	if Cartography.posted(s) == "" or Maps.squares(Cartography.posted(s)) < 25:
		return "nothing posted in %d days (%d squares)" % [tries, Maps.squares(Cartography.posted(s))]
	var orrin = _who(w, "Orrin")
	if not Maps.has_bit(Maps.own_bits(w, orrin), 7 * Maps.sq_w(w.map) + 7):
		return "Orrin doesn't know the posted land"
	print("   posted %d squares in %d tries" % [Maps.squares(Cartography.posted(s)), tries])
	return _ledger_problems(w)


## In the bubble: the household's cartographer with a map that adds to the tower walks to it and posts
## it (the AI's goal, through Commands' post_map).
func the_cartographer_carries_a_map_to_the_tower() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "homestead")
	var hale = _who(w, "Hale")
	hale.skills["calligraphy"] = 6.0
	_give_map(w, hale.inventory, _key(w, 12, 12, 13, 13))
	var pri: Dictionary = Priorities.of(w, defs, hale)
	var j: Dictionary = Cartography.job(w, defs, hale, pri)
	if String(j.get("do", "")) != "post":
		return "Hale's job: %s (wants %s)" % [j, pri.get("maps", {})]
	var steps := 0
	while Cartography.posted(s) == "" and steps < 400:
		Cartography.act(w, defs, hale, j)
		Sim.run(w, defs, 60)
		for id in defs.ids("needs"):
			hale.needs[id] = 100.0
			pc.needs[id] = 100.0
		steps += 1
	if Cartography.posted(s) == "":
		return "Hale never posted it (at %s, the tower at %s)" % [hale.pos, s.pos]
	print("   posted after %d game minutes" % steps)
	return _ledger_problems(w)


## The day's turn marks the household's cartographer (`mapper`), and Maps.day lets them roam as an
## explorer does: their squares grow though they are no explorer.
func the_cartographer_roams() -> String:
	var w := _world()
	_tower(w, "brackenford")
	var v = _person(w, "Mara", "brackenford", {"calligraphy": 20})
	Cartography.day(w, defs)
	if not v.ai.has(Cartography.MARK):
		var c = Cartography.cartographer(w, defs, Places.members(w, "brackenford"))
		return "Mara wasn't marked as the cartographer: %s (%.1f against %.1f; Mara's home %s)" % [c.name if c != null else "nobody", Cartography.weight(w, defs, c) if c != null else 0.0, Cartography.weight(w, defs, v), Places.home_id(w, v)]
	var n0 := Maps.count(Maps.own_bits(w, v))
	for d in 6:
		w.time += Clock.DAY
		Maps.day(w, defs, v)
	var n1 := Maps.count(Maps.own_bits(w, v))
	if n1 <= n0 + 4:
		return "Mara's squares %d -> %d" % [n0, n1]
	print("   squares %d -> %d in 6 days" % [n0, n1])
	return ""


## Someone who comes to live at a village after a posting knows the tower's land at the day's turn.
func newcomers_learn_the_tower_maps() -> String:
	var w := _world()
	var s := _tower(w, "brackenford")
	var orrin = _who(w, "Orrin")
	_give_map(w, orrin.inventory, _key(w, 3, 3, 5, 5))
	_beside(w, orrin, s)
	Cartography.post(w, defs, orrin, s)
	var n = _person(w, "Nell", "brackenford", {})
	if Maps.has_bit(Maps.own_bits(w, n), 4 * Maps.sq_w(w.map) + 4):
		return "(Nell knew it already)"
	Cartography.day(w, defs)
	if not Maps.has_bit(Maps.own_bits(w, n), 4 * Maps.sq_w(w.map) + 4):
		return "Nell doesn't know the tower's land after the day's turn"
	return ""


## 1.7 (tower_map_toast; the designer: "fill it in straight away"): one of the player's own village posts a map on its
## tower: the land is on the player's map at once, wherever they are, and told once, with who posted it; nothing new to
## them, nothing told; a tower that had maps before this tells them at the day's turn; another village's tells them nothing.
func a_villagers_map_is_on_yours_at_once() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var s := _tower(w, "homestead")
	var far := Vector2i(Maps.sq_w(w.map) - 3, Maps.sq_h(w.map) - 3)
	var tile := Vector2i(far.x * Maps.SQ + 4, far.y * Maps.SQ + 4)
	if Explore.seen(w, defs, tile):
		return "(the far corner already seen)"
	var told := func() -> Array: return w.events.filter(func(ev): return ev.kind == "tower_known")
	_give_map(w, hale.inventory, _key(w, far.x - 1, far.y - 1, far.x + 1, far.y + 1))
	_beside(w, hale, s)
	if Cartography.post(w, defs, hale, s) <= 0:
		return "Hale couldn't post: %s" % Cartography.post_refusal(w, defs, hale, s)
	if not Explore.seen(w, defs, tile):
		return "the land Hale's map shows is on the player's map at once"
	var t: Array = told.call()
	if t.size() != 1 or t[0].who != [pc.id, hale.id] or int(t[0].data.squares) != 9:
		return "told once, with who posted it: %s" % [t]
	if w.events.any(func(ev): return ev.kind == "read_map"):
		return "and not as a map they read"
	Cartography.day(w, defs)
	if told.call().size() != 1:
		return "nothing new, nothing told"
	# a tower whose maps were up before the player's village shared them
	var w2 := _world()
	var s2 := _tower(w2, "homestead")
	s2["maps"] = Cartography.posted(s)
	Cartography.day(w2, defs)
	if not Explore.seen(w2, defs, tile) or w2.events.filter(func(ev): return ev.kind == "tower_known" and ev.who.size() == 1).size() != 1:
		return "an older tower's maps reach the player at the day's turn"
	# another village's
	var w3 := _world()
	var s3 := _tower(w3, "brackenford")
	s3["maps"] = Cartography.posted(s)
	Cartography.day(w3, defs)
	if Explore.seen(w3, defs, tile):
		return "another village's tower is still read by hand"
	return _ledger_problems(w)


func the_chore_board_lists_the_maps() -> String:
	if not ChoreList.WANTS.has("maps") or not "cartographer" in ChoreList.WANTS.maps[1]:
		return "the chore board has no maps chore"
	if not ChoreList.WANTS.has("dyes"):
		return "the chore board has no dye plants chore"
	return ""


func a_save_keeps_the_tower_maps() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _tower(w, "homestead")
	_beside(w, pc, s)
	_give_map(w, pc.inventory, _key(w, 1, 1, 3, 3))
	_go(w, {"type": "post_map", "structure": int(s.id)})
	var w2 := _reload(w)
	var back = null
	for t in w2.structures:
		if int(t.id) == int(s.id):
			back = t
	if back == null or Cartography.posted(back) != Cartography.posted(s):
		return "the tower's maps were lost in the save"
	if _form(w) != _form(w2):
		return "the form changed on a reload"
	return ""
