extends SceneTree
## 0.45, graves and families (the player's notes): a body laid to rest under a headstone or a wooden
## marker, whose tap tells what the body's did; households bury their dead in rows in a burial
## ground near home (live, in the day step, and in worlds already full of bodies); graves carried
## and set down elsewhere; the family tree (parents, grandparents, siblings, partners, children,
## grandchildren; recovered from `born` events where no bond was kept); Perrin, who "joined and
## immediately left the homestead" in his story. tests/test_grave045.py runs it.
##   godot --headless --path game --script res://tools/check_grave045.gd [-- --export /abs/day130.json] [--old-ground /abs/world.json]
## 0.48: the burial ground stays out of the village (section 5); --old-ground is a world whose
## dead were buried by the 0.47 rule (the player's day-6132 export after its first midnight on 0.47),
## loaded on 0.48: Brackenford's dead moved out of the village.
## With --export (the player's day-130 world): Perrin's story, the bodies at the homestead buried by
## the household, Corbin's parent found.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Social := preload("res://sim/systems/social.gd")
const Building := preload("res://sim/systems/building.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Kin := preload("res://sim/systems/kin.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const AI := preload("res://sim/systems/ai.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const LifeStory := preload("res://view/life_story.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	for name in [
			# 1. A headstone from a body
			"a_body_becomes_a_headstone", "a_wooden_marker_without_stone", "nothing_to_hand_says_so",
			"out_of_a_hut_onto_open_ground", "a_grave_is_not_taken_down",
			# 2. Households bury their dead; moving graves; old worlds
			"a_household_buries_its_own_in_rows", "a_stranger_is_buried_by_the_place_they_lie_near",
			"burying_is_a_household_chore", "a_late_grave_is_finished", "the_burial_ground_is_away_from_everything",
			"nobody_near_and_the_wild_takes_them", "the_player_sees_to_all_the_dead_at_once",
			"a_grave_is_carried_and_set_down", "a_carried_grave_survives_a_reload",
			"a_reload_continues_exactly", "the_years_leave_no_bodies_about",
			# 3. Families
			"a_family_tree", "kin_recovered_from_the_born_event", "raised_kin_stay_kin",
			# 4. Perrin
			"a_fugitive_taken_in_has_not_left",
			# 5. 0.48: the burial ground stays out of the village
			"a_village_grown_past_its_area_buries_beyond_it", "a_full_ground_grows_outside_the_village",
			"the_ground_is_kept_from_building", "an_old_ground_in_the_village_is_moved_once",
			"an_old_ground_clear_of_the_village_stays"]:
		_report(name, call(name))
	var args := Args.parse()
	if args.has("export"):
		var path := String(args.export)
		_report("export_perrin_is_at_home", _export_perrin(path))
		_report("export_the_bodies_are_buried", _export_bodies(path))
		_report("export_corbins_parent", _export_kin(path))
	if args.has("old-ground"):   # 0.48: the player's world with its dead buried by the 0.47 rule (see _export_old_ground)
		_report("export_brackenfords_dead_moved_out", _export_old_ground(String(args["old-ground"])))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _report(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 10 * Clock.HOUR   # summer
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _add(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _clear(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


## An open tile in the homestead's yard (out of any building), with open tiles round it.
func _yard(w: World) -> Vector2i:
	var a := _home(w)
	for y in range(a.position.y + 1, a.end.y - 1):
		for x in range(a.position.x + 1, a.end.x - 1):
			var ok := true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					ok = ok and Graves.open_tile(w, defs, Vector2i(x + dx, y + dy))
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _kill(w: World, e, cause := "food") -> void:
	Needs.die(w, defs, e, cause)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: " + "; ".join(p)


func _graves(w: World) -> Array:
	return w.structures.filter(func(s): return Graves.is_grave(defs, s))


## The day step's burial (no chores while skipping): dead long enough, buried at once in the ground.
func _bury_now(w: World) -> void:
	w.time += Graves.BURY_AFTER_DAYS * Clock.DAY
	w.skipping = true
	Graves.day(w, defs)
	w.skipping = false


## The player walks beside a plan and works on it.
func _work_on(w: World, pc, pl: Dictionary) -> String:
	var at = Places.free_beside(w, Rect2i(pl.pos[0], pl.pos[1], 1, 1), Vector2i(pl.pos[0], pl.pos[1]) + Vector2i(0, 1), false)
	if at.x < 0:
		return "no room beside the plan"
	pc.pos = at
	var why := Commands.apply(w, defs, {"type": "build", "plan": pl.id})
	if why != "":
		return "build: " + why
	return _finish(w, pc)


## Where the place's burial ground is (its corner), or (-1, -1).
func _ground(w: World, place: String) -> Vector2i:
	var pe = w.entities.get(int(w.place_ids[place]))
	return Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) if pe.ai.has("graves_at") else Vector2i(-1, -1)


## Steps from `a` to `b` on foot (-1: no way).
func _walk(w: World, a: Vector2i, b: Vector2i) -> int:
	var from := a if w.map.walkable(a) else Places.free_beside(w, Rect2i(a, Vector2i.ONE), a)
	var path: Array = load("res://sim/systems/pathing.gd").find(w.map, from, b)
	return path.size() if not path.is_empty() else -1


## Builds the player's plan through to the end (labour as the build action would add it).
func _finish(w: World, pc) -> String:
	for i in 2000:
		if pc.action == null or pc.action.type != "build":
			return ""
		Building.tick(w, defs, pc, 60)
	return "the build never finished"


# --- 1. A headstone from a body ---------------------------------------------------------

func a_body_becomes_a_headstone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var at := _yard(w)
	if at.x < 0:
		return "set-up: no yard"
	hale.pos = at
	_add(w, hale.inventory, "club", 0)
	var carried := Inventory.weight(defs, hale.inventory)
	_kill(w, hale)
	pc.pos = at + Vector2i(1, 0)
	_add(w, pc.inventory, "stone", 2)
	var why := Commands.apply(w, defs, {"type": "lay_to_rest", "body": hale.id, "marker": "headstone"})
	if why != "":
		return "lay_to_rest: " + why
	if Inventory.count(pc.inventory, "stone") != 0:
		return "the stone goes into it"
	var pl = Graves.plan_for(w, hale.id)
	if pl == null or not Building.missing(defs, pl).is_empty():
		return "a headstone is planned, its stone delivered"
	var gp := Vector2i(pl.pos[0], pl.pos[1])
	if _home(w).has_point(gp) or _ground(w, "homestead").x < 0 or (gp - _ground(w, "homestead")).x % 2 != 0:
		return "by default it goes to the homestead's burial ground, outside home (%s)" % gp
	if hale.pos == null:
		return "Hale lies there until it's done"
	var msg := _work_on(w, pc, pl)
	if msg != "":
		return msg
	var gs := _graves(w)
	if gs.size() != 1 or gs[0].type != "headstone" or int(gs[0].get("of", -1)) != hale.id:
		return "one headstone over Hale: %s" % str(gs)
	if hale.pos != null or int(hale.ai.get("grave", -1)) != int(gs[0].id):
		return "Hale's body leaves the map for the grave"
	if w.events.filter(func(ev): return ev.kind == "buried" and int(ev.who[0]) == pc.id and int(ev.who[1]) == hale.id).size() != 1:
		return "a buried event, Wren laying Hale to rest"
	if carried > 0.0 and not hale.inventory.is_empty():
		return "what Hale carried went home"
	# What tapping the body said, the stone says: name, death, story, family.
	var rest := LifeStory.resting_words(w, defs, hale.id)
	if not rest.contains("headstone"):
		return "the story says where they lie: %s" % rest
	if not " ".join(LifeStory.story(w, defs, pc.id)).contains("laid Hale to rest"):
		return "Wren's story tells it"
	if Graves.buried_in(w, gs[0]) != hale:
		return "the stone knows who lies under it"
	return _problems(w)


func a_wooden_marker_without_stone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var at := _yard(w)
	hale.pos = at
	_kill(w, hale)
	pc.pos = at + Vector2i(1, 0)
	_clear(w, pc.inventory, "stone")
	if Graves.lay_refusal(w, defs, pc, hale, "headstone") == "":
		return "a headstone needs stone"
	var why := Commands.apply(w, defs, {"type": "lay_to_rest", "body": hale.id, "marker": "grave_marker"})
	if why != "":
		return why
	var msg := _work_on(w, pc, Graves.plan_for(w, hale.id))
	if msg != "":
		return msg
	var gs := _graves(w)
	if gs.size() != 1 or gs[0].type != "grave_marker":
		return "a wooden marker stands"
	return _problems(w)


func nothing_to_hand_says_so() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var at := _yard(w)
	hale.pos = at
	_kill(w, hale)
	pc.pos = at + Vector2i(4, 0)
	if not Graves.lay_refusal(w, defs, pc, hale, "grave_marker").contains("beside"):
		return "from afar: stand beside them"
	pc.pos = at + Vector2i(1, 0)
	_clear(w, pc.inventory, "stone")
	var why := Graves.lay_refusal(w, defs, pc, hale, "headstone")
	if not why.contains("stone"):
		return "says what it takes: %s" % why
	if not Graves.lay_refusal(w, defs, pc, pc, "headstone").contains("alive"):
		return "not the living"
	return ""


func out_of_a_hut_onto_open_ground() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var hut = null
	for s in w.structures:
		if s.type == "hut" and _home(w).has_point(Vector2i(s.pos[0], s.pos[1])):
			hut = s
	if hut == null:
		return "set-up: a hut at home"
	var inside := Vector2i(hut.pos[0] + 1, hut.pos[1] + 1)
	hale.pos = inside
	_kill(w, hale)
	pc.pos = inside + Vector2i(1, 0)
	_add(w, pc.inventory, "stone", 2)
	var why := Commands.apply(w, defs, {"type": "lay_to_rest", "body": hale.id, "marker": "headstone"})
	if why != "":
		return why
	var pl = Graves.plan_for(w, hale.id)
	if pl == null:
		return "a plan is laid"
	var p := Vector2i(pl.pos[0], pl.pos[1])
	if Rect2i(hut.pos[0], hut.pos[1], 3, 3).has_point(p) or w.structure_at(p) != null:
		return "the headstone is planned outside the hut, not in it (%s)" % p
	return ""


func a_grave_is_not_taken_down() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _yard(w)
	var s: Dictionary = w.add_structure(defs, "headstone", at)
	pc.pos = at + Vector2i(1, 0)
	if not Dismantle.refusal(w, defs, pc, s).contains("pick"):
		return "a grave isn't taken down: %s" % Dismantle.refusal(w, defs, pc, s)
	return ""


# --- 2. Households, moving, old worlds ------------------------------------------------------

func a_household_buries_its_own_in_rows() -> String:
	var w := _world()
	var store = Places.store(w, defs, _who(w, "Orrin"), Places.area(w, "brackenford"))
	_clear(w, store.storage, "stone")
	_add(w, store.storage, "stone", 4)
	var dead := []
	var b_area := Places.area(w, "brackenford")
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(w, e) == "brackenford" and e.name != "Orrin":
			dead.append(e)
	if dead.size() < 1:
		return "set-up: someone at Brackenford besides Orrin"
	var orrin = _who(w, "Orrin")
	for e in dead:
		Social.shift(w, orrin.id, e.id, 30.0)
		e.pos = b_area.get_center()   # all died in the middle of the village
		_kill(w, e)
	Graves.day(w, defs)
	if dead.any(func(e): return e.pos == null):
		return "nobody is buried the day they die"
	_bury_now(w)
	for e in dead:
		if e.pos != null:
			return "%s is buried within a few days" % e.name
	var gs := _graves(w)
	if gs.size() != dead.size():
		return "a grave each: %d for %d" % [gs.size(), dead.size()]
	var heads := gs.filter(func(s): return s.type == "headstone").size()
	if heads != mini(2, dead.size()):
		return "headstones while the stone lasts (4 stone, 2 each): %d" % heads
	if Inventory.count(store.storage, "stone") != 4 - 2 * heads:
		return "the stone came from the store"
	var ys := {}
	for s in gs:
		var p := Vector2i(s.pos[0], s.pos[1])
		if b_area.has_point(p):
			return "the burial ground is outside the village (%s)" % p
		if not Graves.open_tile(w, defs, p) and w.structure_at(p) != s:
			return "on open ground"
		ys[p.y] = true
	if ys.size() != int(ceil(float(gs.size()) / Graves.COLS)):
		return "in rows of %d: rows at %s" % [Graves.COLS, ys.keys()]
	if gs.size() >= 2 and absi(int(gs[1].pos[0]) - int(gs[0].pos[0])) != 2:
		return "a tile between graves in a row"
	if not w.events.any(func(ev): return ev.kind == "buried" and int(ev.who[0]) == orrin.id):
		return "Orrin, who thought most of them, saw to it"
	if not orrin.moodlets.any(func(m): return String(m.why).contains("laid to rest")):
		return "Orrin is eased by it"
	return _problems(w)


func a_stranger_is_buried_by_the_place_they_lie_near() -> String:
	var w := _world()
	var b_area := Places.area(w, "brackenford")
	var s = _who(w, "Bree")
	for b in Social.bonds_of(w, s.id, "home"):
		w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	s.pos = b_area.end + Vector2i(3, 0)
	while not w.map.walkable(s.pos):
		s.pos += Vector2i(1, 0)
	_kill(w, s)
	_bury_now(w)
	if s.pos != null:
		return "a homeless body beside Brackenford is seen to by Brackenford"
	return _problems(w)


## Playtest: "make digging graves a chore". At the day's turn the household lays the grave in its
## burial ground; it's on the chore board; the AI takes it (claimed); in a day it's done.
func burying_is_a_household_chore() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	hale.pos = _yard(w)
	_kill(w, hale)
	Graves.day(w, defs)
	if Graves.plan_for(w, hale.id) != null:
		return "not laid the moment they die"
	if not ChoreList.later(w, defs, "homestead").any(func(c): return String(c.id) == "bury:%d" % hale.id):
		return "the board says it's coming"
	w.time += 12 * Clock.HOUR
	Graves.day(w, defs)
	var pl = Graves.plan_for(w, hale.id)
	if pl == null:
		return "the household lays the grave at the day's turn"
	if String(pl.get("home", "")) != "homestead" or not Building.of_home(w, pl, _home(w)) or _home(w).has_point(Vector2i(pl.pos[0], pl.pos[1])):
		return "for home, in the burial ground outside it"
	var chore = null
	for c in ChoreList.now(w, defs, "homestead"):
		if String(c.id) == "bury:%d" % hale.id:
			chore = c
	if chore == null or not String(chore.text).begins_with("Bury Hale"):
		return "on the chore board: %s" % str(ChoreList.now(w, defs, "homestead").map(func(c): return c.text))
	if ChoreList.option_for(w, defs, tamsin, String(chore.id), [], _home(w), Places.store(w, defs, tamsin, _home(w)), {"keys": {}, "targets": {}}).is_empty():
		return "Tamsin can be asked to see to it"
	tamsin.pos = _yard(w)
	tamsin.action = null
	for n in tamsin.needs:
		tamsin.needs[n] = 100.0
	tamsin.ai.erase("next_think")
	var g: Dictionary = AI.choose(w, defs, tamsin)
	if String(g.get("name", "")) != "build" or int(g.get("plan", -1)) != int(pl.id):
		return "fed and rested, Tamsin takes it on: chose %s" % str(g)
	var until := w.time + 2 * Clock.DAY
	while w.time < until and Graves.lying(hale):
		Sim.step(w, defs)
	if Graves.lying(hale):
		return "done within a couple of days"
	if not w.events.any(func(ev): return ev.kind == "buried" and ev.who.size() > 1 and int(ev.who[1]) == hale.id and int(ev.who[0]) != w.pc):
		return "a housemate buried Hale"
	return _problems(w)


## Nobody got round to it: a few days on, the household sees it finished (no body lies about).
func a_late_grave_is_finished() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.pos = _yard(w)
	_kill(w, hale)
	w.time += 12 * Clock.HOUR
	Graves.day(w, defs)
	if Graves.plan_for(w, hale.id) == null:
		return "set-up: laid"
	w.time += Graves.STALE_DAYS * Clock.DAY
	Graves.day(w, defs)
	if Graves.lying(hale) or Graves.plan_for(w, hale.id) != null:
		return "finished after %d days" % Graves.STALE_DAYS
	return _problems(w)


## Playtest: "roughly the same location somewhere a little bit away from stuff": one ground a place,
## chosen once; open grass (0.97: or plain woods), off the paths, outside every place, CLEAR tiles from any building.
func the_burial_ground_is_away_from_everything() -> String:
	var w := _world()
	for place in ["homestead", "brackenford", "eastmere", "hermitage"]:
		var first := Graves.ground_slot(w, defs, place)
		if first.x < 0:
			return "%s has a burial ground" % place
		var o := _ground(w, place)
		if Graves.ground_slot(w, defs, place) != first:
			return "the same spot again"
		var block := Rect2i(o, Vector2i(Graves.COLS * 2 - 1, 3))
		for y in range(block.position.y - Graves.CLEAR, block.end.y + Graves.CLEAR):
			for x in range(block.position.x - Graves.CLEAR, block.end.x + Graves.CLEAR):
				var near = w.structure_at(Vector2i(x, y))
				if near != null and String(near.type) != Graves.MARKER:   # (0.96: the ground's own marker stands on its middle)
					return "%s's ground is %d tiles from a %s" % [place, Graves.CLEAR, near.type]
		for y in range(block.position.y, block.end.y):
			for x in range(block.position.x, block.end.x):
				var q := Vector2i(x, y)
				if not Graves.ground_fits(w, q):   # (0.97: or plain woods, the graves among the trees)
					return "%s's ground is open grass or woods, not %s" % [place, w.map.terrain_at(q)]
				for pl in w.map.places:
					if pl.area.has_point(q):
						return "%s's ground is outside every place" % place
		var c := Places.area(w, place).get_center()
		if (block.get_center() - c).length() > 30 and not Places.area(w, place).grow(Graves.REACH).encloses(block):   # (0.97: a woods block may lie a little further from the middle, still within the rule's reach of the area)
			return "%s's ground is near home (%s from %s)" % [place, block.get_center(), c]
		var walk := _walk(w, c, first)
		if walk < 0 or walk > 2.0 * (block.get_center() - c).length() + 12:
			return "%s's ground is a short walk from home, not across a stream (%d steps)" % [place, walk]
		print("  %s: burial ground at %s (home %s)" % [place, o, Places.area(w, place)])
	return ""


func nobody_near_and_the_wild_takes_them() -> String:
	var w := _world()
	var s = _who(w, "Bree")
	var far := Vector2i(200, 290)
	while not w.map.walkable(far):
		far += Vector2i(1, 0)
	for b in Social.bonds_of(w, s.id, "home"):
		w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	s.pos = far
	_kill(w, s)
	w.time += (Graves.BURY_AFTER_DAYS + 1) * Clock.DAY
	Graves.day(w, defs)
	if s.pos == null:
		return "not taken at once"
	w.time += Graves.WILD_DAYS * Clock.DAY
	Graves.day(w, defs)
	if s.pos != null or int(s.ai.get("grave", 0)) != -1:
		return "after %d days in the wild the body is gone" % Graves.WILD_DAYS
	if not LifeStory.resting_words(w, defs, s.id).contains("wild"):
		return "the story says so"
	return _problems(w)


## After a century's skip a home can be full of bodies: one tap (Do → See to the dead here) lays
## them all to rest in the burial ground, headstones while the stone lasts.
func the_player_sees_to_all_the_dead_at_once() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _yard(w)
	var dead := []
	for name in ["Hale", "Tamsin", "Maud"]:
		var e = _who(w, name)
		if e == null:
			continue
		e.pos = at
		_kill(w, e)
		dead.append(e)
	pc.pos = at + Vector2i(1, 0)
	for store in Places.stores(w, defs, _home(w)):
		_clear(w, store.storage, "stone")
	_clear(w, pc.inventory, "stone")
	_add(w, pc.inventory, "stone", 2)
	var why := Commands.apply(w, defs, {"type": "see_to_dead"})
	if why != "":
		return "see_to_dead: " + why
	for e in dead:
		if Graves.plan_for(w, e.id) == null:
			return "a grave laid for %s" % e.name
	if ChoreList.now(w, defs, "homestead").filter(func(c): return String(c.id).begins_with("bury:")).size() < 2:
		return "the household's chores now"
	for e in dead:
		var pl = Graves.plan_for(w, e.id)
		if not Building.missing(defs, pl).is_empty():
			return "the materials went onto the plans"
		Building.add_labour(w, defs, pc, pl, int(Building.hours_left(defs, pl) * Clock.HOUR) + 60)
	for e in dead:
		if e.pos != null:
			return "%s is laid to rest" % e.name
	var gs := _graves(w)
	if gs.size() != dead.size() or gs.filter(func(g): return g.type == "headstone").size() != 1:
		return "one headstone from the pack's stone, markers after: %s" % str(gs.map(func(g): return g.type))
	if Inventory.count(pc.inventory, "stone") != 0:
		return "the pack's stone went into it"
	if gs.any(func(g): return _home(w).has_point(Vector2i(g.pos[0], g.pos[1]))):
		return "in the burial ground outside home"
	# Not another village's dead, where people live to see to them.
	var bree = _who(w, "Bree")
	var b_area := Places.area(w, "brackenford")
	pc.pos = b_area.get_center()
	bree.pos = b_area.get_center() + Vector2i(1, 0)
	_kill(w, bree)
	if not Graves.see_to_refusal(w, pc).contains("their own"):
		return "Brackenford's people see to their own: %s" % Graves.see_to_refusal(w, pc)
	return _problems(w)


func a_grave_is_carried_and_set_down() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var at := _yard(w)
	hale.pos = at
	_kill(w, hale)
	_bury_now(w)
	var g = Graves.grave_of(w, hale)
	if g == null:
		return "set-up: Hale buried"
	var gp := Vector2i(g.pos[0], g.pos[1])
	pc.pos = gp + Vector2i(0, 1)
	if not Graves.open_tile(w, defs, pc.pos):
		pc.pos = gp + Vector2i(1, 0)
	var pace0 := Movement.walk_capacity(defs, pc)
	var why := Commands.apply(w, defs, {"type": "pick_up", "structure": g.id})
	if why != "":
		return "pick_up: " + why
	if w.structure_at(gp) != null or not pc.ai.has("carrying"):
		return "it's in Wren's arms, not in the ground"
	if Movement.walk_capacity(defs, pc) >= pace0:
		return "walking is slower carrying it"
	if Graves.grave_of(w, hale) == null:
		return "still Hale's while carried"
	var problems := _problems(w)
	if problems != "":
		return "while carried: " + problems
	# Not onto a hut, then onto open ground in the yard.
	var hut = null
	for s in w.structures:
		if s.type == "hut":
			hut = s
	pc.pos = Vector2i(hut.pos[0] + 1, hut.pos[1] + 1)
	if Commands.apply(w, defs, {"type": "set_down"}) == "":
		return "not in a hut"
	pc.pos = at
	why = Commands.apply(w, defs, {"type": "set_down"})
	if why != "":
		return "set_down: " + why
	var back = w.structure_at(at)
	if back == null or int(back.get("of", -1)) != hale.id or pc.ai.has("carrying"):
		return "it stands where Wren set it, still Hale's"
	return _problems(w)


func a_carried_grave_survives_a_reload() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _yard(w)
	var hale = _who(w, "Hale")
	hale.pos = at
	_kill(w, hale)
	_bury_now(w)
	var g = Graves.grave_of(w, hale)
	pc.pos = Vector2i(g.pos[0], g.pos[1]) + Vector2i(1, 0)
	if not Graves.open_tile(w, defs, pc.pos):
		pc.pos = Vector2i(g.pos[0], g.pos[1]) + Vector2i(-1, 0)
	if Commands.apply(w, defs, {"type": "pick_up", "structure": g.id}) != "":
		return "set-up: picked up"
	var w2 = _reload(w)
	var pc2 = w2.pc_entity()
	if not pc2.ai.has("carrying") or int(pc2.ai.carrying.get("of", -1)) != hale.id:
		return "still carried, still Hale's"
	if w2.entities[hale.id].pos != null:
		return "Hale stays in the grave after a reload (not set at the spawn)"
	pc2.pos = at
	if Commands.apply(w2, defs, {"type": "set_down"}) != "":
		return "set down after the reload"
	var a := _form(w2)
	if a != _form(_reload(w2)):
		return "the world and its reload write the same"
	return _problems(w2)


## The save form minus the wall-clock stamp.
func _form(w) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _reload(w):
	var w2 = Codec.from_dict(JSON.parse_string(_form(w)), defs).world
	w2._defs = defs
	w2.checks = true
	return w2


## A body waiting, a save and a reload: both go on the same for four days.
func a_reload_continues_exactly() -> String:
	var w := _world(11)
	var hale = _who(w, "Hale")
	_kill(w, hale)
	var w2 = _reload(w)
	var until := w.time + 4 * Clock.DAY
	for world in [w, w2]:
		while world.time < until:
			Sim.step(world, defs)
	if _form(w) != _form(w2):
		return "the reloaded world went its own way"
	if hale.pos != null:
		return "Hale was buried by the household in those days"
	return _problems(w)


## Three years in the day step with two dead at the start: nobody lies about a place.
func the_years_leave_no_bodies_about() -> String:
	var w := _world(5)
	for name in ["Bree", "Corbin"]:
		var e = _who(w, name)
		if e != null:
			_kill(w, e)
	w.skipping = true
	var t0 := Time.get_ticks_msec()
	Chronicle.profiling = true
	Chronicle.PROF = {}
	Chronicle.run_days(w, defs, 3 * Clock.year_days(defs.config.calendar))
	Chronicle.profiling = false
	w.skipping = false
	var lying := 0
	var buried := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or e.alive:
			continue
		var near: String = Graves.place_near(w, e.pos) if Graves.lying(e) else ""
		# (0.83.3: a body by a place nobody is left in has nobody to bury it: the wild takes it in WILD_DAYS)
		var within: int = Graves.BURY_AFTER_DAYS if near == "" or not Places.members(w, near).is_empty() else Graves.WILD_DAYS
		if Graves.lying(e) and w.time - int(e.died) > (within + 1) * Clock.DAY and near != "":
			lying += 1
		elif int(e.ai.get("grave", -1)) > 0:
			buried += 1
	var ms := int(Chronicle.PROF.get("d.graves.day", 0)) / 1000
	print("  three years: %d buried, %d dead lying near a place; graves %d ms of %d ms" % [buried, lying, ms, Time.get_ticks_msec() - t0])
	if lying > 0:
		return "%d bodies left lying near a place" % lying
	if buried < 2:
		return "the dead were buried (%d)" % buried
	for s in _graves(w):
		var p := Vector2i(s.pos[0], s.pos[1])
		for pl in w.map.places:
			for st in w.structures:
				var d: Dictionary = defs.get_def("structures", st.type)
				if st != s and int(d.get("capacity", 0)) > 0 and Rect2i(st.pos[0], st.pos[1], d.footprint[0], d.footprint[1]).has_point(p):
					return "a grave inside a %s" % st.type
	w.pc_entity().tier = 1   # (the skip's own ending puts the player back in the bubble)
	return _problems(w)


# --- 3. Families --------------------------------------------------------------------------

func _person(w: World, name: String, born: int) -> Object:
	var e = Chronicle._new_adult(w, defs, name, born, "brackenford")
	return e


func a_family_tree() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var gma = _person(w, "Gran", w.time - 70 * year)
	var gpa = _person(w, "Grandad", w.time - 72 * year)
	var mum = _person(w, "Mum", w.time - 40 * year)
	var aunt = _person(w, "Aunt", w.time - 38 * year)
	var dad = _person(w, "Dad", w.time - 42 * year)
	var me = _person(w, "Me", w.time - 20 * year)
	var sis = _person(w, "Sis", w.time - 19 * year)
	var half = _person(w, "Half", w.time - 18 * year)
	var other = _person(w, "Other", w.time - 41 * year)
	for c in [mum, aunt]:
		Social.form(w, "parent", gma.id, c.id)
		Social.form(w, "parent", gpa.id, c.id)
	for c in [me, sis]:
		Social.form(w, "parent", mum.id, c.id)
		Social.form(w, "parent", dad.id, c.id)
	Social.form(w, "parent", mum.id, half.id)
	Social.form(w, "parent", other.id, half.id)
	Social.form(w, "partner", mum.id, dad.id)
	w.pending.append({"name": "Babe", "born": w.time, "parents": [me.id, sis.id], "home": "brackenford", "arrive": w.time + 18 * year, "people": ""})
	_kill(w, gma)
	var names := func(list: Array) -> Array:
		var out := list.map(func(r): return String(r.name))
		out.sort()
		return out
	if names.call(Kin.grandparents(w, me.id)) != ["Gran", "Grandad"]:
		return "grandparents: %s" % str(names.call(Kin.grandparents(w, me.id)))
	if not Kin.grandparents(w, me.id).any(func(r): return r.name == "Gran" and r.dead):
		return "Gran is marked dead"
	if names.call(Kin.parents(w, me.id)) != ["Dad", "Mum"]:
		return "parents"
	var sibs := Kin.siblings(w, me.id)
	if names.call(sibs) != ["Half", "Sis"]:
		return "siblings: %s" % names.call(sibs)
	if not sibs.any(func(r): return r.name == "Half" and r.half) or sibs.any(func(r): return r.name == "Sis" and r.half):
		return "Half is a half-sister, Sis isn't"
	if names.call(Kin.partners(w, mum.id)) != ["Dad"]:
		return "partners"
	if names.call(Kin.children(w, mum.id)) != ["Half", "Me", "Sis"]:
		return "children: %s" % str(names.call(Kin.children(w, mum.id)))
	if names.call(Kin.grandchildren(w, mum.id)) != ["Babe"] or not Kin.grandchildren(w, mum.id)[0].pending:
		return "a grandchild still growing up: %s" % str(names.call(Kin.grandchildren(w, mum.id)))
	if names.call(Kin.grandchildren(w, gpa.id)) != ["Half", "Me", "Sis"]:
		return "Grandad's grandchildren"
	if not Kin.any(w, me.id) or Kin.any(w, _who(w, "Maud").id):
		return "Maud has no kin known; Me has"
	return ""


## Children who came of age before the parent bond was formed for them (or lost it): the `born`
## event at their birth, with their name, names the parents.
func kin_recovered_from_the_born_event() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var a = _person(w, "Ash", w.time - 40 * year)
	var b = _person(w, "Birch", w.time - 40 * year)
	w.time += Clock.HOUR
	w.record("born", [a.id, b.id], {"name": "Cedar", "place": "brackenford"}, true)
	var c = _person(w, "Cedar", w.time)
	w.time += Clock.HOUR
	var parents := Kin.parents(w, c.id).map(func(r): return String(r.name))
	parents.sort()
	if parents != ["Ash", "Birch"]:
		return "Cedar's parents from the born event: %s" % str(parents)
	if not Kin.children(w, a.id).any(func(r): return r.name == "Cedar"):
		return "Ash's child from the born event"
	return ""


func raised_kin_stay_kin() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var p = _person(w, "Parent", w.time - 40 * year)
	var c = _person(w, "Child", w.time - 20 * year)
	Social.form(w, "parent", p.id, c.id)
	_kill(w, c)
	var caster = w.pc_entity()
	caster.pos = c.pos + Vector2i(1, 0)
	load("res://sim/systems/undead.gd").raise(w, defs, caster, c, "raise_thrall")
	if not Kin.parents(w, c.id).any(func(r): return int(r.id) == p.id):
		return "a raised body keeps its parents"
	return ""


# --- 4. Perrin ------------------------------------------------------------------------------

## Perrin (the player's day-130 world) was a fugitive taken in, who went out to forage and came back
## all day: his "Lately" read "Perrin left the homestead." just after "Wren took Perrin in", and
## his story began "Perrin was of the homestead when the homestead began". He never left: his
## home bond stood. Rebuilt here from the same events.
func a_fugitive_taken_in_has_not_left() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var p = _person(w, "Perrin", w.time - 30 * year)
	for b in Social.bonds_of(w, p.id, "home"):
		w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	p.born = -30 * year
	p.ai["fugitive"] = 1
	Social.form(w, "home", p.id, w.place_ids["homestead"])
	w.record("took_in", [w.pc, p.id], {"place": "homestead"}, true)
	w.time += 20 * 60
	w.record("left_place", [p.id], {"place": "homestead"})
	w.time += 3 * Clock.HOUR
	w.record("entered_place", [p.id], {"place": "homestead"})
	var left = w.events.filter(func(ev): return ev.kind == "left_place")[0]
	var said := EventText.sentence(left, w, defs)
	if said.contains("left"):
		return "going out to work reads as leaving: %s" % said
	var first: String = LifeStory.story(w, defs, p.id)[0]
	if not first.contains("taken in") or first.contains("when"):
		return "his story begins with how he came: %s" % first
	if Places.home_id(w, p) != "homestead":
		return "set-up"
	# Someone who did leave still reads as leaving.
	var bree = _who(w, "Bree")
	w.record("left_place", [bree.id], {"place": "homestead"})
	if not EventText.sentence(w.events[-1], w, defs).contains("left"):
		return "leaving somewhere not your home still says left"
	return ""


# --- the export ------------------------------------------------------------------------------

func _load(path: String):
	var r := Store.read_world_file(path, defs)
	if r.world != null:
		r.world._defs = defs
	return r.world


func _export_perrin(path: String) -> String:
	var w = _load(path)
	if w == null:
		return "the export loads"
	var p = w.entities.get(264)
	if p == null or p.name != "Perrin":
		return "Perrin is entity 264"
	if Places.home_id(w, p) != "homestead":
		return "Perrin's home bond stands: he never left"
	var first: String = LifeStory.story(w, defs, p.id)[0]
	if not first.contains("taken in"):
		return "his story: %s" % first
	for ev in LifeStory.events_of(w, p.id):
		if ev.kind == "left_place" and EventText.sentence(ev, w, defs).contains(" left "):
			return "a going-out still reads as leaving: %s" % EventText.sentence(ev, w, defs)
	print("  Perrin: %s" % first)
	return ""


func _export_bodies(path: String) -> String:
	var w = _load(path)
	if w == null:
		return "the export loads"
	var before := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if Graves.lying(e):
			before.append(e)
	if before.is_empty():
		return "set-up: bodies lie about"
	Graves.day(w, defs)
	var laid := before.filter(func(e): return Graves.plan_for(w, e.id) != null)
	if before.any(func(e): return Graves.plan_for(w, e.id) == null and w.time - int(e.died) >= Graves.LAY_AFTER_HOURS * Clock.HOUR):
		return "a grave laid at the first day's turn for everyone dead %d hours or more" % Graves.LAY_AFTER_HOURS
	var board: Array = ChoreList.now(w, defs, "homestead").filter(func(c): return String(c.id).begins_with("bury:"))
	print("  export: at the first day's turn %d of %d graves laid; on the homestead's board: %s" % [laid.size(), before.size(), "; ".join(board.map(func(c): return c.text))])
	var first := _problems(w)
	if first != "":
		return "at the first day's turn: " + first
	w.time += Graves.STALE_DAYS * Clock.DAY
	Graves.day(w, defs)
	w.time += Clock.DAY
	Graves.day(w, defs)
	var home := Places.area(w, "homestead")
	var at_home := 0
	for e in before:
		var g = Graves.grave_of(w, e)
		if g != null:
			at_home += 1
	var left := before.filter(func(e): return Graves.lying(e) and Graves.place_near(w, e.pos) == "homestead")
	print("  export: %d bodies; %d in graves %d days on: %s" % [before.size(), at_home, Graves.STALE_DAYS + 1, ", ".join(_graves(w).map(func(g): return "%s %s at %s" % [g.type, Graves.buried_in(w, g).name if Graves.buried_in(w, g) != null else "?", str(g.pos)]))])
	if not left.is_empty():
		return "bodies still lying at the homestead: %s" % ", ".join(left.map(func(e): return e.name))
	for s in _graves(w):
		if home.has_point(Vector2i(s.pos[0], s.pos[1])):
			return "a grave inside the homestead's ground"
		if Graves.place_near(w, Vector2i(s.pos[0], s.pos[1])) == "homestead":
			var walk := _walk(w, home.get_center(), Vector2i(s.pos[0], s.pos[1]))
			if walk < 0 or walk > 2.0 * (Vector2i(s.pos[0], s.pos[1]) - home.get_center()).length() + 12:
				return "the homestead's ground is a short walk from home (%d steps to %s)" % [walk, str(s.pos)]
	var later := Array(Invariants.check(w, defs)).filter(func(p): return not String(p).contains("leader"))   # (the days jumped over: no Groups.day)
	return "" if later.is_empty() else "invariants: " + "; ".join(later)


func _export_kin(path: String) -> String:
	var w = _load(path)
	if w == null:
		return "the export loads"
	var c = w.entities.get(71)
	if c == null or c.name != "Corbin":
		return "Corbin is entity 71"
	if not Kin.parents(w, 71).any(func(r): return int(r.id) == 70):
		return "Corbin's parent (70) from the map's bond"
	return ""


# --- 5. 0.48: the burial ground stays out of the village ------------------------------------------
# The player, playtesting 0.47: "The graveyard for brackenford is more or less in the middle of the
# village, let's make sure that doesn't happen."

## Whether `place`'s ground keeps MARGIN from the village as it stands ("" if it does).
func _clear_of_village(w, place: String) -> String:
	var pe = w.entities.get(int(w.place_ids[place]))
	var g: Rect2i = Graves.ground_rect(pe)
	if g.size == Vector2i.ZERO:
		return "%s has no burial ground" % place
	var foot: Rect2i = Graves.village(w, defs, place)
	if g.grow(Graves.MARGIN).intersects(foot):
		return "%s's ground %s is within %d tiles of the village %s" % [place, g, Graves.MARGIN, foot]
	for pl in w.map.places:
		if g.intersects(pl.area):
			return "%s's ground %s is in %s" % [place, g, pl.id]
	return ""


## Brackenford builds out over the ground it would have had (two huts and a field just past its
## area): the village is bigger than its area, and the ground goes beyond it, still near home.
func a_village_grown_past_its_area_buries_beyond_it() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var before := Graves.choose_ground(w, defs, "brackenford")
	if before.is_empty():
		return "set-up: Brackenford has room for a ground"
	var b0 := Rect2i(before.at, Vector2i(Graves.COLS * 2 - 1, int(before.rows) * 2 - 1))
	if b0.grow(Graves.MARGIN).intersects(area):
		return "a ground is chosen clear of the village (%s, area %s)" % [b0, area]
	var built := [w.add_structure(defs, "hut", b0.position), w.add_structure(defs, "hut", b0.position + Vector2i(5, 0)),
			w.add_structure(defs, "field", b0.position + Vector2i(2, 4))]
	var foot := Graves.village(w, defs, "brackenford")
	for s in built:
		if not foot.has_point(Vector2i(s.pos[0], s.pos[1])):
			return "the village takes in what was built beside it (%s, %s)" % [s.type, foot]
	var far = w.add_structure(defs, "hut", Vector2i(foot.end.x + Graves.VILLAGE_GAP + 6, foot.position.y))
	if Graves.village(w, defs, "brackenford") != foot:
		return "a hut out on its own isn't the village"
	w.structures.erase(far)
	w.index_structures(defs)
	var first := Graves.ground_slot(w, defs, "brackenford")
	if first.x < 0:
		return "Brackenford has a burial ground"
	var msg := _clear_of_village(w, "brackenford")
	if msg != "":
		return msg
	var g := Graves.ground_rect(w.entities.get(int(w.place_ids["brackenford"])))
	for s in built:
		var fp: Array = defs.get_def("structures", s.type).footprint
		if g.grow(Graves.CLEAR).intersects(Rect2i(s.pos[0], s.pos[1], fp[0], fp[1])):
			return "the ground keeps clear of the new %s" % s.type
	var c := area.get_center()
	if (g.get_center() - c).length() > 40:
		return "the ground is still near home (%s from %s)" % [g.get_center(), c]
	var walk := _walk(w, c, first)
	if walk < 0 or walk > 2.0 * (g.get_center() - c).length() + 12:
		return "a short walk from home (%d steps)" % walk
	# Rows fill from the side nearest the village.
	var near_row := g.end.y - 1 if g.end.y <= foot.position.y else g.position.y
	if first.y != near_row:
		return "the first grave on the row nearest the village (%s in %s, village %s)" % [first, g, foot]
	print("  brackenford grown to %s: ground %s (was %s)" % [foot, g, b0])
	return _problems(w)


## A ground of BLOCK_ROWS rows filled: the next grave starts another block, as clear of the
## village, beside the first.
func a_full_ground_grows_outside_the_village() -> String:
	var w := _world()
	var pe = w.entities.get(int(w.place_ids["eastmere"]))
	var n := Graves.BLOCK_ROWS * Graves.COLS + 3
	var blocks := {}
	var foot := Graves.village(w, defs, "eastmere")
	for i in n:
		var at := Graves.ground_slot(w, defs, "eastmere")
		if at.x < 0:
			return "room for grave %d" % i
		if foot.grow(Graves.MARGIN).has_point(at):
			return "grave %d at %s is in the village %s" % [i, at, foot]
		w.add_structure(defs, "grave_marker", at)
		blocks[Graves.ground_rect(pe)] = true
	if blocks.size() != 2:
		return "a second block once the first is full: %s" % str(blocks.keys())
	var bs: Array = blocks.keys()
	var d: Vector2i = (bs[1].get_center() - bs[0].get_center()).abs()
	if maxi(d.x, d.y) > Graves.COLS * 2 + 8:
		return "the second block beside the first: %s, %s" % [bs[0], bs[1]]
	var msg := _clear_of_village(w, "eastmere")
	if msg != "":
		return msg
	print("  eastmere (village %s): blocks %s" % [foot, bs])
	return _problems(w)


## Nothing is built on the burial ground or against it: villagers' sites and the player's alike.
## Graves still go there.
func the_ground_is_kept_from_building() -> String:
	var w := _world()
	if Graves.ground_slot(w, defs, "homestead").x < 0:
		return "set-up: a ground at home"
	var g := Graves.ground_rect(w.entities.get(int(w.place_ids["homestead"])))
	var why := Building.placement_problem(w, defs, "hut", g.position + Vector2i(1, 1))
	if not why.contains("kept for"):
		return "a hut on the ground is refused: '%s'" % why
	why = Building.placement_problem(w, defs, "field", g.position - Vector2i(2, 0))
	if not why.contains("kept for") and not why.contains("open ground") and not why.contains("Trees stand here"):   # (0.97: a ground may be in the woods, where a field wants clearing first)
		return "a field against it is refused: '%s'" % why
	why = Building.placement_problem(w, defs, "campfire", g.position - Vector2i(1, 0))   # (0.97: on the tile kept round it, whatever the ground)
	if not why.contains("kept for"):
		return "a campfire against it is refused: '%s'" % why
	why = Building.placement_problem(w, defs, "grave_marker", g.position)
	if why != "":
		return "a grave goes there: '%s'" % why
	why = Commands.apply(w, defs, {"type": "place_plan", "structure": "hut", "x": g.position.x + 1, "y": g.position.y + 1})
	if not why.contains("kept for"):
		return "the player is told no too: '%s'" % why
	return _problems(w)


## A 0.45 ground (its corner north of Brackenford, its rows run down into the village): on load
## the dead are moved, graves and plans with them, to new ground outside it; once.
func _old_ground(w: World, o: Vector2i, from_row: int) -> Dictionary:
	var pe = w.entities.get(int(w.place_ids["brackenford"]))
	pe.ai["graves_at"] = [o.x, o.y]
	pe.ai.erase("graves_rows")
	pe.ai.erase("graves_dir")
	var slots := []
	for row in range(from_row, Graves.OLD_ROWS):
		for col in Graves.COLS:
			var p := o + Vector2i(col * 2, row * 2)
			if Graves.open_tile(w, defs, p):
				slots.append(p)
	var orrin = _who(w, "Orrin")
	var dead := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != w.pc and e != orrin and e.name != "Bree":   # (Bree to bury Orrin)
			e.pos = Places.area(w, "brackenford").get_center()
			_kill(w, e)
			dead.append(e)
	var out := {"buried": [], "plan": null, "on": null, "lying": null}
	for i in dead.size():
		var b = dead[i]
		if i == dead.size() - 1:   # the last: a plan laid for them, not yet raised
			Building.place(w, defs, "grave_marker", slots[i], orrin.id)
			w.plans[-1]["of"] = int(b.id)
			w.plans[-1]["home"] = "brackenford"
			out.plan = w.plans[-1]
			out.lying = b
			continue
		var s: Dictionary = w.add_structure(defs, "grave_marker", slots[i])
		Graves.rest(w, defs, s, b.id, orrin.id)
		out.buried.append(b)
		if i == 0:   # a headstone being raised over the first
			var up := {"id": w.new_id(), "type": "headstone", "pos": [slots[i].x, slots[i].y], "delivered": {}, "labour": 0.0, "on": int(s.id), "from": "grave_marker"}
			w.plans.append(up)
			out.on = up
	return out


func an_old_ground_in_the_village_is_moved_once() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var old := _old_ground(w, Vector2i(area.get_center().x - 4, area.position.y - 6), 3)
	if old.buried.size() < 3:
		return "set-up: a few dead (%d)" % old.buried.size()
	var inside := 0
	for b in old.buried:
		var gs = Graves.grave_of(w, b)
		if Graves.village(w, defs, "brackenford").has_point(Vector2i(gs.pos[0], gs.pos[1])):
			inside += 1
	if inside == 0:
		return "set-up: graves in the village"
	var n_graves := _graves(w).size()
	var w2 = _reload(w)
	var pe = w2.entities.get(int(w2.place_ids["brackenford"]))
	if int(pe.ai.get("graves_moved", -1)) != old.buried.size():
		return "every grave moved: %s of %d" % [pe.ai.get("graves_moved"), old.buried.size()]
	var msg := _clear_of_village(w2, "brackenford")
	if msg != "":
		return msg
	if _graves(w2).size() != n_graves:
		return "no grave lost or made: %d, was %d" % [_graves(w2).size(), n_graves]
	var foot := Graves.village(w2, defs, "brackenford")
	var seen := {}
	for b0 in old.buried:
		var b = w2.entities[b0.id]
		var s = Graves.grave_of(w2, b)
		if b.pos != null or s == null or int(s.get("of", -1)) != b.id:
			return "%s still lies under their own grave" % b.name
		var p := Vector2i(s.pos[0], s.pos[1])
		if foot.grow(Graves.MARGIN).has_point(p) or seen.has(p):
			return "%s's grave at %s: out of the village, one to a tile" % [b.name, p]
		seen[p] = true
	var pl = Graves.plan_for(w2, int(old.lying.id))
	if pl == null or foot.grow(Graves.MARGIN).has_point(Vector2i(pl.pos[0], pl.pos[1])) or not Graves.slots(pe).has(Vector2i(pl.pos[0], pl.pos[1])):
		return "the plan for the grave not yet raised went with them: %s" % (str(pl.pos) if pl != null else "gone")
	var up = null
	for p2 in w2.plans:
		if int(p2.get("on", -1)) == int(old.on.on):
			up = p2
	var under = Graves.grave_of(w2, w2.entities[old.buried[0].id])
	if up == null or Vector2i(up.pos[0], up.pos[1]) != Vector2i(under.pos[0], under.pos[1]):
		return "the headstone being raised over a grave goes with it"
	var evs: Array = w2.events.filter(func(ev): return ev.kind == "graves_moved")
	if evs.size() != 1:
		return "one history event: %d" % evs.size()
	var said := EventText.line(evs[0], w2, defs)
	if not said.contains("Brackenford's dead were moved to new ground outside the village"):
		return "the history says so: '%s'" % said
	var problems := _problems(w2)
	if problems != "":
		return problems
	# Once: a second load moves nothing.
	var w3 = _reload(w2)
	for s in _graves(w2):
		if w3.structure_at(Vector2i(s.pos[0], s.pos[1])) == null:
			return "a second load left them where they lie"
	if w3.events.filter(func(ev): return ev.kind == "graves_moved").size() != 1:
		return "moved once"
	# And the next of Brackenford's dead goes to the new ground.
	var orrin = _who(w3, "Orrin")
	_kill(w3, orrin)
	_bury_now(w3)
	var og = Graves.grave_of(w3, orrin)
	if og == null or foot.grow(Graves.MARGIN).has_point(Vector2i(og.pos[0], og.pos[1])):
		return "Orrin is buried outside the village too (%s)" % (str(og.pos) if og != null else "not buried")
	print("  %s → %s: '%s'" % [Rect2i(Vector2i(area.get_center().x - 4, area.position.y - 6), Vector2i(9, 23)), Graves.ground_rect(pe), said])
	return _problems(w3)


## A 0.45 ground whose rows in use lie clear of the village stays as it is, its dead unmoved.
func an_old_ground_clear_of_the_village_stays() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var o := Vector2i(area.get_center().x - 4, area.position.y - 16)
	var old := _old_ground(w, o, 0)
	var before := {}
	for b in old.buried:
		var s = Graves.grave_of(w, b)
		before[b.id] = Vector2i(s.pos[0], s.pos[1])
	var rows := 0
	for b in old.buried:
		rows = maxi(rows, (before[b.id].y - o.y) / 2 + 1)
	if o.y + rows * 2 + 1 >= area.position.y:
		return "set-up: rows in use clear of the village (%d)" % rows
	var w2 = _reload(w)
	var pe = w2.entities.get(int(w2.place_ids["brackenford"]))
	if pe.ai.has("graves_moved") or Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) != o:
		return "the ground stays"
	for b in old.buried:
		var s = Graves.grave_of(w2, w2.entities[b.id])
		if Vector2i(s.pos[0], s.pos[1]) != before[b.id]:
			return "%s lies where they were" % b.name
	if int(pe.ai.get("graves_rows", -1)) < rows:
		return "its rows in use are its rows now (%s)" % pe.ai.get("graves_rows")
	return _problems(w2)


## The player's world (day 6132), its 77 dead buried at the first midnight by the 0.47 rule
## (Brackenford's 32 ran from four tiles north of the village to its middle), loaded on 0.48.
func _export_old_ground(path: String) -> String:
	var w = _load(path)
	if w == null:
		return "the world loads"
	var pe = w.entities.get(int(w.place_ids["brackenford"]))
	if int(pe.ai.get("graves_moved", 0)) < 1:
		return "Brackenford's dead were moved"
	var foot := Graves.village(w, defs, "brackenford")
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for s in _graves(w):
		var p := Vector2i(s.pos[0], s.pos[1])
		if Graves.place_near(w, p) != "brackenford":
			continue
		if foot.grow(Graves.MARGIN).has_point(p):
			return "a grave at %s is in the village %s" % [p, foot]
		lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
		hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and not e.alive and int(e.ai.get("grave", -1)) >= 0 and Graves.grave_of(w, e) == null:
			return "%s lies under a grave" % e.name
	print("  Brackenford: village %s, its %d graves now within %s..%s" % [foot, int(pe.ai.graves_moved), lo, hi])
	for p in ["homestead", "eastmere"]:
		var other = w.entities.get(int(w.place_ids[p]))
		print("  %s: ground %s, village %s, moved %s" % [p, Graves.ground_rect(other), Graves.village(w, defs, p), other.ai.get("graves_moved", "no")])
	return _problems(w)
