extends SceneTree
## 0.72: the home's area grows, and what the household knows of the other villages.
##  - The area (sim/systems/places.gd `grow_areas`; playtest: "'The homestead' as an area defined on
##    the map would be nice, that expands as new stuff is built"): a building put up beyond a home's
##    area takes the area over it (with a tile's margin), what that takes in reaches on, a building
##    too far off or in another place doesn't, graves, piles and young trees never do, taken down
##    it shrinks back to the map's area; every village grows by the one rule; it never runs into
##    another place; a store in the grown area is home's; nothing of it is saved, and a reloaded
##    world runs on as the saved one would; the player's own world (`--playtest`) gets its area
##    the moment it loads.
##  - What is known (sim/systems/known.gd; playtest: "a summary of what I've learned about other
##    villages in news"): only what the player has heard or seen: nothing before, a village's ways,
##    people and standing once its word reaches them (and not when only a villager has heard it),
##    a visit seen, trouble told with how long ago and gone from the row after a month, kept
##    through a reload.
## tests/test_map072.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_map072.gd -- [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Graves := preload("res://sim/systems/graves.gd")
const News := preload("res://sim/systems/news.gd")
const Known := preload("res://sim/systems/known.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["a_new_world_keeps_its_map_areas", "building_beyond_the_area_grows_it", "what_it_takes_in_reaches_on",
			"too_far_off_it_does_not_grow", "graves_piles_and_saplings_never_grow_it", "taken_down_it_shrinks_back",
			"every_village_grows_by_the_one_rule", "it_never_runs_into_another_place", "a_store_in_the_grown_area_is_home",
			"nothing_of_it_is_saved_and_a_reload_runs_on", "nothing_heard_nothing_known", "word_of_a_village_is_known",
			"a_villager_hearing_it_is_not_the_player", "a_visit_is_seen", "trouble_is_dated_and_fades",
			"the_ways_piece_carries_people_and_standing", "what_is_known_survives_a_reload", "an_old_world_begins_its_book_from_what_was_heard",
			"on_the_playtest_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _text(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var back: Dictionary = Codec.from_dict(JSON.parse_string(_text(w)), defs)
	if back.world != null:
		back.world._defs = defs
	return back.world


func _invariants(w: World, when: String) -> String:
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "%s: %s" % [when, "; ".join(bad)]


func _place(w: World, id: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == id:
			return p
	return {}


## A tile `gap` tiles out from `r`'s east edge (else west, south, north), open, walkable ground with
## room for a `fp` footprint and nothing standing there, in no place's map area. (-1, -1) if none.
func _beyond(w: World, r: Rect2i, gap: int, fp := Vector2i(1, 1)) -> Vector2i:
	var mid := r.get_center()
	var tries := [Vector2i(r.end.x - 1 + gap, mid.y), Vector2i(r.position.x - gap - fp.x + 1, mid.y),
			Vector2i(mid.x, r.end.y - 1 + gap), Vector2i(mid.x, r.position.y - gap - fp.y + 1)]
	for t in tries:
		for d in range(0, 12):
			for side in [0, 1, -1]:
				var p: Vector2i = t + (Vector2i(0, d * side) if t.y == mid.y else Vector2i(d * side, 0))
				if _clear(w, p, fp):
					return p
	return Vector2i(-1, -1)


func _clear(w: World, p: Vector2i, fp: Vector2i) -> bool:
	for dy in fp.y:
		for dx in fp.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.map.has_tag(q, "water") or w.structure_at(q) != null:
				return false
			if not Places.base_place_at(w, q).is_empty():
				return false
	return true


func _put(w: World, type: String, at: Vector2i) -> Dictionary:
	return w.add_structure(defs, type, at)


func _take(w: World, s: Dictionary) -> void:
	w.structures.erase(s)
	w.index_structures(defs)


# --- the area ---------------------------------------------------------------------------------

func a_new_world_keeps_its_map_areas() -> String:
	var w := _world()
	for p in w.map.places:
		if not p.has("base"):
			return "%s has no map area kept" % p.id
		if not (p.area as Rect2i).encloses(p.base):
			return "%s's area %s doesn't hold its map area %s" % [p.id, p.area, p.base]
	var h := _place(w, "homestead")
	print("  homestead: map %s, area %s" % [h.base, h.area])
	return ""


func building_beyond_the_area_grows_it() -> String:
	var w := _world()
	var before := Places.area(w, "homestead")
	var at := _beyond(w, before, 4, Vector2i(3, 3))
	if at.x < 0:
		return "no open ground beside the homestead"
	_put(w, "hut", at)
	var after := Places.area(w, "homestead")
	var hut := Rect2i(at, Vector2i(3, 3))
	print("  a hut at %s: %s -> %s" % [at, before, after])
	if not after.encloses(hut.grow(Places.GROW_MARGIN).intersection(Rect2i(0, 0, w.map.width, w.map.height))):
		return "the area %s doesn't take in the hut %s and a tile round it" % [after, hut]
	if not after.encloses(before):
		return "it lost ground"
	if Places.home_area(w, w.pc_entity()) != after:
		return "the player's home area isn't the grown one"
	if w.map.place_at(at + Vector2i(1, 1)).get("id", "") != "homestead":
		return "the hut's ground isn't the homestead's on the map"
	return _invariants(w, "after")


func what_it_takes_in_reaches_on() -> String:
	var w := _world()
	var a0 := Places.area(w, "homestead")
	var first := _beyond(w, a0, 6)
	if first.x < 0:
		return "no ground"
	_put(w, "shrine", first)
	var a1 := Places.area(w, "homestead")
	var second := _beyond(w, Rect2i(first, Vector2i.ONE), 7)
	if second.x < 0 or a0.grow(Places.GROW_GAP).has_point(second):
		return "no second spot past the first reach (%s)" % second
	_put(w, "shrine", second)
	var a2 := Places.area(w, "homestead")
	print("  %s -> %s -> %s" % [a0, a1, a2])
	if not a2.has_point(second):
		return "standing stones within reach of the first (past the map area's reach) wasn't taken in"
	return ""


func too_far_off_it_does_not_grow() -> String:
	var w := _world()
	var a0 := Places.area(w, "homestead")
	var at := _beyond(w, a0, Places.GROW_GAP + 4)
	if at.x < 0:
		return "no ground"
	_put(w, "shrine", at)
	if Places.area(w, "homestead") != a0:
		return "standing stones %d tiles off grew it: %s -> %s" % [Places.GROW_GAP + 4, a0, Places.area(w, "homestead")]
	return ""


func graves_piles_and_saplings_never_grow_it() -> String:
	var w := _world()
	var a0 := Places.area(w, "homestead")
	var kinds := ["grave_marker", "pile", "lean_to"]
	for t in ["young_tree", "young_bush", "tent", "ruin"]:
		if defs.has("structures", t):
			kinds.append(t)
	var gap := 3
	for t in kinds:
		if not defs.has("structures", t):
			continue
		var fp: Array = defs.get_def("structures", t).get("footprint", [1, 1])
		var at := _beyond(w, a0, gap, Vector2i(int(fp[0]), int(fp[1])))
		if at.x < 0:
			continue
		var s := _put(w, t, at)
		if Places.area(w, "homestead") != a0:
			return "a %s grew it" % t
		_take(w, s)
	return ""


func taken_down_it_shrinks_back() -> String:
	var w := _world()
	var a0 := Places.area(w, "homestead")
	var at := _beyond(w, a0, 3)
	var s := _put(w, "well", at)
	if Places.area(w, "homestead") == a0:
		return "the well didn't grow it"
	_take(w, s)
	if Places.area(w, "homestead") != a0:
		return "taken down, the area stayed %s (was %s)" % [Places.area(w, "homestead"), a0]
	return ""


func every_village_grows_by_the_one_rule() -> String:
	var w := _world()
	var grew := 0
	for p in w.map.places.duplicate():
		var pid := String(p.id)
		var a0: Rect2i = p.area
		var at := _beyond(w, a0, 3)
		if at.x < 0:
			continue
		_put(w, "shrine", at)
		if not Places.area(w, pid).has_point(at):
			return "%s's area didn't take in standing stones 3 tiles out (%s, %s)" % [pid, Places.area(w, pid), at]
		grew += 1
	print("  %d places grew" % grew)
	return "" if grew >= 2 else "only %d places tried" % grew


func it_never_runs_into_another_place() -> String:
	var w := _world()
	# a line of standing stones (1.1: a torch is a camp thing now, Places.makeshift, and grows nothing) from the homestead toward its nearest neighbour: no area may overlap another
	var home := Places.area(w, "homestead")
	var near := ""
	var best := 1 << 30
	for p in w.map.places:
		if String(p.id) != "homestead":
			var d := (Vector2(p.base.get_center()) - Vector2(home.get_center())).length()
			if d < best:
				best = d
				near = String(p.id)
	var to: Rect2i = Places.base_area(w, near)
	var from := Vector2(home.get_center())
	var dir := (Vector2(to.get_center()) - from).normalized()
	var steps := int(best)
	var n := 0
	for k in range(0, steps, 5):
		var p := Vector2i((from + dir * k).round())
		if _clear(w, p, Vector2i.ONE):
			w.add_structure(defs, "shrine", p, 0.0, false)
			n += 1
	w.index_structures(defs)
	for i in w.map.places.size():
		for j in range(i + 1, w.map.places.size()):
			if (w.map.places[i].area as Rect2i).intersects(w.map.places[j].area):
				return "%s %s runs into %s %s" % [w.map.places[i].id, w.map.places[i].area, w.map.places[j].id, w.map.places[j].area]
	print("  %d stones toward %s (%d tiles): homestead %s, %s %s" % [n, near, int(best), Places.area(w, "homestead"), near, Places.area(w, near)])
	return ""


func a_store_in_the_grown_area_is_home() -> String:
	var w := _world()
	var a0 := Places.area(w, "homestead")
	var hut := _beyond(w, a0, 6, Vector2i(3, 3))
	if hut.x < 0:
		return "no ground"
	_put(w, "hut", hut)
	var a1 := Places.area(w, "homestead")
	# a store past the old reach (map area + OUTSKIRTS) but within reach of the hut
	var store_kind := ""
	var fp := Vector2i.ONE
	for t in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", t)
		if d.has("storage") and not bool(d.get("loose", false)) and not bool(d.get("nest", false)) and not d.has("tent") and not d.has("raft") and int(d.footprint[0]) <= 2 and int(d.footprint[1]) <= 2:
			store_kind = t
			fp = Vector2i(int(d.footprint[0]), int(d.footprint[1]))
			break
	if store_kind == "":
		return "no small store kind"
	var spot := _beyond(w, Rect2i(hut, Vector2i(3, 3)), 6, fp)
	if spot.x < 0 or a0.grow(Places.OUTSKIRTS).has_point(spot):
		return "no spot past the old reach (%s)" % spot
	var s := _put(w, store_kind, spot)
	var stores := Places.stores(w, defs, Places.area(w, "homestead"))
	print("  %s at %s, area %s -> %s" % [store_kind, spot, a1, Places.area(w, "homestead")])
	if not stores.any(func(x): return int(x.id) == int(s.id)):
		return "the %s in the grown area isn't one of home's stores" % store_kind
	return ""


func nothing_of_it_is_saved_and_a_reload_runs_on() -> String:
	var w := _world()
	var at := _beyond(w, Places.area(w, "homestead"), 4, Vector2i(3, 3))
	_put(w, "hut", at)
	var grown := Places.area(w, "homestead")
	var text := _text(w)
	if text.contains("\"base\""):
		return "the map areas went into the save"
	var back := _reload(w)
	if back == null:
		return "didn't reload"
	if Places.area(back, "homestead") != grown:
		return "reloaded, the area is %s (was %s)" % [Places.area(back, "homestead"), grown]
	for i in 6:
		Commands.apply(w, defs, {"type": "advance", "seconds": 10 * Clock.MINUTE})
		Commands.apply(back, defs, {"type": "advance", "seconds": 10 * Clock.MINUTE})
	if _text(w) != _text(back):
		return "the reloaded world ran on differently"
	return _invariants(back, "an hour on")


# --- what is known ----------------------------------------------------------------------------

func _other(w: World) -> String:
	var home := Places.home_id(w, w.pc_entity())
	for p in w.map.places:
		if String(p.id) != home and not Places.members(w, String(p.id)).is_empty():
			return String(p.id)
	return ""


func nothing_heard_nothing_known() -> String:
	var w := _world()
	var pid := _other(w)
	var home = w.entities[w.homestead]
	home.ai.erase(Known.KEY)
	var s := Known.summary(w, defs, pid)
	if bool(s.known) or String(s.line) != "Nothing heard." or not s.facts[0][1].begins_with("Nothing heard"):
		return "a village never heard of reads %s" % [s]
	return ""


func word_of_a_village_is_known() -> String:
	var w := _world()
	var pid := _other(w)
	w.entities[w.homestead].ai.erase(Known.KEY)
	var pc = w.pc_entity()
	var teller = Places.members(w, pid)[0]
	News.learn(w, pc, {"k": "ways", "p": pid, "s": "farming,anti_magic", "t": w.time, "m": 7, "b": 3}, teller.id)
	var s := Known.summary(w, defs, pid)
	print("  %s: %s | %s" % [s.name, s.line, s.facts])
	if not String(s.line).contains("against magic") or not String(s.line).contains("7 people") or not String(s.line).contains("prosperous"):
		return "the line is \"%s\"" % s.line
	if Known.villages(w, defs, Places.home_id(w, pc)).front() != pid:
		return "the village heard of isn't first in the list"
	return ""


func a_villager_hearing_it_is_not_the_player() -> String:
	var w := _world()
	var pid := _other(w)
	w.entities[w.homestead].ai.erase(Known.KEY)
	var someone = null
	for o in Places.members(w, Places.home_id(w, w.pc_entity())):
		if o.id != w.pc:
			someone = o
	if someone == null:
		someone = Places.members(w, pid)[0]
	News.learn(w, someone, {"k": "raided", "p": pid, "t": w.time, "n": 4})
	if not Known.of(w, pid).is_empty():
		return "a villager's news reached the household's book: %s" % [Known.of(w, pid)]
	return ""


func a_visit_is_seen() -> String:
	var w := _world()
	var pid := _other(w)
	w.entities[w.homestead].ai.erase(Known.KEY)
	var pc = w.pc_entity()
	var a := Places.area(w, pid)
	for dy in a.size.y:
		for dx in a.size.x:
			var p := a.position + Vector2i(dx, dy)
			if w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				break
		if w.map.place_at(pc.pos).get("id", "") == pid:
			break
	Known.visit(w, defs)
	var k := Known.of(w, pid)
	var n := Places.members(w, pid).filter(func(o): return not o.ai.has("trader")).size()
	if int(k.get("v", -1)) != w.time or int(k.get("n", -1)) != n or not k.has("b"):
		return "a visit left %s (%d live there)" % [k, n]
	return ""


func trouble_is_dated_and_fades() -> String:
	var w := _world()
	var pid := _other(w)
	w.entities[w.homestead].ai.erase(Known.KEY)
	var teller = Places.members(w, pid)[0]
	w.time += 3 * Clock.DAY
	News.learn(w, w.pc_entity(), {"k": "raided", "p": pid, "t": w.time - Clock.DAY, "n": 4, "nm": ""}, teller.id)
	var s := Known.summary(w, defs, pid)
	if not String(s.trouble).contains("aided 1d ago"):
		return "trouble reads \"%s\"" % s.trouble
	w.time += (Known.TROUBLE_DAYS + 1) * Clock.DAY
	s = Known.summary(w, defs, pid)
	if String(s.trouble) != "":
		return "a raid %d days ago still on the row: %s" % [Known.TROUBLE_DAYS + 2, s.trouble]
	return ""


func the_ways_piece_carries_people_and_standing() -> String:
	var w := _world()
	w.time += Clock.DAY
	var pid := _other(w)
	News.day(w, defs)
	var e = Places.members(w, pid)[0]
	for it in e.ai.get("news", []):
		if String(it.k) == "ways" and String(it.p) == pid:
			if not it.has("m") or not it.has("b"):
				return "the ways piece has no count or standing: %s" % [it]
			if int(it.m) != Places.members(w, pid).filter(func(o): return not o.ai.has("trader")).size():
				return "the count %d is not its people" % int(it.m)
			return ""
	print("  (no ways for %s yet: its bent isn't formed)" % pid)
	return ""


func what_is_known_survives_a_reload() -> String:
	var w := _world()
	var pid := _other(w)
	News.learn(w, w.pc_entity(), {"k": "ways", "p": pid, "s": "magic", "t": w.time, "m": 3, "b": 1}, Places.members(w, pid)[0].id)
	var back := _reload(w)
	if back == null or Known.of(back, pid) != Known.of(w, pid):
		return "reloaded: %s, was %s" % [Known.of(back, pid) if back != null else "-", Known.of(w, pid)]
	if Known.summary(back, defs, pid).line != Known.summary(w, defs, pid).line:
		return "the summary differs after a reload"
	return ""


func an_old_world_begins_its_book_from_what_was_heard() -> String:
	var w := _world()
	var pid := _other(w)
	var pc = w.pc_entity()
	w.entities[w.homestead].ai.erase(Known.KEY)
	# as a world from before the book: the news in the player's head, nothing written down
	pc.ai["news"] = [{"k": "ways", "p": pid, "s": "anti_magic", "t": w.time, "id": "ways|%s|anti_magic" % pid, "by": -1, "got": w.time}]
	var back := _reload(w)
	if back == null:
		return "didn't reload"
	var line := String(Known.summary(back, defs, pid).line)
	if not line.to_lower().contains("against magic"):
		return "loaded, the book says \"%s\"" % line
	var again := _reload(back)
	if again == null or _text(again) != _text(back):
		return "a second reload isn't the same world"
	return ""


# --- the player's world -----------------------------------------------------------------------

func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world: skipped)")
		return ""
	var r: Dictionary = Store.read_world_file(playtest, defs)
	var w = r.world
	if w == null:
		return "didn't load: %s" % r.error
	w._defs = defs
	var home := Places.home_id(w, w.pc_entity())
	var p := _place(w, home)
	if p.is_empty() or not p.has("base"):   # 0.88: the player's world of 13-12 lives in a village they founded (0.83 Strike Out): no map area of its own to grow from
		print("  %s (%s): a founded village, not one of the map's: nothing to grow from" % [Places.label(w, home), home])
		return ""
	print("  %s (%s): map area %s, grown to %s" % [Places.label(w, home), home, p.base, p.area])
	for q in w.map.places:
		if q.has("base") and q.area != q.base:
			print("    %s: %s -> %s" % [q.id, q.base, q.area])
	if home == "" or (p.area as Rect2i) == (p.base as Rect2i):
		return "the player's home didn't grow over what was built about it"
	# every building of the household (as the burial ground's footprint finds them) is in it
	var v: Array = Graves._village(w, defs, home)
	var out := 0
	for part in v[1]:
		if not (p.area as Rect2i).encloses(part):
			out += 1
			var s = w.structure_at(part.position)
			print("    left out: %s at %s" % [s.type if s != null else "a plan", part])
	if out > 0:
		print("    %d of %d of the village's buildings left out (plans not yet built count only once built; anything else would run into another place)" % [out, v[1].size()])
	var back = _reload(w)
	if back == null or Places.area(back, home) != Places.area(w, home):
		return "reloaded, the area differs"
	var why := _invariants(w, "loaded")
	if why != "":
		print("  " + why)
	for i in 3:
		Commands.apply(w, defs, {"type": "advance", "seconds": 10 * Clock.MINUTE})
	var bad := Invariants.check(w, defs)
	print("  half an hour on: %d invariant complaint(s)%s" % [bad.size(), (": " + "; ".join(bad)) if not bad.is_empty() else ""])
	print("  realm: " + " | ".join(Known.villages(w, defs, home).map(func(pid): return "%s: %s %s" % [Places.label(w, pid), Known.summary(w, defs, pid).line, Known.summary(w, defs, pid).trouble])))
	return ""
