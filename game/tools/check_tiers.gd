extends SceneTree
## Simulation tiers (M5): the bubble and the settlement tier, moving between them, the
## item ledger and invariants, the passer-by. tests/test_tiers.py runs it.
##   godot --headless --path game --script res://tools/check_tiers.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const VILLAGE := Vector2i(203, 123)
const HOME := Vector2i(52, 131)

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
	for name in ["everyone_starts_in_the_bubble", "leaving_demotes_and_coming_back_promotes",
			"the_homestead_lives_on_while_you_are_away", "demotion_finishes_a_walk_and_keeps_work",
			"promotion_puts_sleepers_in_bed", "the_ledger_catches_a_conjured_item", "invariants_hold_for_ten_days",
			"same_world_after_a_reload_in_tier_2", "a_passer_by_comes_and_goes", "a_passer_by_who_matters_stays",
			"idle_time_is_skipped_exactly", "v5_world_gets_tiers_and_a_ledger"]:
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


## Runs time with the player character's needs kept met; returns invariant problems.
func _run(w: World, seconds: int) -> PackedStringArray:
	var pc := w.pc_entity()
	var out := PackedStringArray()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		seconds -= s
		out.append_array(Invariants.check(w, defs))
		for ev in w.events:
			if ev.kind == "invariant_failed":
				out.append_array(ev.data.problems)
		if not out.is_empty():
			return out
	return out


func _walk_to(w: World, to: Vector2i) -> PackedStringArray:
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y})
	if err != "":
		return PackedStringArray([err])
	var out := PackedStringArray()
	for i in 6:
		out.append_array(_run(w, Clock.HOUR))
		if w.pc_entity().action == null or not out.is_empty():
			break
	return out


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- scenarios ------------------------------------------------------------------------

func everyone_starts_in_the_bubble() -> String:
	var w := _world()
	Sim.run(w, defs, 120)
	var hale = _who(w, "Hale")
	var orrin = _who(w, "Orrin")
	return "" if hale.tier == 1 and orrin.tier == 2 else "at home, Hale should be in the bubble (%d) and Orrin away (%d)" % [hale.tier, orrin.tier]


func leaving_demotes_and_coming_back_promotes() -> String:
	var w := _world()
	var p := _walk_to(w, VILLAGE)
	if not p.is_empty():
		return "; ".join(p)
	var hale = _who(w, "Hale")
	var orrin = _who(w, "Orrin")
	if hale.tier != 2 or orrin.tier != 1:
		return "in the village, Hale should be away (%d) and Orrin in the bubble (%d)" % [hale.tier, orrin.tier]
	p = _walk_to(w, HOME)
	if not p.is_empty():
		return "; ".join(p)
	if hale.tier != 1 or not w.map.walkable(hale.pos):
		return "back home, Hale should be in the bubble on open ground"
	return ""


func the_homestead_lives_on_while_you_are_away() -> String:
	var w := _world()
	_walk_to(w, VILLAGE)
	var t0 := w.time
	var p := _run(w, 2 * Clock.DAY)
	if not p.is_empty():
		return "; ".join(p)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	if not hale.alive or not tamsin.alive or hale.tier != 2:
		return "both should be alive, and away"
	var ate := false
	var fed := false
	for ev in w.events:
		if ev.t < t0:
			continue
		if ev.kind == "satisfied" and (hale.id in ev.who or tamsin.id in ev.who):
			ate = true
		if ev.kind == "fed_fire" and (hale.id in ev.who or tamsin.id in ev.who):
			fed = true
	if not ate or not fed:
		return "while Wren was away they should have eaten (%s) and kept the fire (%s)" % [ate, fed]
	# 0.37: the home's fire is the hearth they sleep by (the player, with no bed, counts as in
	# the hut's free bed): the yard campfire is nobody's to keep.
	var fire = load("res://sim/systems/places.gd").fire(w, defs, load("res://sim/systems/places.gd").area(w, "homestead"))
	return "" if fire != null and Fire.lit(fire) else "the homestead fire is out after two days"


func demotion_finishes_a_walk_and_keeps_work() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	hale.action = {"type": "walk", "path": [[50, 131], [51, 131]], "progress": 10}
	Tiers.demote(w, defs, hale)
	if hale.pos != Vector2i(51, 131) or hale.action != null:
		return "a demoted walk should end at its destination"
	var tamsin = _who(w, "Tamsin")
	tamsin.action = {"type": "work", "process": "forage_berries", "progress": 1200, "repeat": true, "done": 0}
	Tiers.demote(w, defs, tamsin)
	return "" if tamsin.t2.work.progress == 1200.0 and tamsin.action == null else "work in progress should be kept as hours"


func promotion_puts_sleepers_in_bed() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	Tiers.demote(w, defs, hale)
	hale.action = {"type": "sleep", "since": w.time, "forced": false}
	hale.pos = Vector2i(100, 100)
	Tiers.promote(w, defs, hale)
	return "" if hale.pos == hale.bed and hale.action != null else "a sleeper should come back in bed, asleep"


func the_ledger_catches_a_conjured_item() -> String:
	var w := _world()
	if not Invariants.check(w, defs).is_empty():
		return "a new world should pass: %s" % Invariants.check(w, defs)
	Inventory.add(w.pc_entity().inventory, "poles", 1)  # from nowhere
	var p := Invariants.check(w, defs)
	return "" if p.size() == 1 and p[0].begins_with("poles") else "expected one poles problem, got %s" % p


func invariants_hold_for_ten_days() -> String:
	var w := _world(3)
	for leg in 4:
		var p := _walk_to(w, VILLAGE if leg % 2 == 0 else HOME)
		if p.is_empty():
			p = _run(w, Clock.DAY + 6 * Clock.HOUR)
		if not p.is_empty():
			return "leg %d: %s" % [leg, "; ".join(p)]
	return ""


func same_world_after_a_reload_in_tier_2() -> String:
	var dir := ProjectSettings.globalize_path("user://check_tiers_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(5)
	_walk_to(w, VILLAGE)
	_run(w, 5 * Clock.HOUR)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	w2.checks = true
	for x in [w, w2]:
		Sim.run(x, defs, 8 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "the settlement tier went differently after a reload"


func a_passer_by_comes_and_goes() -> String:
	var w := _world()
	_walk_to(w, VILLAGE)
	var p = w.entities.get(int(w.passer.get("id", -1)))
	if p == null or p.persistent:
		return "arriving in Brackenford should bring an ephemeral passer-by"
	var pid: int = p.id
	_walk_to(w, HOME)
	if w.entities.has(pid) or not w.passer.is_empty():
		return "a stranger nobody knew should be gone once Wren leaves"
	return "" if w.events.any(func(e): return e.kind == "passed_on") else "no 'passed_on' event"


func a_passer_by_who_matters_stays() -> String:
	var w := _world()
	_walk_to(w, VILLAGE)
	var p = w.entities.get(int(w.passer.get("id", -1)))
	w.opinions[Vector2i(p.id, w.pc)] = 35.0  # they took to Wren
	_walk_to(w, HOME)
	if not w.entities.has(p.id) or not p.persistent:
		return "someone with an opinion of Wren should become persistent"
	return "" if not Social.bonds_between(w, p.id, w.place_ids["brackenford"], "home").is_empty() else "they should settle in Brackenford"


func idle_time_is_skipped_exactly() -> String:
	var a := _world(9)
	var b := _world(9)
	a.checks = false
	b.checks = false
	Sim.run(a, defs, 6 * Clock.HOUR)
	for i in 6 * Clock.HOUR / Sim.TICK:
		Sim.step(b, defs)
	return "" if _form(a) == _form(b) else "skipping idle ticks changed the world"


func v5_world_gets_tiers_and_a_ledger() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v5_neighbours.json"), defs)
	if r.world == null:
		return r.error
	var p := Invariants.check(r.world, defs)
	if not p.is_empty():
		return "a migrated world should pass its invariants: %s" % p
	Sim.run(r.world, defs, Clock.HOUR)
	return ""
