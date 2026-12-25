extends SceneTree
## New playthroughs (Slice 2, S2-M2): a stranger arrives, the old character lives on,
## strangers must be taken in before they count. tests/test_succession.py runs it.
##   godot --headless --path game --script res://tools/check_newcomer.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Social := preload("res://sim/systems/social.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_stranger_arrives", "the_old_character_lives_on", "a_stranger_is_no_heir",
			"asking_to_stay", "a_stranger_can_arrive_after_a_death", "names_dont_repeat", "reload_keeps_it_all"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _run(w: World, hours: int) -> void:
	var pc := w.pc_entity()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0


# --- scenarios ------------------------------------------------------------------------

func a_stranger_arrives() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var err := Commands.apply(w, defs, {"type": "new_character"})
	if err != "":
		return err
	var pc := w.pc_entity()
	if pc == wren or pc.name == "Wren" or not pc.alive:
		return "a new person should be the player character"
	if pc.pos != w.map.spawn or Succession.home_since(w, pc.id) != Succession.NO_HOME:
		return "the newcomer arrives at the spawn with no home"
	if pc.inventory.is_empty() or pc.skills.size() < 2:
		return "the newcomer should have a kit and a couple of skills: %s %s" % [pc.inventory, pc.skills]
	if w.lineage.size() != 2 or int(w.lineage[1].id) != pc.id or int(w.lineage[0].until) < 0:
		return "lineage should record the change: %s" % [w.lineage]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_old_character_lives_on() -> String:
	var w := _world()
	var wren := w.pc_entity()
	Commands.apply(w, defs, {"type": "new_character"})
	if wren.bed == null:
		return "Wren should get a bed in the hut"
	_run(w, 3 * Clock.DAY / Clock.HOUR)
	if not wren.alive:
		return "Wren died of %s on her own" % wren.cause
	if not wren.ai.has("goal"):
		return "Wren should be living under the AI now"
	return "" if Succession.heirs(w, defs).any(func(e): return e.id == wren.id) else "Wren, who founded the place, should be an heir"


func a_stranger_is_no_heir() -> String:
	var w := _world()
	Commands.apply(w, defs, {"type": "new_character"})
	var pc := w.pc_entity()
	var wren = _who(w, "Wren")
	pc.needs["water"] = 0.0
	pc.health = 0.5
	Sim.run(w, defs, Clock.HOUR)
	var heirs := Succession.heirs(w, defs).map(func(e): return e.name)
	if "Wren" not in heirs or not heirs.all(func(n): return n != pc.name):
		return "heirs after the stranger's death should be the settled, not the stranger: %s" % [heirs]
	return ""


func asking_to_stay() -> String:
	var w := _world()
	Commands.apply(w, defs, {"type": "new_character"})
	var pc := w.pc_entity()
	var hale = _who(w, "Hale")
	pc.pos = hale.pos + Vector2i(1, 0) if w.map.walkable(hale.pos + Vector2i(1, 0)) else hale.pos + Vector2i(-1, 0)
	hale.action = null
	var opts: Array = Requests.options(w, defs, pc, hale).map(func(o): return o[0])
	if not "stay" in opts:
		return "a stranger should be able to ask to stay: %s" % [opts]
	w.opinions[Vector2i(hale.id, pc.id)] = -10.0
	Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "stay"})
	if Succession.home_since(w, pc.id) != Succession.NO_HOME:
		return "Hale shouldn't take in someone he thinks little of"
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	Commands.apply(w, defs, {"type": "ask", "of": hale.id, "request": "stay"})
	if Succession.home_since(w, pc.id) == Succession.NO_HOME:
		return "Hale should take in someone he thinks the world of: %s" % w.events[-1].data
	if pc.bed == null:
		return "the newcomer should get a bed"
	if "stay" in Requests.options(w, defs, pc, hale).map(func(o): return o[0]):
		return "once home, no need to ask again"
	# Heirs never include the current character; but once this one steps back, after a
	# season at home they'd count.
	w.time += int(defs.config.succession.min_days_at_home * Clock.DAY) + 1
	Commands.apply(w, defs, {"type": "new_character"})
	return "" if Succession.heirs(w, defs).any(func(e): return e.id == pc.id) else "after a season at home they should count as an heir once they've stepped back"


func a_stranger_can_arrive_after_a_death() -> String:
	var w := _world()
	var wren := w.pc_entity()
	wren.needs["water"] = 0.0
	wren.health = 0.5
	Sim.run(w, defs, Clock.HOUR)
	var err := Commands.apply(w, defs, {"type": "new_character"})
	if err != "":
		return err
	var pc := w.pc_entity()
	if not pc.alive or pc == wren:
		return "someone new should be playing"
	if Commands.apply(w, defs, {"type": "wait", "hours": 1}) != "":
		return "time should run again"
	return "" if Invariants.check(w, defs).is_empty() else "%s" % Invariants.check(w, defs)


func names_dont_repeat() -> String:
	var w := _world()
	var seen := {}
	for i in 5:
		Commands.apply(w, defs, {"type": "new_character"})
		var n: String = w.pc_entity().name
		if seen.has(n):
			return "%s arrived twice" % n
		seen[n] = true
	return ""


func reload_keeps_it_all() -> String:
	var dir := ProjectSettings.globalize_path("user://check_newcomer_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(3)
	Commands.apply(w, defs, {"type": "new_character"})
	_run(w, 2)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	w2.checks = true
	for x in [w, w2]:
		Sim.run(x, defs, 6 * Clock.HOUR)
	s.wipe()
	var a := Codec.to_dict(w, defs, "t")
	var b := Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	return "" if Codec.to_json(a) == Codec.to_json(b) else "the world with two characters went differently after a reload"
