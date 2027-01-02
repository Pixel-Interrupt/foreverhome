extends SceneTree
## 0.84 (dream): the tutorial dream (sim/systems/dreaming.gd).
##   godot --headless --path game --script res://tools/check_dream084.gd [-- --only NAME]
## - the_dream_is_its_own_world: the island (36 x 30, water all round, no gates), four kind folk at
##   home who think well of the dreamer and the dreamer of them, the dreamer as the real character
##   is (name, people, look, attributes, skills) with a bed; nothing beyond the water. Building it
##   changes nothing in the real world (its save form and rng state are the same after).
## - it_is_never_saved: Store.save refuses a dream (ERR_UNAVAILABLE), save_async writes nothing, an
##   export writes nothing; the folder stays empty.
## - it_has_no_teeth: three days with every need run down: none falls below FLOOR, nobody dies
##   (Needs.die refused), nobody falls ill (fall_ill refused), no beast spawned, no raid, no band,
##   no far place; the folk get on with their lives.
## - the_steps_follow_the_acts: the steps advance on the acts themselves, in any order (walk,
##   gather, eat, drink, a campfire, a need's card, a night's sleep; 0.99: the first night's); all done.
## - waking_carries_nothing: 0.99 (apprentice; the designer: "Nothing from the tutorial dream carries
##   over, only the apprenticeship"): a skill raised in the dream, and one first learned there, stay
##   in the dream; nothing in the real world changes (its save form, and its rng state).
## - skipping_changes_nothing: a world founded after a dream was built is the world founded
##   without one, byte for byte; a world's save form has no trace of dreaming.
## - it_costs_little: a dream's event seen costs microseconds, a dream's day a second or so.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Export := preload("res://sim/save/export.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-12T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var names := ["the_dream_is_its_own_world", "it_is_never_saved", "it_has_no_teeth", "the_steps_follow_the_acts",
			"waking_carries_nothing", "skipping_changes_nothing", "it_costs_little"]
	var only := String(args.get("only", ""))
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


# --- helpers ----------------------------------------------------------------------------------

func _real(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"pc": {"name": "Ashlin", "colour": "#3a6ea5", "hair": "2:1", "skin": 3}})
	w._defs = defs
	return w


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _dream(real: World) -> World:
	return Dreaming.build(defs, real, UTC)


func _person(w: World, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


func _cmd(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


# --- scenarios --------------------------------------------------------------------------------

func the_dream_is_its_own_world() -> String:
	var real := _real()
	var before := _form(real)
	var rng_before := real.rng.state
	var d := _dream(real)
	if _form(real) != before or real.rng.state != rng_before:
		return "building the dream changed the real world"
	if d.map_id != "dream_isle" or d.map.width != 36 or d.map.height != 58:
		return "the island is %s %dx%d" % [d.map_id, d.map.width, d.map.height]
	if not d.map.gates.is_empty() or not (d.far.get("places", []) as Array).is_empty():
		return "something lies beyond the water: gates %s, far %s" % [d.map.gates, d.far]
	for x in d.map.width:
		for y in [0, d.map.height - 1]:
			if d.map.walkable(Vector2i(x, y)):
				return "the shore is open at %d,%d" % [x, y]
	var pc = d.pc_entity()
	var rp = real.pc_entity()
	if pc.name != rp.name or pc.people != rp.people or pc.skills != rp.skills or pc.attributes != rp.attributes:
		return "the dreamer isn't the real character: %s %s %s against %s %s %s" % [pc.name, pc.people, pc.skills, rp.name, rp.people, rp.skills]
	if pc.ai.get("look", {}) != rp.ai.get("look", {}):
		return "the dreamer's look %s isn't %s" % [pc.ai.get("look", {}), rp.ai.get("look", {})]
	if pc.bed == null:
		return "the dreamer has no bed"
	var folk := d.living_people().filter(func(e): return e.id != d.pc)
	if folk.size() != Dreaming.FOLK.size():
		return "%d folk on the isle" % folk.size()
	for f in folk:
		if Places.home_id(d, f) != "homestead":
			return "%s doesn't live in the village" % f.name
		if Social.opinion(d, f.id, pc.id) < 50.0 or Social.opinion(d, pc.id, f.id) < 50.0:
			return "%s and the dreamer don't think well of each other" % f.name
	if Places.home_id(d, pc) != "homestead":
		return "the dreamer isn't at home on the isle"
	if d.entities[d.homestead].name != Dreaming.PLACE_NAME:
		return "the village is %s" % d.entities[d.homestead].name
	if not Dreaming.active(d) or Dreaming.current(d).get("id", "") != "wake":   # 0.99.1: where waking is, first
		return "the dream doesn't begin with where to wake: %s" % Dreaming.current(d)
	Dreaming.mark(d, "wake")
	if Dreaming.current(d).get("id", "") != "walk":
		return "the dream's second step isn't the walk: %s" % Dreaming.current(d)
	return ""


func it_is_never_saved() -> String:
	var real := _real()
	var d := _dream(real)
	var dir := "user://check_dream084_store"
	var abs_dir := ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	var store := Store.new(dir)
	if store.save(d, defs, "check") != ERR_UNAVAILABLE:
		return "Store.save didn't refuse the dream"
	store.save_async(d, defs, "check")
	store.flush()
	if not DirAccess.get_files_at(abs_dir).is_empty():
		return "something was written: %s" % [DirAccess.get_files_at(abs_dir)]
	var ex_dir := "user://check_dream084_export"
	if not Export.write(d, defs, "check", [ex_dir]).is_empty():
		return "the dream was exported"
	if not Store.is_dream(d) or Store.is_dream(real):
		return "is_dream reads wrong"
	if store.save(real, defs, "check") != OK:
		return "the real world didn't save"
	return ""


func it_has_no_teeth() -> String:
	var real := _real()
	var d := _dream(real)
	var people := d.living_people()
	for e in people:
		for n in e.needs:
			e.needs[n] = 0.0
	var lowest := 100.0
	for h in 72:
		Sim.run(d, defs, Clock.HOUR)
		for e in d.living_people():
			for n in e.needs:
				lowest = minf(lowest, float(e.needs[n]))
	if lowest < Dreaming.FLOOR - 0.001:
		return "a need fell to %.1f" % lowest
	if d.living_people().size() != people.size():
		return "someone died: %d of %d alive" % [d.living_people().size(), people.size()]
	var pc = d.pc_entity()
	Needs.die(d, defs, pc, "check")
	if not pc.alive:
		return "Needs.die took the dreamer"
	var ill := Disease.fall_ill(d, defs, pc, String(defs.ids("diseases")[0]))
	if ill == "" or not pc.conditions.is_empty():
		return "the dreamer fell ill"
	for id in d.entity_ids():
		var e = d.entities[id]
		if e.kind == "animal" or e.hostile:
			return "a %s %s is on the isle" % [e.kind, e.name]
	for ev in d.events:
		if String(ev.kind) in ["fell_ill", "died", "raided", "raid_set_out", "band_formed", "animals_came", "trader_came", "petitioned"]:
			return "%s happened in the dream" % ev.kind
	if not (d.far.get("places", []) as Array).is_empty():
		return "far places were made"
	return ""


func the_steps_follow_the_acts() -> String:
	var real := _real()
	var d := _dream(real)
	Dreaming.mark(d, "wake")   # 0.99.1: the first step (where waking is) said and seen
	var pc = d.pc_entity()
	d.time = Clock.day(d.time) * Clock.DAY + 9 * Clock.HOUR
	# out of order first: eating and drinking before anything else counts, and the banner moves past them later
	var why := _cmd(d, {"type": "satisfy", "need": "food"})
	if why != "":
		return "eat: " + why
	if not d.dreaming.seen.has("eat") or Dreaming.current(d).id != "walk":
		return "eating wasn't seen, or the banner moved: %s" % [d.dreaming.seen]
	var woke: Vector2i = pc.pos
	pc.pos = Vector2i(22, 37)   # 1.6: beside the stream (nothing to drink in the pack)
	why = _cmd(d, {"type": "satisfy", "need": "water"})
	pc.pos = woke
	if why != "" or not d.dreaming.seen.has("drink"):
		return "drink: %s %s" % [why, d.dreaming.seen]
	# walk
	why = _cmd(d, {"type": "walk_to", "x": pc.pos.x + 4, "y": pc.pos.y})
	if why != "":
		return "walk: " + why
	Sim.run(d, defs, 30 * 60)
	if not d.dreaming.seen.has("walk"):
		return "the walk wasn't seen (at %s from %s)" % [pc.pos, d.dreaming.from]
	if Dreaming.current(d).id != "gather":
		return "after walking, eating and drinking the banner says %s" % Dreaming.current(d).id
	# gather beside the berry bushes
	pc.action = null
	pc.pos = Vector2i(25, 12)
	why = _cmd(d, {"type": "work", "process": "forage_berries"})
	if why != "":
		return "gather: " + why
	Sim.run(d, defs, 2 * Clock.HOUR)
	if not d.dreaming.seen.has("gather"):
		return "gathering wasn't seen"
	# a campfire beside them
	pc.action = null
	why = _cmd(d, {"type": "place_plan", "structure": "campfire", "x": 24, "y": 13})
	if why != "":
		return "place: " + why
	why = _cmd(d, {"type": "build"})
	if why != "":
		return "build: " + why
	Sim.run(d, defs, 2 * Clock.HOUR)
	if not d.dreaming.seen.has("campfire"):
		return "the campfire wasn't seen (plans %s)" % [d.plans]
	# 0.99 (npe_teach_basics): a need's card (the screen marks it: main._open_need); a chat, a favour,
	# and something made are the second night's now (check_dream099)
	for s in ["draw", "thatch", "sling", "rabbit", "cook", "meal", "pelts", "hood", "worn", "village", "talk"]:   # 1.6: check_dream160's; 1.7: check_dream170's
		Dreaming.mark(d, s)
	if Dreaming.current(d).id != "need":
		return "after the campfire the banner says %s" % Dreaming.current(d)
	Dreaming.mark(d, "need")
	if Dreaming.done(d) or Dreaming.current(d).id != "sleep":
		return "before sleeping the banner says %s" % Dreaming.current(d)
	# a night's sleep
	pc.action = null
	d.time = Clock.day(d.time) * Clock.DAY + 21 * Clock.HOUR
	pc.needs["rest"] = 60.0
	why = _cmd(d, {"type": "sleep"})
	if why != "":
		return "sleep: " + why
	if not d.dreaming.seen.has("sleep") or not Dreaming.done(d):
		return "after a night the steps seen are %s" % [d.dreaming.seen.keys()]
	if Dreaming.progress(d) != [Dreaming.STEPS.size(), Dreaming.STEPS.size()]:
		return "progress %s" % [Dreaming.progress(d)]
	return ""


func waking_carries_nothing() -> String:
	var real := _real()
	var d := _dream(real)
	var rp = real.pc_entity()
	var before_skills: Dictionary = rp.skills.duplicate()
	var rng_before := real.rng.state
	var pc = d.pc_entity()
	pc.skills["foraging"] = float(pc.skills.get("foraging", 0.0)) + 1.5
	pc.skills["medicine"] = 1.25
	pc.skills["cooking"] = maxf(0.0, float(pc.skills.get("cooking", 0.0)) - 1.0)
	pc.inventory.append({"item": "coin", "qty": 50, "spoil": 0.0})
	pc.needs["food"] = 60.0
	Sim.run(d, defs, Clock.HOUR)
	var expect := _form(real)
	var got := Dreaming.wake(d, real)
	if not got.is_empty():
		return "carried %s" % [got.keys()]
	if rp.skills != before_skills:
		return "the real character's skills are %s, were %s" % [rp.skills, before_skills]
	if _form(real) != expect:
		return "something changed in the real world"
	if real.rng.state != rng_before:
		return "the real world's rng moved"
	return ""


func skipping_changes_nothing() -> String:
	var a := _real(11)
	var form_a := _form(a)
	if form_a.contains("dreaming") or form_a.contains("dream_isle"):
		return "a world's save form mentions the dream"
	var d := _dream(a)
	Sim.run(d, defs, 6 * Clock.HOUR)
	var b := _real(11)
	if _form(b) != form_a:
		return "a world founded after a dream differs from one founded without"
	if _form(a) != form_a:
		return "the dream changed the world it was dreamt from"
	return ""


func it_costs_little() -> String:
	var real := _real()
	var d := _dream(real)
	var ev := {"t": d.time, "kind": "made", "who": [d.pc], "data": {"process": "forage_berries", "made": {}}}
	d.dreaming.seen = {}
	var t0 := Time.get_ticks_usec()
	for i in 10000:
		Dreaming.saw(d, ev)
	var per := float(Time.get_ticks_usec() - t0) / 10000.0
	var t1 := Time.get_ticks_msec()
	Sim.run(d, defs, Clock.DAY)
	var day_ms := Time.get_ticks_msec() - t1
	t1 = Time.get_ticks_msec()
	Sim.run(d, defs, Clock.DAY)
	var day2_ms := Time.get_ticks_msec() - t1
	t1 = Time.get_ticks_msec()
	Sim.run(real, defs, Clock.DAY)
	var real_ms := Time.get_ticks_msec() - t1
	print("  cost: an event seen %.2f µs; a dream's first day %d ms, its second %d ms; the real world's first day (%d alive) %d ms" % [per, day_ms, day2_ms, real.living_people().size(), real_ms])
	if per > 50.0:
		return "an event seen costs %.1f µs" % per
	return ""
