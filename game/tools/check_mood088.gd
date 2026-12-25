extends SceneTree
## 0.88 "mood, pets, roads": needs well met lift mood past content (thriving reachable with every
## upper need well met, held down by any need gone wrong; thriving learns a little faster); a fed
## pet of one's own adds belonging once (the player and villagers alike; a starving one nothing);
## paths laid about home are a little comfort, and paving and a road to a neighbour a little draw.
## Also 0.88's keeping times for preserved food.
## tests/test_mood088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_mood088.gd [-- name ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Pets := preload("res://sim/systems/pets.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Work := preload("res://sim/systems/work.gd")

const UPPER := ["safety", "esteem", "comfort", "belonging", "purpose"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["well_met_lies_above_every_stage", "thriving_is_reachable", "teeth_hold_it_down", "thriving_learns_faster",
			"a_fed_pet_is_company", "a_starving_pet_gives_nothing", "a_dog_is_its_keepers_company",
			"paths_are_a_little_comfort", "roads_add_a_little_draw", "a_road_joins_a_village_off_the_road",
			"preserved_food_keeps_as_long_as_it_would"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	return w


func _folk(w: World, place: String) -> Array:
	return Places.members(w, place).filter(func(e): return e.kind == "person" and e.alive and e.id != w.pc and not e.ai.has("trader"))


## A person with every need set: the body's full, the upper ones at `upper` (need -> level).
func _set_needs(e, upper: Dictionary) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	for id in upper:
		e.needs[id] = float(upper[id])
	e.moodlets = []
	e.conditions = []
	e._stages = {}


func _well_levels() -> Dictionary:
	var out := {}
	for id in UPPER:
		out[id] = float(defs.get_def("needs", id).well.at_or_above)
	return out


func _belong_c() -> Dictionary:
	return defs.get_def("needs", "belonging").change


## A map place with folk and no pet of its own (no cat kept there, nobody with a dog).
func _petless_place(w: World) -> String:
	for pl in w.map.places:
		var pid := String(pl.id)
		if _folk(w, pid).size() < 2:
			continue
		if Livestock.owned(w, pid).any(func(a): return Pets.is_pet_kind(defs, String(a.animal))):
			continue
		if _folk(w, pid).any(func(p): return Pets.has_fed_pet(w, defs, p)):
			continue
		return pid
	return ""


func _next_hour(w: World) -> void:
	w.time += Clock.HOUR


# --- mood above content ------------------------------------------------------------------------

func well_met_lies_above_every_stage() -> String:
	for id in UPPER:
		var d: Dictionary = defs.get_def("needs", id)
		if not d.has("well"):
			return "%s has no well block" % id
		if float(d.well.at_or_above) <= float(d.stages[0].at_or_below) or float(d.well.mood) <= 0.0:
			return "%s: well %s against its first stage %s" % [id, d.well, d.stages[0]]
	for id in defs.ids("needs"):
		if int(defs.get_def("needs", id).tier) == 1 and defs.get_def("needs", id).has("well"):
			return "a body need (%s) lifts mood" % id
	return ""


func thriving_is_reachable() -> String:
	var w := _world()
	var e = _folk(w, String(w.map.places[0].id))[0] if not _folk(w, String(w.map.places[0].id)).is_empty() else w.pc_entity()
	var base: float = float(defs.config.person.base_mood)
	_set_needs(e, {})
	for id in UPPER:
		e.needs[id] = 50.0   # met, not well met: content
	var content := Needs.mood(defs, e)
	if content != base:
		return "everything met but nothing well met: %.1f, want the base %.0f" % [content, base]
	_set_needs(e, _well_levels())
	var thriving := Needs.mood(defs, e)
	print("  content %.0f; all five well met %.0f" % [content, thriving])
	if thriving < 80.0 or thriving > 90.0:
		return "all five well met: %.1f, want thriving 80-90" % thriving
	if thriving < float(defs.config.person.thriving_mood):
		return "all five well met is not thriving"
	for id in UPPER:
		if Needs.well_of(defs, e, id).is_empty():
			return "%s at its well level reads not well met" % id
	# one short of well: the lift goes, not the rest
	e.needs["esteem"] = float(defs.get_def("needs", "esteem").well.at_or_above) - 1.0
	if Needs.mood(defs, e) != thriving - float(defs.get_def("needs", "esteem").well.mood):
		return "esteem just short: %.1f" % Needs.mood(defs, e)
	return ""


func teeth_hold_it_down() -> String:
	var w := _world()
	var e = w.pc_entity()
	_set_needs(e, _well_levels())
	var top := Needs.mood(defs, e)
	# hungry and weak: the body's stage weighs as before, and nothing of the body lifts
	e.needs["food"] = 45.0
	var weak := Needs.mood(defs, e)
	if weak >= float(defs.config.person.thriving_mood) or top - weak < 12.0:
		return "weak from hunger with all else well met: %.1f (top %.1f)" % [weak, top]
	# lonely: belonging's stage replaces its lift
	_set_needs(e, _well_levels())
	e.needs["belonging"] = 20.0
	var lonely := Needs.mood(defs, e)
	if lonely >= top - 10.0:
		return "lonely: %.1f against %.1f" % [lonely, top]
	# the plain run of a village day (fed, sheltered, a friend or two): content, not thriving
	_set_needs(e, {"safety": 95.0, "esteem": 70.0, "comfort": 45.0, "belonging": 100.0, "purpose": 40.0})
	var ordinary := Needs.mood(defs, e)
	print("  top %.0f, weak from hunger %.0f, lonely %.0f, an ordinary villager %.0f" % [top, weak, lonely, ordinary])
	if ordinary >= float(defs.config.person.thriving_mood) or ordinary < float(defs.config.person.base_mood):
		return "an ordinary villager: %.1f, want content, not thriving" % ordinary
	return ""


func thriving_learns_faster() -> String:
	var w := _world()
	var e = w.pc_entity()
	_set_needs(e, {"safety": 50.0, "esteem": 50.0, "comfort": 50.0, "belonging": 50.0, "purpose": 50.0})
	e.skills["foraging"] = 5.0
	Work.grow_skill(defs, e, "foraging", 1.0)
	var plain: float = float(e.skills.foraging) - 5.0
	if Needs.thriving_mult(defs, e) != 1.0:
		return "content learns x %.2f" % Needs.thriving_mult(defs, e)
	_set_needs(e, _well_levels())
	e.skills["foraging"] = 5.0
	Work.grow_skill(defs, e, "foraging", 1.0)
	var thriving: float = float(e.skills.foraging) - 5.0
	var want: float = float(defs.config.person.thriving_learn)
	if absf(thriving / plain - want) > 0.001:
		return "thriving learns %.4f against %.4f: x %.3f, want x %.2f" % [thriving, plain, thriving / plain, want]
	return ""


# --- pets give belonging -----------------------------------------------------------------------------

func a_fed_pet_is_company() -> String:
	var w := _world()
	var pid := _petless_place(w)
	if pid == "":
		return "no petless village to try it in"
	var folk := _folk(w, pid)
	var npc = folk[0]
	var c := _belong_c()
	var before := Needs.belonging_target(w, defs, npc, c)
	var cat = Livestock.keep(w, defs, "cat", pid, Places.area(w, pid).get_center())
	_next_hour(w)
	if not Pets.has_fed_pet(w, defs, npc):
		return "a fed cat at home is not a pet of theirs"
	var with_cat := Needs.belonging_target(w, defs, npc, c)
	var per: float = float(c.per_pet)
	if absf(with_cat - minf(100.0, before + per)) > 0.001:
		return "a cat at home: belonging target %.1f -> %.1f, want +%.0f" % [before, with_cat, per]
	Livestock.keep(w, defs, "cat", pid, Places.area(w, pid).get_center())
	_next_hour(w)
	if Needs.belonging_target(w, defs, npc, c) != with_cat:
		return "a second cat added more: %.1f" % Needs.belonging_target(w, defs, npc, c)
	# the player, moved into the same household, has it the same way (parity)
	var pc = w.pc_entity()
	_set_needs(pc, {})
	var ppid := Places.home_id(w, pc)
	print("  belonging target %.0f -> %.0f with a cat (an NPC of %s); the player at %s had one: %s" % [before, with_cat, pid, ppid, Pets.has_fed_pet(w, defs, pc)])
	if ppid != "" and w.place_ids.has(ppid) and not Livestock.owned(w, ppid).any(func(a): return Pets.is_pet_kind(defs, String(a.animal))):
		var pb := Needs.belonging_target(w, defs, pc, c)
		Livestock.keep(w, defs, "cat", ppid, Places.area(w, ppid).get_center())
		_next_hour(w)
		var pa := Needs.belonging_target(w, defs, pc, c)
		if absf(pa - minf(100.0, pb + per)) > 0.001:
			return "the player's cat: %.1f -> %.1f, want +%.0f" % [pb, pa, per]
	elif not Pets.has_fed_pet(w, defs, pc):
		return "the player's home keeps a cat, but it is not theirs"
	if cat == null:
		return "no cat"
	return ""


func a_starving_pet_gives_nothing() -> String:
	var w := _world()
	var pid := _petless_place(w)
	if pid == "":
		return "no petless village to try it in"
	var npc = _folk(w, pid)[0]
	var c := _belong_c()
	var before := Needs.belonging_target(w, defs, npc, c)
	var cat = Livestock.keep(w, defs, "cat", pid, Places.area(w, pid).get_center())
	cat.needs["food"] = 5.0
	_next_hour(w)
	if Pets.has_fed_pet(w, defs, npc) or Needs.belonging_target(w, defs, npc, c) != before:
		return "a starving cat gives belonging: %.1f -> %.1f" % [before, Needs.belonging_target(w, defs, npc, c)]
	cat.needs["food"] = 80.0
	_next_hour(w)
	if not Pets.has_fed_pet(w, defs, npc):
		return "fed again, it doesn't count"
	cat.alive = false
	_next_hour(w)
	if Pets.has_fed_pet(w, defs, npc):
		return "a dead cat still counts"
	return ""


func a_dog_is_its_keepers_company() -> String:
	var w := _world()
	var pid := _petless_place(w)
	if pid == "":
		return "no petless village to try it in"
	var folk := _folk(w, pid)
	var keeper = folk[0]
	var other = folk[1]
	var c := _belong_c()
	var k0 := Needs.belonging_target(w, defs, keeper, c)
	var o0 := Needs.belonging_target(w, defs, other, c)
	var dog = Animals.spawn_at(w, defs, "dog", Places.area(w, pid).get_center())
	Social.form(w, "companion", dog.id, keeper.id)
	dog.needs["food"] = 100.0
	_next_hour(w)
	var k1 := Needs.belonging_target(w, defs, keeper, c)
	if absf(k1 - minf(100.0, k0 + float(c.per_pet))) > 0.001:
		return "the keeper's dog: %.1f -> %.1f" % [k0, k1]
	if Needs.belonging_target(w, defs, other, c) != o0:
		return "a housemate gets the keeper's dog"
	dog.needs["food"] = 5.0
	if Needs.belonging_target(w, defs, keeper, c) != k0:
		return "a starving dog still counts"
	return ""


# --- roads ---------------------------------------------------------------------------------------------

## Lays `n` tiles of `kind` about a place's middle, on ground that takes a path. The tiles laid.
func _pave(w: World, pid: String, kind: String, n: int) -> int:
	var a: Rect2i = Places.area(w, pid)
	var laid := 0
	for y in range(a.position.y - 4, a.end.y + 4):
		for x in range(a.position.x - 4, a.end.x + 4):
			if laid >= n:
				return laid
			var p := Vector2i(x, y)
			if Paths.ground_ok(w, p) and Paths.at(w, p) == "" and w.map.terrain_at(p) != "path" and w.map.terrain_at(p) != "village_ground":
				Paths.set_kind(w, defs, p, kind)
				laid += 1
	return laid


func paths_are_a_little_comfort() -> String:
	var w := _world()
	var pid := ""
	for pl in w.map.places:
		if _folk(w, String(pl.id)).size() >= 2:
			pid = String(pl.id)
			break
	var e = _folk(w, pid)[0]
	var c: Dictionary = Comfort.config(defs)
	Culture.day(w, defs)
	var p0: Dictionary = Comfort.parts(w, defs, e, c)
	var pv0 := Culture.paved(w, pid)
	var laid := _pave(w, pid, "stone_path", Paths.PAVED_FULL / Paths.PAVED_STONE)
	Culture.day(w, defs)
	var pv1 := Culture.paved(w, pid)
	var p1: Dictionary = Comfort.parts(w, defs, e, c)
	print("  %s: paved %d -> %d (%d stone tiles); comfort target %.1f -> %.1f" % [pid, pv0, pv1, laid, float(p0.target), float(p1.target)])
	if pv1 != 100:
		return "%d stone tiles: paved %d, want 100" % [laid, pv1]
	if absf(float(p1.get("paths", 0.0)) - float(c.paths)) > 0.001 or not p1.have.has("paths"):
		return "fully paved: comfort's paths %s, want %s" % [p1.get("paths"), c.paths]
	if float(p1.target) - float(p0.target) > float(c.paths) + 0.001 or float(c.paths) > 6.0:
		return "the comfort is more than a little: %.1f -> %.1f" % [float(p0.target), float(p1.target)]
	# the base and paths together reach Comfort's well met; the base alone does not
	var well: float = float(defs.get_def("needs", "comfort").well.at_or_above)
	if float(c.base) >= well or float(c.base) + float(c.paths) < well:
		return "comfort's well (%.0f) against its base %.0f and paths %.0f" % [well, float(c.base), float(c.paths)]
	# a trodden path is no road
	var w2 := _world()
	_pave(w2, pid, "worn_path", 30)
	Culture.day(w2, defs)
	if Culture.paved(w2, pid) != pv0:
		return "trodden paths count as paving: %d" % Culture.paved(w2, pid)
	return ""


func roads_add_a_little_draw() -> String:
	var w := _world()
	var t0 := Time.get_ticks_usec()
	var r: Dictionary = Paths.roads(w, defs)
	print("  Paths.roads, first (the joining walked): %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t0 = Time.get_ticks_usec()
	Paths.roads(w, defs)
	print("  Paths.roads, again (kept): %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	# the map's villages stand on its roads (the hermitage, a hut in the woods, does not)
	var lived := 0
	var off := []
	for pl in w.map.places:
		var pid := String(pl.id)
		if _folk(w, pid).is_empty():
			continue
		lived += 1
		if int(r[pid][1]) != 1:
			off.append(pid)
	print("  %d villages lived in; off the road: %s" % [lived, off])
	if lived == 0 or off.size() * 2 > lived or int(r.get("homestead", [0, 0])[1]) != 1:
		return "most of the map's villages should be joined by road: off it %s of %d" % [off, lived]
	Culture.day(w, defs)
	var pid := ""
	for pl in w.map.places:
		if not _folk(w, String(pl.id)).is_empty():
			pid = String(pl.id)
			break
	var f: Array = Culture.state(w, pid).f
	if f.size() != Culture.FACTORS.size() or int(f[5]) != roundi(Culture.JOINED_DRAW):
		return "%s's draw parts %s: want the roads part %d (joined, unpaved)" % [pid, f, roundi(Culture.JOINED_DRAW)]
	var d0 := Culture.draw(w, pid)
	_pave(w, pid, "stone_path", Paths.PAVED_FULL / Paths.PAVED_STONE)
	Culture.day(w, defs)
	var d1 := Culture.draw(w, pid)
	print("  %s: draw %d -> %d paved (roads part %s)" % [pid, d0, d1, Culture.state(w, pid).f[5]])
	if int(Culture.state(w, pid).f[5]) != roundi(Culture.ROADS_MOST) or Culture.ROADS_MOST > 6.0:
		return "paved and joined: roads part %s, want %d (small)" % [Culture.state(w, pid).f[5], roundi(Culture.ROADS_MOST)]
	if not Culture.reasons(w, pid, 6).any(func(x): return String(x[0]) == "paths and roads"):
		return "the Realm's reasons don't name the roads: %s" % [Culture.reasons(w, pid, 6)]
	return ""


func a_road_joins_a_village_off_the_road() -> String:
	var w := _world()
	var map = w.map
	var road := ["path", "village_ground", "ford"]
	# a road tile outside every place, and a straight way of open ground from it into the wilds
	var found := []
	for y in range(8, map.height - 8, 3):
		for x in range(8, map.width - 8, 3):
			var t := Vector2i(x, y)
			if map.terrain_at(t) != "path" or not map.place_at(t).is_empty():
				continue
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ok := true
				for k in range(1, 22):
					var p: Vector2i = t + dv * k
					if not map.in_bounds(p) or not Paths.ground_ok(w, p) or map.terrain_at(p) in road or not map.place_at(p).is_empty() or Paths.at(w, p) != "":
						ok = false
						break
				if not ok:
					continue
				var rect := Rect2i(t + dv * 16 - Vector2i(2, 2), Vector2i(5, 5))
				var clear := true
				for yy in range(rect.position.y - 2, rect.end.y + 2):
					for xx in range(rect.position.x - 2, rect.end.x + 2):
						var q := Vector2i(xx, yy)
						if not map.in_bounds(q) or map.terrain_at(q) in road or not map.place_at(q).is_empty():
							clear = false
				if clear:
					found = [t, dv, rect]
					break
			if not found.is_empty():
				break
		if not found.is_empty():
			break
	if found.is_empty():
		return "no open way off a road to try it on"
	# a village stands there (a place moved there for the test)
	var pl: Dictionary = map.places[0]
	var pid := String(pl.id)
	pl.area = found[2]
	var r: Dictionary = Paths.roads(w, defs)
	if int(r[pid][1]) != 0:
		return "a village off the road reads joined: %s at %s" % [r[pid], found[2]]
	for k in range(1, 15):
		Paths.set_kind(w, defs, found[0] + found[1] * k, "earth_path")
	r = Paths.roads(w, defs)
	if int(r[pid][1]) != 1:
		return "a laid path to the road doesn't join it: %s" % [r[pid]]
	return ""


# --- preserved food --------------------------------------------------------------------------------------

func preserved_food_keeps_as_long_as_it_would() -> String:
	var year: float = float(defs.config.calendar.season_days) * float(defs.config.calendar.seasons.size()) * 24.0
	var want := {"salted_fish": 3.0, "salted_meat": 1.5, "smoked_meat": 1.0, "smoked_fish": 0.5}
	for id in want:
		var h: float = float(defs.get_def("items", id).spoilage.fresh_for_hours)
		if absf(h - want[id] * year) > 0.5:
			return "%s keeps %.0f h (%.2f years), want %.1f years" % [id, h, h / year, want[id]]
	return ""
