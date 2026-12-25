extends SceneTree
## Succession (Slice 2, S2-M1): who can take over the homestead, what taking over does,
## and that the world goes on. tests/test_succession.py runs it.
##   godot --headless --path game --script res://tools/check_succession.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_settled_cast_are_heirs", "a_newcomer_must_wait", "the_dead_cannot_inherit",
			"succeeding_only_after_death", "the_heir_becomes_the_player", "the_world_goes_on",
			"the_old_character_is_remembered", "lineage_survives_a_save", "v6_world_gains_a_lineage"]:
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


func _kill_pc(w: World) -> void:
	var pc := w.pc_entity()
	pc.needs["water"] = 0.0
	pc.health = 0.5
	Sim.run(w, defs, Clock.HOUR)


func _names(list: Array) -> Array:
	return list.map(func(e): return e.name)


# --- scenarios ------------------------------------------------------------------------

func the_settled_cast_are_heirs() -> String:
	var w := _world()
	var h := _names(Succession.heirs(w, defs))
	return "" if h == ["Hale", "Tamsin"] else "expected Hale and Tamsin (settled a year), got %s" % [h]


func a_newcomer_must_wait() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	for b in Social.bonds_of(w, bree.id, "home"):   # 0.51: she moves (an heir's home bond is to where they live now)
		Social.end(w, b, "moved")
	Social.form(w, "home", bree.id, w.homestead)
	if "Bree" in _names(Succession.heirs(w, defs)):
		return "a bond formed today shouldn't count yet"
	w.time += int(defs.config.succession.min_days_at_home * Clock.DAY) + 1
	return "" if "Bree" in _names(Succession.heirs(w, defs)) else "after %s days at home Bree should be eligible" % defs.config.succession.min_days_at_home


func the_dead_cannot_inherit() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Needs.die(w, defs, hale)
	return "" if _names(Succession.heirs(w, defs)) == ["Tamsin"] else "the dead shouldn't be heirs"


func succeeding_only_after_death() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var msg := Commands.apply(w, defs, {"type": "succeed", "heir": hale.id})
	return "" if msg.contains("still alive") else "succession with a living character should be refused: '%s'" % msg


func the_heir_becomes_the_player() -> String:
	var w := _world()
	var old := w.pc_entity()
	var hale = _who(w, "Hale")
	hale.ai["goal"] = "gather_food"
	_kill_pc(w)
	if old.alive:
		return "the character should be dead"
	var orrin = _who(w, "Orrin")
	if Commands.apply(w, defs, {"type": "succeed", "heir": orrin.id}) == "":
		return "Orrin (Brackenford) shouldn't be able to take over the homestead"
	var err := Commands.apply(w, defs, {"type": "succeed", "heir": hale.id})
	if err != "":
		return err
	if w.pc != hale.id or not hale.ai.keys().all(func(k): return k in ["trait_marks", "nature", "recipes", "plans", "apart_tries"]) or hale.tier != 1:   # (0.54.2: only the nature still to earn)
		return "Hale should be the player character, free of his AI, in the bubble"
	if Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0}) != "":
		return "the player should be able to act as Hale"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_world_goes_on() -> String:
	var w := _world()
	var old := w.pc_entity()
	_kill_pc(w)
	Commands.apply(w, defs, {"type": "succeed", "heir": _who(w, "Hale").id})
	var t := w.time
	Commands.apply(w, defs, {"type": "wait", "hours": 6})
	if w.time != t + 6 * Clock.HOUR:
		return "time should run for the heir"
	if old.alive or old.action != null:
		return "the dead should stay dead and still"
	var tamsin = _who(w, "Tamsin")
	return "" if tamsin.alive and Invariants.check(w, defs).is_empty() else "the rest of the homestead should carry on"


func the_old_character_is_remembered() -> String:
	var w := _world()
	var old := w.pc_entity()
	_kill_pc(w)
	Commands.apply(w, defs, {"type": "succeed", "heir": _who(w, "Hale").id})
	if w.lineage.size() != 2 or int(w.lineage[0].id) != old.id or int(w.lineage[0].until) < 0 or int(w.lineage[1].until) != -1:
		return "lineage should close Wren's entry and open Hale's: %s" % [w.lineage]
	if not w.obituaries.any(func(o): return o.id == old.id):
		return "Wren should have an obituary"
	return "" if w.homestead_history.any(func(e): return e.kind == "succeeded") else "succession should be in the homestead's history"


func lineage_survives_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_succession_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world()
	_kill_pc(w)
	Commands.apply(w, defs, {"type": "succeed", "heir": _who(w, "Hale").id})
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	s.wipe()
	if w2.pc != w.pc or w2.lineage != w.lineage:
		return "the player character and lineage should reload as saved"
	return "" if w2.pc_entity().name == "Hale" else "loaded as %s" % w2.pc_entity().name


func v6_world_gains_a_lineage() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v6_tiers.json"), defs)
	if r.world == null:
		return r.error
	return "" if r.world.lineage.size() == 1 and int(r.world.lineage[0].id) == r.world.pc else "an older world should get a one-entry lineage"
