extends SceneTree
## 1.1: six small asks from the designer's notes of 2026-12-23 (docs/ASKS.md):
##  - no_sleep_lessons: the player gives no unasked nightly lessons (Fellowship's lessons leave them out);
##  - social_lesson_chat: in a Social lesson, a chat with anyone counts as practising it (Sim.LESSON_BY_DOING);
##  - lesson_xp_tune: one lesson gives one to two levels at low levels, less as levels rise, still well
##    ahead of doing the work (Sim.LESSON_XP, Sim.PRACTICE_LEVELS, Work.taught_mult): measured here;
##  - npc_tame_dogs: villagers befriend a stray dog as the player does, and keep their companion fed;
##  - sapling_forest_repair: a young tree standing on forest gets forest floor under it, once, on load.
## (multi_partner_gather is in check_beds074: partners_gather_under_the_hubs_roof.)
## tests/test_small110.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Work := preload("res://sim/systems/work.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")
const UTC := "2026-12-23T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_player_teaches_nobody_in_their_sleep", "a_chat_is_a_social_lessons_practice", "lesson_levels_are_tuned",
			"villagers_befriend_a_stray_dog", "young_trees_on_forest_get_forest_floor"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	return w


func _fed(people: Array) -> void:
	for e in people:
		for id in defs.ids("needs"):
			if e.needs.has(id):
				e.needs[id] = maxf(float(e.needs[id]), 90.0)


func _housemates(w: World) -> Array:
	var pc = w.pc_entity()
	return Places.members(w, Places.home_id(w, pc)).filter(func(e): return e != pc and e.kind == "person" and e.alive and Trouble._grown(w, defs, e))


## A walkable tile near `from` with walkable tiles east and south of it, nothing standing on any.
func _open_spot(w: World, from: Vector2i) -> Vector2i:
	for r in 30:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				var ok := true
				for q in [p, p + Vector2i(1, 0), p + Vector2i(0, 1)]:
					if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null:
						ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- no_sleep_lessons ----------------------------------------------------------------------------

## The designer's world: a housemate learned Oaksinging from the sleeping player, who had brought it
## home from a seeking band (0.96's evening lore). Forty nights of villagers' lessons: none from the player.
func the_player_teaches_nobody_in_their_sleep() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var mates := _housemates(w)
	if mates.is_empty():
		return "(the check needs a housemate)"
	pc.skills["oaksinging"] = 3.0
	pc.ai["brought"] = ["oaksinging"]
	for m in mates:
		m.skills.erase("oaksinging")
	mates[0].learning["oaksinging"] = float(defs.get_def("skills", "oaksinging").teaching_hours_to_unlock) - 1.0
	if Fellowship.brought_alone(w, pc) != ["oaksinging"]:
		return "the setup: the player alone of home knows it"
	var n0 := w.events.size()
	for d in 40:
		_fed([pc] + mates)
		Fellowship.day(w, defs)
		w.time += Clock.DAY
	for k in range(n0, w.events.size()):
		var ev = w.events[k]
		if String(ev.kind) == "taught" and int(ev.who[0]) == pc.id:
			return "the player gave a lesson unasked: %s" % [ev]
	if mates.any(func(m): return m.skills.has("oaksinging")):
		return "a housemate learned Oaksinging from the player"
	# a villager's own brought skill is still lore (taught more often)
	mates[0].ai["brought"] = ["oaksinging"]
	mates[0].skills["oaksinging"] = 3.0
	pc.skills.erase("oaksinging")
	if Fellowship._lore_mult(w, defs, mates[0], Places.members(w, Places.home_id(w, pc))) < Fellowship.LORE_MULT:
		return "a villager's brought skill is still lore"
	return ""


# --- social_lesson_chat --------------------------------------------------------------------------

## A Social lesson: standing by counts 1, a chat with someone beside counts LESSON_BY_DOING, and a chat
## with the teacher too (the teacher goes on teaching). Twenty minutes each (a chat is thirty: its own
## Social practice comes at its end, so only the lesson is counted). And the player teaching Social:
## the student's chat counts the same.
func a_chat_is_a_social_lessons_practice() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var mates := _housemates(w)
	if mates.size() < 2:
		return "(the check needs two housemates)"
	var t = mates[0]
	var x = mates[1]
	var p := _open_spot(w, pc.pos)
	if p.x < 0:
		return "(no open spot)"
	t.skills["social"] = 40.0
	var gains := {}
	for how in ["stand", "chat_other", "chat_teacher"]:
		for e in [pc, t, x]:
			e.action = null
			e.ai.erase("commit")
		pc.pos = p
		t.pos = p + Vector2i(1, 0)
		x.pos = p + Vector2i(0, 1)
		Tiers.update(w, defs)
		_fed([pc, t, x])
		pc.skills["social"] = 2.0
		var secs := Requests.lesson_seconds(Requests.PROMISE_HOURS)
		t.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "social", "since": w.time, "until": w.time + secs, "left": secs, "of": secs}
		t.action = {"type": "teach", "skill": "social", "student": pc.id}
		match how:
			"chat_other":
				var why: String = Requests.ask(w, defs, pc, x, "chat")
				if pc.action == null or String(pc.action.type) != "chat":
					return "the player chats with %s: %s" % [x.name, why]
			"chat_teacher":
				var why: String = Requests.ask(w, defs, pc, t, "chat")
				if pc.action == null or String(pc.action.type) != "chat":
					return "the player chats with the teacher: %s" % why
				if t.action == null or String(t.action.type) != "teach":
					return "asked to chat in a Social lesson, the teacher goes on teaching: %s" % [t.action]
		Sim.run(w, defs, 20 * 60)
		if t.action == null or String(t.action.type) != "teach":
			return "%s: the lesson should still be going: %s" % [how, t.action]
		gains[how] = float(pc.skills.social) - 2.0
	print("  (twenty minutes of a Social lesson: standing by +%.4f, chatting with another +%.4f, chatting with the teacher +%.4f)" % [gains.stand, gains.chat_other, gains.chat_teacher])
	if gains.stand <= 0.0:
		return "standing by teaches"
	for how in ["chat_other", "chat_teacher"]:
		if absf(gains[how] / gains.stand - Sim.LESSON_BY_DOING) > 0.03:
			return "%s should count %.1f times standing by: %.3f" % [how, Sim.LESSON_BY_DOING, gains[how] / gains.stand]
	# another skill's lesson: a chat is standing by, as before
	for e in [pc, t, x]:
		e.action = null
		e.ai.erase("commit")
	pc.pos = p
	t.pos = p + Vector2i(1, 0)
	x.pos = p + Vector2i(0, 1)
	t.skills["cooking"] = 40.0
	var lessons := {}
	for how in ["stand", "chat"]:
		for e in [pc, t, x]:
			e.action = null
		pc.skills["cooking"] = 2.0
		var secs := Requests.lesson_seconds(Requests.PROMISE_HOURS)
		t.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "cooking", "since": w.time, "until": w.time + secs, "left": secs, "of": secs}
		t.action = {"type": "teach", "skill": "cooking", "student": pc.id}
		if how == "chat":
			Requests.ask(w, defs, pc, x, "chat")
		Sim.run(w, defs, 20 * 60)
		lessons[how] = float(pc.skills.cooking) - 2.0
	if lessons.stand <= 0.0 or absf(lessons.chat / lessons.stand - 1.0) > 0.03:
		return "a chat in a Cooking lesson is standing by: %s" % [lessons]
	# the player teaching Social: the student's chat with them is practice
	for e in [pc, t, x]:
		e.action = null
		e.ai.erase("commit")
	pc.skills["social"] = 25.0
	x.skills["social"] = 0.2
	x.pos = p + Vector2i(0, 1)
	pc.pos = p
	Tutor._begin(w, defs, pc, x, "skill:social")
	if pc.action == null or String(pc.action.type) != "tutor":
		return "the player teaches Social"
	Sim.run(w, defs, 10 * 60)
	var taught := float(x.skills.social) - 0.2
	x.skills["social"] = 0.2
	Sim.lesson(w, defs, pc, x, pc.action.c, 10.0 / 60.0)   # the same ten minutes, counted plainly
	var plain := float(x.skills.social) - 0.2
	if plain <= 0.0 or absf(taught / plain - Sim.LESSON_BY_DOING) > 0.03:
		return "the player's Social lesson counts the student's chat as practice: %.4f against %.4f" % [taught, plain]
	return ""


# --- lesson_xp_tune ------------------------------------------------------------------------------

## One lesson as the player takes it: a promised lesson (Requests.PROMISE_HOURS, at LESSON_PACE), a
## teacher thinking `regard` of them beside them, `rounds` practice games scored `score`, one each half
## hour as the screen runs them, standing by the rest. Returns [levels gained, game hours it took].
func _one_lesson(sk: String, level: float, rounds: int, score: float, regard := 50.0) -> Array:
	var w := _world()
	var pc = w.pc_entity()
	var t = _housemates(w)[0]
	var p := _open_spot(w, pc.pos)
	pc.pos = p
	t.pos = p + Vector2i(1, 0)
	pc.action = null
	Tiers.update(w, defs)
	pc.skills[sk] = level
	t.skills[sk] = level + 40.0
	w.opinions[Vector2i(t.id, pc.id)] = regard
	var secs := Requests.lesson_seconds(Requests.PROMISE_HOURS)
	var t0: int = w.time
	t.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": sk, "since": w.time, "until": w.time + secs, "left": secs, "of": secs}
	t.action = {"type": "teach", "skill": sk, "student": pc.id}
	for r in rounds:
		_fed([pc, t])
		var got: Dictionary = Sim.practise(w, defs, pc, score)
		if not bool(got.get("ok", false)):
			break
		Sim.run(w, defs, Sim.PRACTICE_SECONDS)
	for m in 240:
		var c = t.ai.get("commit")
		if c == null or t.action == null or String(t.action.type) != "teach" or Requests.lesson_over(w, c):
			break
		_fed([pc, t])
		Sim.run(w, defs, 60)
	return [float(pc.skills[sk]) - level, float(w.time - t0) / Clock.HOUR]


## The hours of doing (the work, or a drill at the yard or the butts: Work.grow_skill, an hour of work an
## hour) that take someone from `level` up by `levels`.
func _doing_hours(sk: String, level: float, levels: float) -> float:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[sk] = level
	var h := 0.0
	while float(pc.skills[sk]) < level + levels and h < 5000.0:
		Work.grow_skill(defs, pc, sk, 0.25)
		h += 0.25
	return h


func lesson_levels_are_tuned() -> String:
	var rows := []
	var by := {}
	for case in [["melee", 1.0, 4], ["melee", 1.0, 0], ["melee", 20.0, 4], ["melee", 50.0, 4], ["foraging", 1.0, 4], ["foraging", 20.0, 4]]:
		var got := _one_lesson(String(case[0]), float(case[1]), int(case[2]), 1.0)
		var doing := _doing_hours(String(case[0]), float(case[1]), float(got[0]))
		var key := "%s %d %s" % [case[0], int(case[1]), "games" if int(case[2]) > 0 else "standing"]
		by[key] = [float(got[0]), float(got[1]), doing]
		rows.append("  %-22s +%.2f levels in %.1f game hours; the same by doing: %.1f hours (%.1fx)" % [key, got[0], got[1], doing, doing / maxf(float(got[1]), 0.01)])
	print("\n".join(rows))
	var m1: Array = by["melee 1 games"]
	if m1[0] < 1.0 or m1[0] > 2.5:
		return "a lesson with four good games at melee 1 should give one to two levels: %.2f" % m1[0]
	if by["melee 1 standing"][0] >= m1[0]:
		return "the games add to a lesson: %.2f standing, %.2f with games" % [by["melee 1 standing"][0], m1[0]]
	if by["foraging 1 games"][0] > 3.0:
		return "foraging 1: a lesson gives about two levels, not %.2f" % by["foraging 1 games"][0]
	if not (by["melee 20 games"][0] < m1[0] and by["melee 50 games"][0] < by["melee 20 games"][0] and by["foraging 20 games"][0] < by["foraging 1 games"][0]):
		return "less as levels rise: %s" % [by]
	for key in by:
		if by[key][2] < 2.0 * by[key][1]:
			return "%s: a lesson should be clearly better than doing (%.1f hours of doing for %.1f of lesson)" % [key, by[key][2], by[key][1]]
	return ""


# --- npc_tame_dogs -------------------------------------------------------------------------------

func _dog_near(w: World, area: Rect2i, dx: int) -> Object:
	var at := Vector2i(area.end.x + dx, area.get_center().y)
	var p := _open_spot(w, at)
	return Animals.spawn_at(w, defs, "dog", p)


## A stray dog by Brackenford: the village feeds it from its stores now and then until it follows
## one of them; then they keep it fed. A stray the player is winning over is left to them; nothing
## is drawn on a day with no stray about.
func villagers_befriend_a_stray_dog() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var area := Places.area(w, "brackenford")
	var rng0 = w.rng.state
	Companion.day(w, defs)
	if w.rng.state != rng0:
		return "no stray about, nothing drawn"
	pc.pos = _open_spot(w, Vector2i(area.end.x + 8, area.get_center().y))
	Tiers.update(w, defs)
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "raw_meat", 12)
	w.ledger_change("raw_meat", 12)
	for o in Places.members(w, "brackenford"):
		o.needs["belonging"] = 60.0   # (1.6: whoever is short of company takes a stray in)
	var dog = _dog_near(w, area, 3)
	var days := 0
	var keeper = null
	while days < 40:
		Companion.day(w, defs)
		w.time += Clock.DAY
		days += 1
		keeper = Companion.keeper(w, dog)
		if keeper != null:
			break
	var fed := w.events.filter(func(ev): return String(ev.kind) == "fed_stray" and int(ev.who[1]) == dog.id)
	if keeper == null:
		return "a villager should befriend the stray within 40 days (fed %d times)" % fed.size()
	if Places.home_id(w, keeper) != "brackenford":
		return "its keeper is of the village that fed it: %s" % Places.home_id(w, keeper)
	if fed.any(func(ev): return int(ev.who[0]) == pc.id):
		return "the player didn't feed it"
	print("  (%s of Brackenford befriended the stray in %d days, %d meals from the stores)" % [keeper.name, days, fed.size()])
	if Inventory.count(store.storage, "raw_meat") != 12 - fed.size():
		return "the meals came from the store: %d left of 12 after %d" % [Inventory.count(store.storage, "raw_meat"), fed.size()]
	# kept fed by its household
	for d in 20:
		Companion.day(w, defs)
		w.time += Clock.DAY
	if Companion.keeper(w, dog) != keeper:
		return "its keeper's household keeps it fed (it left)"
	# a stray the player is befriending is theirs to win
	var dog2 = _dog_near(w, area, 5)
	Inventory.add(pc.inventory, "raw_meat", 1)
	w.ledger_change("raw_meat", 1)
	pc.pos = dog2.pos + Vector2i(0, 2) if w.map.walkable(dog2.pos + Vector2i(0, 2)) else dog2.pos
	if Companion.feed(w, defs, pc, dog2) != "":
		return "(the player couldn't feed the second stray)"
	var n0 := w.events.size()
	for d in 3:
		Companion.day(w, defs)
		w.time += Clock.DAY
	for k in range(n0, w.events.size()):
		var ev = w.events[k]
		if String(ev.kind) == "fed_stray" and int(ev.who[1]) == dog2.id:
			return "villagers left the player's stray alone: %s" % [ev]
	return _problems(w)


# --- sapling_forest_repair -----------------------------------------------------------------------

## A young tree standing on forest (sung from a stump before 0.97), saved by an older build (no
## `sapling110`): loaded, it has forest floor under it, kept in the worked ground; saved again, the
## stamp is there, and a load of a stamped save doesn't run the repair again.
func young_trees_on_forest_get_forest_floor() -> String:
	var w := _world()
	var woods := Oaksong.woods_terrain(defs)
	var p := Vector2i(-1, -1)
	var from: Vector2i = w.pc_entity().pos
	for r in 80:
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				var q := from + Vector2i(dx, dy)
				if p.x < 0 and w.map.in_bounds(q) and w.map.terrain_at(q) == woods and w.structure_at(q) == null and not w.built_over(q):
					p = q
	if p.x < 0:
		return "(no forest near the start)"
	var s: Dictionary = w.add_structure(defs, "young_tree", p)
	s["planted"] = w.time
	s["tended"] = w.time
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var stamped := d.has("sapling110")
	d.erase("sapling110")   # as a build before 1.1 wrote it
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "didn't load: %s" % r.error
	var w2: World = r.world
	w2._defs = defs
	var floor_t := Oaksong.FLOOR if defs.has("terrain", Oaksong.FLOOR) else "grass"
	if w2.map.terrain_at(p) != floor_t:
		return "forest floor under the young tree: %s" % w2.map.terrain_at(p)
	var st = w2.structure_at(p)
	if st == null or String(st.type) != "young_tree":
		return "the young tree still stands"
	var worked: Array = w2.entities[w2.homestead].ai.get("worked", [])
	if not worked.has("%d,%d,%s" % [p.x, p.y, floor_t]):
		return "kept in the worked ground (so it holds on the next load)"
	var d2: Dictionary = Codec.to_dict(w2, defs, "t")
	if not stamped or not d2.has("sapling110"):
		return "this build's saves carry the stamp"
	var r2 := Codec.from_dict(d2, defs)
	if r2.world == null or r2.world.map.terrain_at(p) != floor_t:
		return "forest floor after a second load"
	# stamped: a young tree put on forest since isn't touched by a later load (the repair ran once)
	var w3: World = r2.world
	w3._defs = defs
	var q := Vector2i(-1, -1)
	for dy in range(-20, 21):
		for dx in range(-20, 21):
			var c := p + Vector2i(dx, dy)
			if q.x < 0 and w3.map.in_bounds(c) and w3.map.terrain_at(c) == woods and w3.structure_at(c) == null and not w3.built_over(c):
				q = c
	if q.x >= 0:
		w3.add_structure(defs, "young_tree", q)
		var r3 := Codec.from_dict(Codec.to_dict(w3, defs, "t"), defs)
		if r3.world == null or r3.world.map.terrain_at(q) != woods:
			return "a stamped save is not repaired again"
	return ""
