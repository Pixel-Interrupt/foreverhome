extends SceneTree
## 0.66: the Arena (systems/arena.gd), headless. Every ground and every opponent built and fought;
## the mirror match symmetric; the real world byte-identical after a whole bout (its save form
## before and after); no save of an arena's world written (Store refuses it, Export too); the
## sliders' tuning on the arena's world only; a bout ends with its summary (0.67.1: no let-it-run).
##   godot --headless --path game --script res://tools/check_arena066.gd -- [--playtest /abs/world14.json] [--only name]
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Export := preload("res://sim/save/export.gd")
const Codec := preload("res://sim/save/codec.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-30T00:00:00Z"

var defs: Defs
var playtest := ""
var failed := 0
var scratch := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	scratch = String(args.get("dir", OS.get_user_data_dir().path_join("check_arena066")))
	var names := ["every_ground_builds_and_fights", "every_opponent_builds_and_fights", "the_mirror_is_symmetric",
			"the_real_world_is_untouched", "no_save_is_written", "tuning_is_the_arenas_alone",
			"a_bout_ends_with_a_summary", "the_side_is_chosen", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	for n in names:
		if only != "" and n != only:
			continue
		var why = call(n)
		var ok: bool = why == ""
		print(("PASS " if ok else "FAIL ") + n + ("" if ok else ": " + String(why)))
		if not ok:
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world with its people: the player at the homestead with Hale and Tamsin.
func _real(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	var pc := w.pc_entity()
	if Inventory.count(pc.inventory, "spear") == 0:
		Inventory.add(pc.inventory, "spear", 1)
		w.ledger_change("spear", 1)
	pc.stance = {"intent": "aggressive", "method": "melee"}
	return w


## A bout run to its end (or `minutes`): {minutes, why}. (0.67.1: the player fights by the round as
## anyone does, and Arena.minute keeps both sides at it: no autopilot.)
func _run(a: World, minutes := 45) -> Dictionary:
	for i in minutes:
		Sim.run(a, defs, 60)
		var why := Arena.over(a, defs)
		if why != "":
			return {"minutes": i + 1, "why": why}
	return {"minutes": minutes, "why": Arena.over(a, defs)}


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true)


func every_ground_builds_and_fights() -> String:
	var real := _real()
	for g in Arena.GROUNDS:
		var a := Arena.build(real, defs, {"ground": g, "foe": "band", "bout": 1})
		if a.map == null or a.map.width < 20 or a.arena.ground != g:
			return "%s: no ground" % g
		if a.pc_entity() == null or not a.pc_entity().alive or a.pc == real.pc:
			return "%s: no copy of the player" % g
		for id in a.arena.sides.you + a.arena.sides.foe:
			var e = a.entities[id]
			if not a.map.walkable(e.pos):
				return "%s: %s stands on %s, not walkable" % [g, e.name, e.pos]
		match g:
			"palisade":
				if not a.structures.any(func(s): return String(s.type) == "palisade_ns"):
					return "palisade: no palisade"
			"woods":
				var trees := 0
				for y in a.map.height:
					for x in a.map.width:
						if a.map.terrain_at(Vector2i(x, y)) == "forest":
							trees += 1
				if trees < 60:
					return "woods: %d trees" % trees
			"bridge":
				var mid := a.map.width / 2
				if a.map.ground_walkable(Vector2i(mid, 2)) or not a.map.walkable(Vector2i(mid, mid)):
					return "bridge: the river or the deck is wrong"
				var route: Array = Pathing.find(a.map, a.pc_entity().pos, Vector2i(a.map.width - 3, mid))
				if route.is_empty():
					return "bridge: no way over"
			"home":
				var home_types := {}
				for s in a.structures:
					home_types[String(s.type)] = true
				if a.structures.is_empty() or not a.map.places.size() == 1:
					return "home: %d structures, %d places" % [a.structures.size(), a.map.places.size()]
				if not String(a.map.id).begins_with("arena_home_"):
					return "home: map id %s" % a.map.id
		var r := _run(a, 45)
		var s := Arena.summary(a, defs)
		var blows: int = s.people.reduce(func(acc, p): return acc + int(p.dealt), 0)
		print("  %s: %s after %d min, %d rounds, winner '%s', fell %s, broke %s" % [g, r.why, r.minutes, s.rounds, s.winner, s.fell, s.broke])
		if r.why == "" or s.rounds <= 0:
			return "%s: the bout never ended or nobody struck (%s, %d rounds)" % [g, r.why, s.rounds]
		if blows <= 0:
			return "%s: no damage done" % g
	return ""


func every_opponent_builds_and_fights() -> String:
	var real := _real()
	for f in Arena.FOES:
		var a := Arena.build(real, defs, {"ground": "field", "foe": f, "bout": 2})
		var foes: Array = a.arena.sides.foe
		if foes.is_empty():
			return "%s: nobody to fight" % f
		for id in foes:
			var e = a.entities[id]
			if not e.hostile:
				return "%s: %s not hostile" % [f, e.name]
		match f:
			"wolves":
				if not foes.all(func(id): return a.entities[id].animal == "wolf") or foes.size() < 2:
					return "wolves: not a pack of wolves"
			"boar":   # 0.67.1: a sounder matched to your side
				if foes.is_empty() or not foes.all(func(id): return a.entities[id].animal == "boar"):
					return "boar: not boars"
			"dead":
				if not foes.all(func(id): return a.entities[id].ai.has("undead")):
					return "dead: not the risen dead"
			"caster":
				if not foes.any(func(id): return a.entities[id].spells.has("firebolt") and String(a.entities[id].stance.method) == "magic"):
					return "caster: no caster in the band"
			"band":
				if not foes.all(func(id): return a.entities[id].kind == "person" and Combat.armed(defs, a.entities[id])):
					return "band: someone unarmed"
		var engaged := foes.filter(func(id): return not a.entities[id].combat.is_empty())
		if engaged.size() != foes.size():
			return "%s: only %d of %d came on" % [f, engaged.size(), foes.size()]
		var r := _run(a, 45)
		var s := Arena.summary(a, defs)
		print("  %s (%d): %s after %d min, %d rounds, winner '%s', fell %s, broke %s" % [f, foes.size(), r.why, r.minutes, s.rounds, s.winner, s.fell, s.broke])
		if r.why == "" or s.rounds <= 0:
			return "%s: the bout never ended or nobody struck (%s)" % [f, r.why]
	return ""


func the_mirror_is_symmetric() -> String:
	var real := _real()
	var side := Arena.fighters(real, defs).map(func(e): return e.id)
	var a := Arena.build(real, defs, {"ground": "field", "foe": "mirror", "side": side, "bout": 3})
	var you: Array = a.arena.sides.you
	var foe: Array = a.arena.sides.foe
	if you.size() != foe.size() or you.size() != side.size():
		return "%d against %d (side %d)" % [you.size(), foe.size(), side.size()]
	for i in you.size():
		var x = a.entities[you[i]]
		var y = a.entities[foe[i]]
		if y.name != "Mirror " + x.name:
			return "name %s against %s" % [x.name, y.name]
		var real_x = real.entities[int(a.arena.real[x.id])]
		for k in ["skills", "attributes", "spells", "needs", "injuries", "modifiers", "people"]:
			if JSON.stringify(x.get(k)) != JSON.stringify(y.get(k)):
				return "%s: %s differ" % [x.name, k]
		# (the stance as chosen: a fight's first calls can switch an ally to Protect for the fight)
		if String(y.stance.method) != String(real_x.stance.method) or String(x.stance.method) != String(real_x.stance.method):
			return "%s: stance %s / %s, real %s" % [x.name, x.stance, y.stance, real_x.stance]
		if JSON.stringify(x.inventory) != JSON.stringify(y.inventory) or x.hp != y.hp or x.hp_max != y.hp_max:
			return "%s: gear or HP differ" % x.name
		if Vector2i(a.map.width - 1 - x.pos.x, x.pos.y) != y.pos:
			return "%s at %s, the mirror at %s" % [x.name, x.pos, y.pos]
		if x.hostile or not y.hostile:
			return "%s: the sides' flags" % x.name
		if Places.home_id(a, x) != "homestead" or Places.home_id(a, y) != "mirror":
			return "%s: homes %s / %s" % [x.name, Places.home_id(a, x), Places.home_id(a, y)]
		var real_e = real.entities[int(a.arena.real[x.id])]
		if JSON.stringify(real_e.inventory) != JSON.stringify(x.inventory) or JSON.stringify(real_e.skills) != JSON.stringify(x.skills):
			return "%s: not the real one's gear and skills" % x.name
	var r := _run(a, 45)
	print("  mirror: %s after %d min, winner '%s'" % [r.why, r.minutes, Arena.summary(a, defs).winner])
	return "" if r.why != "" else "the mirror bout never ended"


func the_real_world_is_untouched() -> String:
	var real := _real()
	Sim.run(real, defs, 600)
	var before := _form(real)
	var t0: int = real.time
	var rng0: int = real.rng.state
	var events0: int = real.events.size()
	for g in ["field", "home"]:
		for f in ["band", "mirror", "wolves"]:
			var a := Arena.build(real, defs, {"ground": g, "foe": f, "bout": 4, "tuning": {"attack_speed": 2.0, "charge_speed": 0.5}})
			_run(a, 45)
			Arena.summary(a, defs)
	if real.time != t0 or real.rng.state != rng0 or real.events.size() != events0:
		return "the clock, the rng or the log moved"
	if not real.tuning.is_empty() or not real.arena.is_empty():
		return "the real world was given tuning or an arena"
	var after := _form(real)
	if after != before:
		var a := before.split("\n")
		var b := after.split("\n")
		for i in mini(a.size(), b.size()):
			if a[i] != b[i]:
				return "the save form differs at line %d: %s / %s" % [i, a[i].left(120), b[i].left(120)]
		return "the save form differs (%d against %d lines)" % [a.size(), b.size()]
	return ""


func no_save_is_written() -> String:
	var real := _real()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "bout": 5})
	var dir := scratch.path_join("store")
	DirAccess.make_dir_recursive_absolute(dir)
	for n in [Store.MAIN, Store.TMP, Store.PREV]:
		if FileAccess.file_exists(dir.path_join(n)):
			DirAccess.remove_absolute(dir.path_join(n))
	var store := Store.new(dir)
	var seq: int = a.save_seq
	if store.save(a, defs, "check") == OK:
		return "Store.save wrote the arena's world"
	store.save_async(a, defs, "check")
	store.save_async(a, defs, "check", true)
	store.flush()
	if store.has_world() or a.save_seq != seq:
		return "an arena's world reached the disk"
	if not Export.write(a, defs, "check", [scratch.path_join("exports")]).is_empty():
		return "Export wrote the arena's world"
	if store.save(real, defs, "check") != OK or not store.has_world():
		return "the real world could not be saved (the guard is too wide)"
	return ""


func tuning_is_the_arenas_alone() -> String:
	var real := _real()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "tuning": {"attack_speed": 1.75, "charge_speed": 0.25}})
	if absf(float(a.tuning.get("attack_speed", 0)) - 1.75) > 1e-6 or absf(float(a.tuning.get("charge_speed", 0)) - 0.25) > 1e-6:
		return "arena tuning %s" % a.tuning
	if absf(Combat.tune(a, defs, "attack_speed") - 1.75) > 1e-6:
		return "Combat.tune reads %f" % Combat.tune(a, defs, "attack_speed")
	if not real.tuning.is_empty() or absf(Combat.tune(real, defs, "attack_speed") - 1.0) > 1e-6:
		return "the real world's tuning %s" % real.tuning
	Arena.set_tuning(a, {"attack_speed": 9.0, "charge_speed": 0.1})
	if float(a.tuning.attack_speed) != 3.0 or float(a.tuning.charge_speed) != 0.25:
		return "not clamped: %s" % a.tuning
	var b := Arena.build(real, defs, {"ground": "field", "foe": "band"})
	if float(b.tuning.attack_speed) != 1.0 or float(b.tuning.charge_speed) != 1.0:
		return "a bout with no sliders: %s" % b.tuning
	return ""


func a_bout_ends_with_a_summary() -> String:
	var real := _real()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "bout": 6})
	var pc := a.pc_entity()
	pc.stance = {"intent": "defensive", "method": "melee"}   # (a stance that doesn't close: still in the fight from the start)
	var r := _run(a, 45)
	if r.why == "":
		return "never ended"
	if pc.combat.is_empty() and Arena.summary(a, defs).people.filter(func(p): return p.pc and p.dealt == 0 and p.taken == 0).size() > 0 and not pc.alive:
		return "the player took no part"
	var s := Arena.summary(a, defs)
	for k in ["why", "winner", "rounds", "minutes", "people", "fell", "broke"]:
		if not s.has(k):
			return "no %s in the summary" % k
	if s.people.is_empty() or not s.people.any(func(p): return p.pc):
		return "the player isn't in the summary"
	var you: Array = s.people.filter(func(p): return p.side == "you")
	var foe: Array = s.people.filter(func(p): return p.side == "foe")
	if you.is_empty() or foe.is_empty():
		return "a side is missing"
	var dealt: int = s.people.reduce(func(acc, p): return acc + int(p.dealt), 0)
	var taken: int = s.people.reduce(func(acc, p): return acc + int(p.taken), 0)
	if dealt != taken or dealt <= 0:
		return "dealt %d, taken %d" % [dealt, taken]
	if s.why in ["won", "lost"] and s.winner == "":
		return "%s with no winner" % s.why
	var me = s.people.filter(func(p): return p.pc)[0]
	print("  a bout: %s, winner '%s', %d rounds, %d min; you dealt %d, took %d" % [s.why, s.winner, s.rounds, s.minutes, me.dealt, me.taken])
	if me.dealt + me.taken == 0:
		return "the player never struck nor was struck"
	return ""


func the_side_is_chosen() -> String:
	var real := _real()
	var all := Arena.fighters(real, defs)
	if all.is_empty() or all[0] != real.pc_entity():
		return "the player isn't first"
	if all.size() < 2:
		return "no household fighters (%d)" % all.size()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": [real.pc]})
	if a.arena.sides.you.size() != 1:
		return "alone: %d on your side" % a.arena.sides.you.size()
	var b := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": [all[1].id]})
	if b.arena.sides.you.size() != 2 or not b.arena.sides.you.has(b.pc):
		return "the player left out"
	var one := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": [real.pc]})
	var many := Arena.build(real, defs, {"ground": "field", "foe": "band", "side": all.map(func(e): return e.id)})
	if many.arena.sides.foe.size() < one.arena.sides.foe.size():
		return "the band isn't matched to the side (%d alone, %d with all)" % [one.arena.sides.foe.size(), many.arena.sides.foe.size()]
	return ""


func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "can't read " + playtest
	var real: World = r.world
	var before := _form(real)
	var side := Arena.default_side(real, defs)
	print("  the side: %s" % ", ".join(side.map(func(id): return real.entities[id].name)))
	for g in Arena.GROUNDS:
		var a := Arena.build(real, defs, {"ground": g, "foe": "band" if g != "home" else "mirror", "side": side, "bout": 7})
		var res := _run(a, 45)
		var s := Arena.summary(a, defs)
		print("  %s: %d structures, %s after %d min, winner '%s', fell %s" % [g, a.structures.size(), res.why, res.minutes, s.winner, s.fell])
		if res.why == "":
			return "%s: never ended" % g
	if _form(real) != before:
		return "the playtest world changed"
	return ""
