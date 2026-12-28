extends SceneTree
## 1.3 notes: the designer's smaller asks for 1.3, each a named scenario.
##  - thornwall_bushes: a thornwall is sung from a berry bush as from a standing tree (oaksong.gd)
##  - thornwall_move_cancels: pressing the pad another way stops singing a thornwall as you walk, as it
##    stops laying a path (main.gd `_crosses_laying`, `_stop_paving`; the sim's `sing_walk ""`)
##  - fish_trap_water: a fish trap set from the bank goes into the water beside you (snares.gd)
##  - band_companion_food: a band member's companion has its own food packed for the trip, from its own
##    diet, and eats it out of the pack away from home (trip_kit.gd, companion.gd)
##  - fire_kids_safe: children get clear of a burning building and stand somewhere safe (children.gd)
##  - band_standin_note: a stand-in sends no war party and changes no settings, and the words say so
##  - vision_wizard_camp: the wizard's dream has a camp in the woods behind the pair (vision.gd)
##  - forge_fuel_words: the forge says how long its fuel lasts at work and banked (fire.gd, main.gd)
##  - omen_says_why: an omen over someone says why it points at them (omens.gd, aim_text.gd)
##  - teachers_more: News, Teachers lists teachers of recipes, buildings, and skills (news_find.gd)
##  - band_raze: razing is a raiding band's order, each building set alight by someone with a torch
## tests/test_notes130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_notes130.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Far := preload("res://sim/systems/far.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Forays := preload("res://sim/systems/forays.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Snares := preload("res://sim/systems/snares.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Children := preload("res://sim/systems/children.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Vision := preload("res://sim/systems/vision.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Omens := preload("res://sim/systems/omens.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const NewsFind := preload("res://sim/systems/news_find.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Salt := preload("res://sim/systems/salt.gd")
const AimText := preload("res://view/aim_text.gd")
const Help := preload("res://view/help.gd")
const Main := preload("res://view/main.gd")
const Args := preload("res://tools/args.gd")

const WALL := "sing_thornwall"
const GATE := "sing_thorn_gate"
const FISH := "fish_trap"
const UTC := "2026-01-01T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["thornwall_from_a_bush", "moving_another_way_stops_the_thornwall", "fish_trap_goes_into_the_water",
			"a_companion_eats_its_own_food_on_a_trip", "children_get_clear_of_a_fire", "a_stand_in_sends_no_war_party_and_says_so",
			"the_wizards_camp_in_the_woods", "the_forge_says_both_burns", "an_omen_says_why", "teachers_of_recipes_buildings_and_skills",
			"a_raiding_band_razes_on_order", "help_says_so"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _strip(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 3)]


func _type_at(w: World, p: Vector2i) -> String:
	var s = w.structure_at(p)
	return "" if s == null else String(s.type)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _far_from_places(w: World, p: Vector2i, d: int) -> bool:
	for pl in w.map.places:
		if Places.area(w, String(pl.id)).grow(d).has_point(p):
			return false
	return true


## A run of `n` grass tiles going east, outside every place, nothing built on or beside it.
func _grass_run(w: World, n: int, near := Vector2i(80, 140)) -> Array:
	for r in 80:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var a := near + Vector2i(dx, dy)
				var ok := true
				for k in n:
					for yy in [-1, 0, 1]:
						var p := a + Vector2i(k, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
							ok = false
				if ok:
					var out := []
					for k in n:
						out.append(a + Vector2i(k, 0))
					return out
	return []


## Standing woods on `p` (a tree grown there: nothing felled).
func _tree_at(w: World, p: Vector2i) -> void:
	Work.work_out(w, defs, p, "forest")
	for pid in ["fell_timber", "cut_poles", "chop_firewood"]:
		if w.depleted.has(pid):
			w.depleted[pid].erase(p)


func _until_done(w: World, e, most := 6 * Clock.HOUR) -> void:
	var end := w.time + most
	while e.action != null and w.time < end:
		Sim.step(w, defs)
		if w.time % 600 == 0:
			_feed(e)


func _person(w: World, name: String, place: String, traits: Array, regard := 60.0) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	if Inventory.count(e.inventory, "spear") == 0:
		_give(w, e.inventory, "spear", 1)
	return e


## `people` set down beside `at`, awake and in the bubble.
func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at) if e.id != w.pc else e.pos
		e.action = null


## A bank tile (walkable, open water beside it) far from every place.
func _bank(w: World) -> Vector2i:
	for y in range(2, w.map.height - 2):
		for x in range(2, w.map.width - 2):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and not w.map.has_tag(p, "water") and Snares.ground_ok(w, p, FISH) and w.structure_at(p) == null \
					and _far_from_places(w, p, 20) and Snares.water_spot(w, p, true).x >= 0:
				return p
	return Vector2i(-1, -1)


# --- thornwall ------------------------------------------------------------------------------------

func thornwall_from_a_bush() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	if run.is_empty():
		return "no open ground to test on"
	pc.skills["oaksinging"] = 2.0
	_feed(pc)
	pc.pos = run[0]
	var why: String = Work.check(w, defs, pc, WALL).why
	if why == "" or not why.contains("bush"):
		return "on open grass it is refused, and the words name a bush: '%s'" % why
	w.map.set_terrain(run[2], Oaksong.BUSH)
	pc.pos = run[2]
	var c: Dictionary = Work.check(w, defs, pc, WALL)
	if c.why != "" or c.source != run[2]:
		return "standing in a berry bush, the song is allowed on it: '%s' %s" % [c.why, c.get("source")]
	if Commands.apply(w, defs, {"type": "work", "process": WALL, "repeat": false}) != "":
		return "the song refused in the bush"
	_until_done(w, pc)
	if _type_at(w, run[2]) != "thornwall" or not w.map.walled(run[2]):
		return "no thornwall where the bush grew: %s" % _type_at(w, run[2])
	if w.map.terrain_at(run[2]) == Oaksong.BUSH:
		return "the bush is still a bush under the wall"
	# a gate is sung from a bush beside a thornwall, as from a tree
	w.map.set_terrain(run[3], Oaksong.BUSH)
	pc.pos = run[3] + Vector2i(0, 1)
	var g: Dictionary = Work.check(w, defs, pc, GATE)
	if g.why != "":
		return "a gate beside a thornwall and a bush refused: '%s'" % g.why
	# a bush stripped bare is no bush to sing from
	w.map.set_terrain(run[5], Oaksong.BUSH)
	if not Oaksong.wall_ok(w, defs, run[5]):
		return "a bush is a place to sing a thornwall from"
	print("  a thornwall sung from a berry bush; a gate beside it allowed; on grass: '%s'" % why)
	return _problems(w)


func moving_another_way_stops_the_thornwall() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	pc.skills["oaksinging"] = 2.0
	_feed(pc)
	for k in [1, 2]:
		_tree_at(w, run[k])
	pc.pos = run[0]
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"}) != "":
		return "singing as you walk refused: %s" % Oaksong.walk_refusal(w, defs, pc)
	if Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0}) != "":
		return "the step east refused"
	var owed := false
	for k in 4000:
		Sim.step(w, defs)
		if pc.action != null and pc.action.has("thorn"):
			owed = true
			break
		if pc.action == null or (pc.action.has("dir") and pc.action.path.is_empty()):
			Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	if not owed or pc.pos != run[1]:
		return "the walk should stop on the tree to sing it (at %s, owed %s)" % [pc.pos, owed]
	if not Main._crosses_laying(pc, Vector2i(0, 1)):
		return "a fresh press south, mid-song, doesn't count as crossing the walk"
	if Main._crosses_laying(pc, Vector2i(1, 0)):
		return "pressing the same way again stops it (it should keep singing)"
	if Commands.apply(w, defs, {"type": "sing_walk", "wall": ""}) != "":   # (what the screen's `_stop_paving` sends)
		return "stopping refused"
	if pc.ai.has(Oaksong.WALKING) or pc.action.has("thorn"):
		return "stopped, the song is still owed or still on (%s)" % [pc.action]
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 0, "dy": 1})
	var t0 := w.time
	while pc.pos == run[1] and w.time - t0 < Clock.HOUR:
		Sim.step(w, defs)
	if pc.pos == run[1]:
		return "the step south never went"
	if _type_at(w, run[1]) != "" or w.map.terrain_at(run[1]) != "forest":
		return "the tree half sung became %s (%s): it should be left as it was" % [_type_at(w, run[1]), w.map.terrain_at(run[1])]
	print("  the press south stopped the song on the tree; the tree left standing, the step went south")
	return _problems(w)


# --- fish traps -------------------------------------------------------------------------------------

func fish_trap_goes_into_the_water() -> String:
	var w := _world()
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # summer
	var pc := w.pc_entity()
	var bank := _bank(w)
	if bank.x < 0:
		return "no bank to test on"
	pc.pos = bank
	_strip(w, pc.inventory, FISH)
	_give(w, pc.inventory, FISH, 2)
	var why: String = Work.check(w, defs, pc, "set_fish_trap").why
	if why != "":
		return "set from the bank refused: '%s'" % why
	var want := Snares.water_spot(w, bank)
	Work._complete(w, defs, pc, "set_fish_trap", null)
	var traps: Array = Snares.all(w, FISH)
	if traps.size() != 1:
		return "one trap set: %d" % traps.size()
	var at := Snares.pos_of(traps[0])
	if at == bank or at != want or not Snares._open(w, at) or maxi(absi(at.x - bank.x), absi(at.y - bank.y)) != 1:
		return "the trap should be in the water beside the bank: at %s, bank %s" % [at, bank]
	var open := 0
	for k in 4:
		if Snares._open(w, at + Snares.SIDES[k]):
			open += 1
	if open < Snares.WAY_PAST:
		return "the player's first choice leaves boats a way past: %d open sides" % open
	if Snares.ground(w, at, FISH) <= 0.0 or Snares.day_chance(w, defs, traps[0]) <= 0.0:
		return "a trap in the water catches fish (ground %.2f)" % Snares.ground(w, at, FISH)
	if not Work.placed(w, defs, pc, "collect_fish_trap"):
		return "from the bank, taking it up is offered"
	var ev = _events(w, "snare_set").back()
	if Vector2i(int(ev.data.x), int(ev.data.y)) != at:
		return "the event says where it went: %s" % [ev.data]
	# every water tile beside taken: no free water, and it says so
	for d in Snares.SIDES:
		var q: Vector2i = bank + d
		if Snares._open(w, q) and w.structure_at(q) == null:
			Snares._raise(w, defs, q, pc.id, Places.home_id(w, pc), FISH)
	why = Work.check(w, defs, pc, "set_fish_trap").why
	if not why.contains("free water"):
		return "with no free water beside, refused and said: '%s'" % why
	# away from water: from the bank
	pc.pos = Places.area(w, Places.home_id(w, pc)).get_center()
	why = Work.check(w, defs, pc, "set_fish_trap").why
	if not why.contains("bank"):
		return "away from water: '%s'" % why
	print("  set from %s into the water at %s (%d open sides); refused with nowhere free" % [bank, at, open])
	return _problems(w)


# --- a companion's food -----------------------------------------------------------------------------

## A housemate with a store at home full of meat, and (with `dog`) a dog of their own.
func _keeper_world(dog: bool) -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var e = Places.members(w, home).filter(func(o): return o.id != pc.id)[0]
	var area := Places.area(w, home)
	e.pos = area.get_center()
	var store = Places.stores(w, defs, area)[0]
	_give(w, store.storage, "dried_meat", 20)
	_give(w, store.storage, "dried_fish", 20)
	var d = null
	if dog:
		d = Animals.spawn_at(w, defs, "dog", e.pos + Vector2i(1, 0))
		Social.form(w, "companion", d.id, e.id)
	return [w, e, d]


func _eats_count(e, eats: Array) -> int:
	var n := 0
	for it in eats:
		n += Inventory.count(e.inventory, String(it))
	return n


func a_companion_eats_its_own_food_on_a_trip() -> String:
	if not defs.has("animals", "dog"):
		return "no dog in the data"
	var eats: Array = defs.get_def("animals", "dog").get("tames", {}).get("eats", [])
	var a := _keeper_world(false)
	var b := _keeper_world(true)
	var tr := {"k": "hunt", "x": a[1].pos.x + 120, "y": a[1].pos.y}
	var n0 := _eats_count(a[1], eats)
	var n1 := _eats_count(b[1], eats)
	TripKit.draw(a[0], defs, tr, a[1], {int(a[1].id): true})
	TripKit.draw(b[0], defs, tr, b[1], {int(b[1].id): true})
	var plain := _eats_count(a[1], eats) - n0
	var with_dog := _eats_count(b[1], eats) - n1
	if with_dog <= plain:
		return "with a dog, more of what a dog eats is packed (%d with, %d without)" % [with_dog, plain]
	# away from home, the dog eats from its keeper's pack
	var w: World = b[0]
	var e = b[1]
	var d = b[2]
	e.pos = e.pos + Vector2i(70, 0)
	if not w.map.walkable(e.pos):
		e.pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE), e.pos)
	d.pos = e.pos + Vector2i(1, 0)
	d.ai["fed_day"] = Clock.day(w.time) - 5
	d.needs["food"] = 20.0
	var before := _eats_count(e, eats)
	Companion._villagers(w, defs, d, {})
	if _eats_count(e, eats) >= before:
		return "away from home, the dog should eat from its keeper's pack (%d -> %d)" % [before, _eats_count(e, eats)]
	if float(d.needs.get("food", 0.0)) <= 20.0:
		return "the dog fed from the pack is less hungry"
	print("  packed for the dog: %d more of its food than without; away, it ate from the pack (%d -> %d)" % [with_dog - plain, before, _eats_count(e, eats)])
	return _problems(w)


# --- children and fire ------------------------------------------------------------------------------

func _year() -> int:
	return Clock.year_seconds(defs.config.calendar)


## A child of six of a couple at the player's home, and the building its bed is in.
func _child_world() -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	var ms: Array = Places.members(w, home).filter(func(m): return m.id != pc.id)
	if ms.size() < 2:
		return [w, null, null]
	for m in [ms[0], ms[1]]:
		m.born = w.time - 25 * _year()
		m.ai.erase("last_child")
	if Fellowship.partner_of(w, ms[0]) == null:
		Social.form(w, "partner", ms[0].id, ms[1].id, {}, true)
	var c = Children.bear(w, defs, ms[0], ms[1], home)
	if c == null:
		return [w, null, null]
	c.born = w.time - 6 * _year()
	pc.ai.erase("newborn")
	var hut = null
	for s in w.structures:
		if c.bed != null and Burning._rect(defs, s).has_point(c.bed) and defs.get_def("structures", s.type).has("footprint") and Burning._rect(defs, s).get_area() > 1:
			hut = s
			break
	return [w, c, hut]


func children_get_clear_of_a_fire() -> String:
	var r := _child_world()
	var w: World = r[0]
	var c = r[1]
	var hut = r[2]
	if c == null or hut == null:
		return "no child with a bed in a building to test on"
	var pc := w.pc_entity()
	pc.pos = Places.area(w, Places.home_id(w, pc)).get_center()
	c.pos = c.bed
	w.time = Clock.day(w.time) * Clock.DAY + 23 * Clock.HOUR   # night: abed
	Children.minute(w, defs)
	hut["fire"] = {"h": 0.5, "b": 0.0, "by": pc.id, "t": w.time, "c": 1}
	w.index_structures(defs)
	var rect := Burning._rect(defs, hut)
	var steps := 0
	for i in 60:
		w.time += Clock.MINUTE
		var was: Vector2i = c.pos
		Children.minute(w, defs)
		if c.pos != was:
			steps += 1
		if Children._gap(rect, c.pos) >= Children.SAFE_GAP:
			break
	if Children._gap(rect, c.pos) < Children.SAFE_GAP or not c.ai.has("safe"):
		return "the child should get clear of the fire: %d tiles off, at %s (safe %s)" % [Children._gap(rect, c.pos), c.pos, c.ai.get("safe")]
	if steps < 2:
		return "the child walks out a step at a time (%d steps)" % steps
	var stood: Vector2i = c.pos
	for i in 10:
		w.time += Clock.MINUTE
		Children.minute(w, defs)
	if Children._gap(rect, c.pos) < Children.SAFE_GAP:
		return "it stays clear while the fire burns (back to %s)" % c.pos
	hut.erase("fire")
	w.index_structures(defs)
	w.time += Clock.MINUTE
	Children.minute(w, defs)
	if c.ai.has("safe"):
		return "the fire out, the child carries on (safe still %s)" % [c.ai.safe]
	# away from the player: set down somewhere safe at once
	var r2 := _child_world()
	var w2: World = r2[0]
	var c2 = r2[1]
	var hut2 = r2[2]
	w2.pc_entity().pos = Places.area(w2, Places.home_id(w2, w2.pc_entity())).get_center() + Vector2i(120, 0)
	w2.time = Clock.day(w2.time) * Clock.DAY + 23 * Clock.HOUR
	Children.minute(w2, defs)
	hut2["fire"] = {"h": 0.5, "b": 0.0, "by": w2.pc, "t": w2.time, "c": 1}
	w2.index_structures(defs)
	w2.time += Clock.MINUTE
	Children.minute(w2, defs)
	if Children._gap(Burning._rect(defs, hut2), c2.pos) < Children.SAFE_GAP:
		return "away from the player, the child is set down clear at once (at %s)" % c2.pos
	print("  the child walked %d steps out to %s, %d tiles clear, stood there, and carried on once it was out" % [steps, stood, Children._gap(rect, stood)])
	return _problems(w)


# --- the stand-in -----------------------------------------------------------------------------------

func a_stand_in_sends_no_war_party_and_says_so() -> String:
	var w := _world()
	Far.ensure(w, defs)
	var pc := w.pc_entity()
	var pe = Trouble.place_entity(w, "homestead")
	pe.ai["head"] = pc.id
	var minder = _person(w, "Mira", "homestead", ["bold", "steady"], 40.0)
	minder.attributes["willpower"] = 16
	var a = _person(w, "Ost", "homestead", ["bold", "ambitious"], 60.0)
	var b = _person(w, "Pell", "homestead", ["bold", "curious"], 60.0)
	var to := "deep" if not Trip.target_of(w, defs, pc, "hunt", "deep").is_empty() else "woods"
	if Commands.apply(w, defs, {"type": "trip_set", "k": "hunt", "to": to}) != "":
		return "a hunt can be set"
	_place_at(w, pc.pos, [a, b])
	Commands.apply(w, defs, {"type": "ask_join", "of": a.id})
	Commands.apply(w, defs, {"type": "ask_join", "of": b.id})
	if Commands.apply(w, defs, {"type": "set_out", "stand_in": minder.id}) != "":
		return "setting out with a stand-in"
	if Trouble.decider(w, defs, "homestead") != minder:
		return "the stand-in decides for home while the head is out"
	if Trouble.away_head(w, defs, "homestead", minder) == null:
		return "the stand-in is known as one minding home for someone away"
	if not Forays.weigh(w, defs, "homestead").is_empty():
		return "a stand-in sends no war party"
	if Trouble.setting_refusal(w, defs, "homestead", minder, "the project") == "":
		return "a stand-in changes no settings"
	for words in [Main.STAND_IN_WORDS, Main.STAND_IN_MORE]:
		if not words.contains("no war parties") or not (words.contains("changes no settings") or words.contains("Settings wait")):
			return "the stand-in's words say only what is true: '%s'" % words
		if words.contains("raise") or words.contains("send war"):
			return "the words still promise war parties: '%s'" % words
	print("  the stand-in decides for home, sends no war party, and changes no settings; the row says so")
	return _problems(w)


# --- the wizard's camp ------------------------------------------------------------------------------

func the_wizards_camp_in_the_woods() -> String:
	var r := World.new()
	r.found(defs, 7, UTC, true, {"pc": {"name": "Ashlin", "colour": "#3a6ea5", "hair": "2:1", "skin": 3}})
	r._defs = defs
	var sc: Dictionary = Vision.build(defs, r, "wizard", "2026-12-22T00:00:00Z")
	var w = sc.world
	var you = w.pc_entity()
	if not sc.has("fire_at"):
		return "no camp laid in the wizard's scene"
	var fire := Vector2i(int(sc.fire_at[0]), int(sc.fire_at[1]))
	var cf = w.structure_at(fire)
	if cf == null or String(cf.type) != "campfire" or fire.x >= you.pos.x:
		return "a campfire behind the pair, to their left: %s (the wizard at %s)" % [fire, you.pos]
	var lean = null
	for s in w.structures:
		if String(s.type) == "lean_to":
			lean = s
	if lean == null or int(lean.pos[0]) >= fire.x:
		return "a lean-to beyond the fire, to the left"
	var trees_left := 0
	var trees_right := 0
	for y in range(you.pos.y - Vision.WOODS_ROWS, you.pos.y + Vision.WOODS_ROWS + 1):
		for x in w.map.width:
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.terrain_at(p) == "forest":
				if x < fire.x:
					trees_left += 1
				elif x > you.pos.x:
					trees_right += 1
	if trees_left < 12 or trees_right > 0:
		return "woods off to the left (%d trees), none on the pack's side (%d)" % [trees_left, trees_right]
	if Fire.lit(cf):
		return "the fire is laid cold for the fight (a lit fire is a refuge the pack won't come into)"
	var t0: int = w.time
	while w.time < Vision.end_of(sc, t0):
		Vision.advance(defs, sc, 60)
	if not sc.has("over_at") or load("res://sim/systems/arena.gd").over(w, defs) != "won":
		return "the fight is still won (%s)" % load("res://sim/systems/arena.gd").over(w, defs)
	var lit_after := _events(w, "fed_fire").filter(func(ev): return int(ev.t) >= int(sc.over_at) and int(ev.data.get("fire", -1)) == int(cf.id) and bool(ev.data.get("lit", false)))
	var cooked := _events(w, "made").filter(func(ev): return int(ev.t) >= int(sc.over_at) and String(ev.data.get("process", "")) == "cook_meat")
	var sat := 0
	for fid in w.arena.sides.you:
		var e = w.entities[int(fid)]
		if e.alive and e.ai.has(Vision.SIT) and maxi(absi(e.pos.x - fire.x), absi(e.pos.y - fire.y)) <= 1:
			sat += 1
	if lit_after.is_empty() or cooked.is_empty() or sat < 2:
		return "after the fight, the camp's own fire lit %d, meat cooked %d, %d sat by it" % [lit_after.size(), cooked.size(), sat]
	print("  campfire at %s, lean-to at %s, %d trees to the left; the pack seen off, the fire lit, %d rounds of meat cooked" % [fire, Vector2i(int(lean.pos[0]), int(lean.pos[1])), trees_left, cooked.size()])
	return ""


# --- the forge's fuel -------------------------------------------------------------------------------

func the_forge_says_both_burns() -> String:
	if not defs.has("structures", "forge"):
		return "no forge in the data"
	var w := _world()
	var b: Dictionary = defs.get_def("structures", "forge").burns
	var f := {"id": 999999, "type": "forge", "pos": [0, 0], "fuel": 5.0}
	var l: Array = Fire.lasts(defs, f)
	if l.size() != 2 or absf(float(l[0]) - 5.0 / float(b.banked_per_hour)) > 0.01 or absf(float(l[1]) - 5.0 / float(b.fuel_per_hour)) > 0.01:
		return "the hours it lasts, banked and at work: %s" % [l]
	var banked := Main.fuel_state_of(w, defs, f, "")
	if not banked.begins_with("Banked down") or not banked.contains("banked") and not banked.contains("of work at it"):
		return "banked down, it says both: '%s'" % banked
	if not banked.contains(Main.lasts_words(float(l[0]))) or not banked.contains(Main.lasts_words(float(l[1])) + " of work"):
		return "the two spans: '%s' (%s, %s)" % [banked, Main.lasts_words(float(l[0])), Main.lasts_words(float(l[1]))]
	f[Fire.STOKED] = w.time + Clock.HOUR
	var at_work := Main.fuel_state_of(w, defs, f, "")
	if not at_work.begins_with("Burning") or not at_work.contains("of work left") or not at_work.contains("banked"):
		return "worked at, it says both: '%s'" % at_work
	# a campfire (never banked) keeps its own words
	var cf := {"id": 999998, "type": "campfire", "pos": [0, 0], "fuel": 2.0}
	if Main.fuel_state_of(w, defs, cf, "kept") != "kept" or not Fire.lasts(defs, cf).is_empty():
		return "a fire that never banks keeps its own words"
	for h in [0.5, 5.0, 30.0, 504.0]:
		if Main.lasts_words(h).is_empty():
			return "a span in words"
	if Main.lasts_words(504.0) != "21 days" or Main.lasts_words(48.0) != "2 days":
		return "spans as speech says them: %s, %s" % [Main.lasts_words(504.0), Main.lasts_words(48.0)]
	print("  '%s' / '%s'" % [banked, at_work])
	return ""


# --- omens ------------------------------------------------------------------------------------------

func an_omen_says_why() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var o = Places.members(w, Places.home_id(w, pc)).filter(func(x): return x.id != pc.id)[0]
	o.pos = pc.pos + Vector2i(6, 0)
	if not w.map.walkable(o.pos):
		o.pos = Places.free_beside(w, Rect2i(o.pos, Vector2i.ONE), pc.pos)
	var lines := PackedStringArray()
	for sk in ["melee", "ranged", "foraging"]:
		if not defs.has("skills", sk):
			continue
		pc.skills[sk] = 1.0
		o.skills[sk] = 12.0
		var t: Dictionary = Omens._better(w, defs, pc, sk)
		if t.is_empty() or String(t.get("skill", "")) != sk:
			return "the omen's target carries why: %s" % [t]
		Omens.show(w, defs, pc, t)
		var ev = _events(w, "omen").back()
		if String(ev.data.get("skill", "")) != sk:
			return "the omen's event carries the skill: %s" % [ev.data]
		var said := AimText.omen(w, ev)
		var want: String = {"melee": "who fights better than you", "ranged": "who shoots better than you"}.get(sk, "who is better at %s than you" % String(defs.get_def("skills", sk).get("label", sk)).to_lower())
		if not said.contains(String(ev.data.name)) or not said.contains(want):
			return "the omen says why it points at them: '%s' (want '%s')" % [said, want]
		lines.append(said)
	Social.shift(w, o.id, pc.id, 90.0 - Social.opinion(w, o.id, pc.id))
	var f: Dictionary = Omens._fond(w, defs, pc)
	if not f.is_empty():
		Omens.show(w, defs, pc, f)
		var said := AimText.omen(w, _events(w, "omen").back())
		if not said.contains("who thinks well of you"):
			return "someone fond of you: '%s'" % said
		lines.append(said)
	print("  " + "\n  ".join(lines))
	return ""


# --- teachers ---------------------------------------------------------------------------------------

func teachers_of_recipes_buildings_and_skills() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var m = Places.members(w, Places.home_id(w, pc)).filter(func(x): return x.id != pc.id)[0]
	var recipe := ""
	var plan := ""
	for k in Knowledge.learnable(defs):
		if Knowledge.knows(w, defs, pc, k) or Knowledge.knows(w, defs, m, k):
			continue
		var sk := String(defs.get_def("processes", Knowledge.id_of(k)).get("skill", ""))
		if sk != "" and bool(defs.get_def("skills", sk).get("taught_gated", false)):
			continue
		if String(k).begins_with(Knowledge.STRUCTURE):
			if plan == "":
				plan = k
		elif recipe == "":
			recipe = k
	if recipe == "" or plan == "":
		return "nothing to test with (%s, %s)" % [recipe, plan]
	var before: Dictionary = NewsFind.teachers_more(w, defs, pc)
	Knowledge._add(m, recipe)
	Knowledge._add(m, plan)
	pc.skills["melee"] = 1.0
	m.skills["melee"] = 6.0
	var more: Dictionary = NewsFind.teachers_more(w, defs, pc)
	var mine := func(rows: Array): return rows.filter(func(r): return int(r.id) == int(m.id))
	var rr: Array = mine.call(more.recipes)
	var pr: Array = mine.call(more.plans)
	var sr: Array = mine.call(more.skills)
	if rr.is_empty() or not String(rr[0].what).contains(Knowledge.thing_words(defs, recipe)) and not String(rr[0].what).contains("more"):
		return "a teacher of a recipe you don't know: %s" % [rr]
	if pr.is_empty() or not String(pr[0].what).begins_with("knows how to build"):
		return "a teacher of a building you don't know: %s" % [pr]
	if sr.is_empty() or not String(sr[0].what).contains("melee"):
		return "someone who could better your melee: %s" % [sr]
	# nobody is listed for a skill the player hasn't, or for one they're near as good at
	m.skills["melee"] = 2.0
	if not mine.call(NewsFind.teachers_more(w, defs, pc).skills).filter(func(r): return String(r.what).contains("melee")).is_empty():
		return "someone barely better is no teacher"
	print("  %s, %s; %s, %s; %s, %s" % [rr[0].name, rr[0].what, pr[0].name, pr[0].what, sr[0].name, sr[0].what])
	return _problems(w)


# --- razing -----------------------------------------------------------------------------------------

func a_raiding_band_razes_on_order() -> String:
	var w := _world()
	Far.ensure(w, defs)
	var pc := w.pc_entity()
	if Commands.apply(w, defs, {"type": "raze"}) == "":
		return "the one-tap raze is gone"
	var a = _person(w, "Ost", "homestead", ["bold", "ambitious"], 70.0)
	var b = _person(w, "Pell", "homestead", ["bold", "curious"], 70.0)
	var target := ""
	for t in Trip.targets(w, defs, pc, "raid"):
		target = String(t.to)
		break
	if target == "" or Commands.apply(w, defs, {"type": "trip_set", "k": "raid", "to": target}) != "":
		return "a raid can be set (%s)" % target
	_place_at(w, pc.pos, [a, b])
	Commands.apply(w, defs, {"type": "ask_join", "of": a.id})
	Commands.apply(w, defs, {"type": "ask_join", "of": b.id})
	for e in [pc, a, b]:
		_strip(w, e.inventory, "torch")
	var store_before := 0
	var area := Places.area(w, "homestead")
	_give(w, Places.stores(w, defs, area)[0].storage, "torch", 4)
	if Commands.apply(w, defs, {"type": "set_out"}) != "":
		return "the raid sets out"
	if Inventory.count(a.inventory, "torch") < 1 or Inventory.count(b.inventory, "torch") < 1:
		return "a raid takes a torch each from home (%d, %d)" % [Inventory.count(a.inventory, "torch"), Inventory.count(b.inventory, "torch")]
	if Orders.raze_refusal(w, defs, pc) == "":
		return "at home there's nothing of theirs to raze"
	# at the village
	var there := Places.area(w, target)
	pc.pos = Vector2i(-1, -1)
	for y in range(there.position.y, there.end.y):
		for x in range(there.position.x, there.end.x):
			var q := Vector2i(x, y)
			if pc.pos.x < 0 and w.map.walkable(q) and w.structure_at(q) == null and not w.map.walled(q):
				pc.pos = q
	if pc.pos.x < 0:
		return "no open ground in %s" % target
	_place_at(w, pc.pos, [a, b])
	var why := Orders.raze_refusal(w, defs, pc)
	if why != "":
		return "leading a raid in their village, raze is allowed: '%s'" % why
	if Commands.apply(w, defs, {"type": "order", "o": "raze"}) != "":
		return "the order refused"
	if Orders.word(pc) != "raze" or String(Orders.of(pc).get("p", "")) != target:
		return "the order stands, for this village: %s" % [Orders.of(pc)]
	# each member: to the nearest building that burns, then a torch to it from beside it
	var to_burn: Array = Burning.to_burn(w, defs, target)
	var near = to_burn[0]
	var spot: Vector2i = load("res://sim/systems/ai.gd")._beside(w, defs, near, pc.pos)
	a.pos = spot
	a.action = null
	var fires0 := w.fires.size()
	var r: int = Orders.member_minute(w, defs, a, pc, Orders.of(pc))
	if r != Orders.TOOK or not near.has("fire") or w.fires.size() != fires0 + 1:
		return "beside a building with a torch, they set it alight (%d, fire %s)" % [r, near.has("fire")]
	var ev = _events(w, "set_alight").back()
	if int(ev.who[0]) != a.id:
		return "set alight by the member: %s" % [ev.who]
	if Inventory.count(a.inventory, "torch") != 0:
		return "the torch is spent in the thatch"
	b.pos = pc.pos
	b.action = null
	r = Orders.member_minute(w, defs, b, pc, Orders.of(pc))
	if r != Orders.TOOK or b.action == null or String(b.action.type) != "walk" or String(b.ai.get("goal", "")) != "raze":
		return "one with a torch further off walks to the next building (%s, %s)" % [r, b.action]
	r = Orders.member_minute(w, defs, a, pc, Orders.of(pc))
	if r != Orders.FOLLOW:
		return "with no torch left, they follow on (%d)" % r
	# a band not raiding has no such order; in your own village it is refused
	if Orders.refusal(w, defs, pc, "raze") != "" and Orders.word(pc) != "raze":
		return "(the order should still stand)"
	print("  a torch a head from home; %s set alight by the first, the second on the way, the first follows with none left" % String(near.type))
	return ""


# --- help -------------------------------------------------------------------------------------------

func help_says_so() -> String:
	var all := ""
	for k in Help.TITLES:
		all += Help.text(String(k), defs) + "\n"
	for want in ["stand under a tree or in a bush", "Moving another way stops it", "goes into the water beside you", "send no war parties",
			"an order to your band", "Raze the village", "recipe or a building you don't know"]:
		if not all.contains(want):
			return "Help says: %s" % want
	return ""
