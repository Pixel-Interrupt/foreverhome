extends SceneTree
## 0.95 (the designer's playtest notes): salting is always a full batch, for everyone; villagers take
## up again what they put down for a fight; (the Anvil's warning before an employer's task is in
## check_combat095's Anvil scenario; the tend drop on the map in ui_tend095_check).
## tests/test_fixes095.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Duel := preload("res://tools/duel_lib.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["salt_is_a_full_batch", "villagers_salt_full_batches", "a_villager_takes_up_the_cart_after_a_fight",
			"the_memory_survives_a_reload", "taken_by_someone_else_is_forgotten", "away_it_is_taken_back_at_once",
			"the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _clear(w: World, e) -> void:
	for st in e.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory.clear()


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


# --- 1. salt: always the full stack -----------------------------------------------------------

func salt_is_a_full_batch() -> String:
	var w := _world()
	var pc = w.pc_entity()
	for pid in ["salt_meat", "salt_fish"]:
		var d: Dictionary = defs.get_def("processes", pid)
		if not bool(d.get("full_batch", false)):
			return "%s isn't marked full_batch" % pid
		var meat := String(d.inputs[0].item)
		_clear(w, pc)
		_give(w, pc, meat, 1)
		_give(w, pc, "salt", 1)
		if Work.batch_units(w, defs, pc, d) != int(d.batch):
			return "%s: a round of %d with one to hand" % [pid, Work.batch_units(w, defs, pc, d)]
		var why: String = Work.check(w, defs, pc, pid).why
		print("  (%s with one: \"%s\")" % [pid, why])
		if why == "" or not why.begins_with("Only a full batch") or not why.contains("(have 1)"):
			return "%s with one to hand isn't refused as a short batch: %s" % [pid, why]
		var cmd = Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": true})
		if String(cmd) == "":
			return "%s: the command took one" % pid
		# five: still refused; six: one round, the salt used whole
		_give(w, pc, meat, 4)
		if Work.check(w, defs, pc, pid).why == "":
			return "%s: five could be salted" % pid
		_give(w, pc, meat, 1)
		if Work.check(w, defs, pc, pid).why != "":
			return "%s: six refused: %s" % [pid, Work.check(w, defs, pc, pid).why]
	# eight meat and two salt: a run salts six and stops with two left and a salt over
	_clear(w, pc)
	_give(w, pc, "raw_meat", 8)
	_give(w, pc, "salt", 2)
	var c2 = Commands.apply(w, defs, {"type": "work", "process": "salt_meat", "repeat": true})
	if String(c2) != "":
		return "can't salt eight: " + String(c2)
	Sim.run(w, defs, 3 * Clock.HOUR)
	var salted := Inventory.count(pc.inventory, "salted_meat")
	print("  (8 meat, 2 salt: %d salted, %d raw, %d salt left)" % [salted, Inventory.count(pc.inventory, "raw_meat"), Inventory.count(pc.inventory, "salt")])
	if Inventory.count(pc.inventory, "raw_meat") != 2 or Inventory.count(pc.inventory, "salt") != 1:
		return "a short last round was run"
	# the stores beside count for the batch too
	return _problems(w)


func villagers_salt_full_batches() -> String:
	var w := _world()
	var v = null
	for e in w.living_people():
		if e.id != w.pc and Places.home_id(w, e) != "":
			v = e
			break
	if v == null:
		return "no villager"
	var home := Places.home_area(w, v)
	var store = Places.store(w, defs, v, home)
	var fresh: float = float(defs.get_def("items", "raw_meat").spoilage.fresh_for_hours)
	for n in [3, 7]:
		_clear(w, v)
		_give(w, v, "raw_meat", n)
		_give(w, v, "salt", 2)
		for st in v.inventory:
			if String(st.item) == "raw_meat":
				st["spoil"] = fresh - 4.0
		var j: Dictionary = Preserve.job(w, defs, v, home, store)
		print("  (a villager with %d raw meat near turning: %s %s)" % [n, String(j.get("pid", "nothing")), str(j.get("qty", ""))])
		if String(j.get("pid", "")) == "salt_meat" and int(j.qty) != 6:
			return "a villager salts a short round of %d" % int(j.qty)
		if n >= 6 and String(j.get("pid", "")) == "salt_meat":
			Preserve.dry(w, defs, v, store, j, 3)
			if Inventory.count(v.inventory, "raw_meat") + Places.count_at(w, defs, home, "raw_meat") < n - 6:
				return "a villager salted past a full batch"
	# the bubble's work goes through the same check
	_clear(w, v)
	_give(w, v, "raw_meat", 4)
	_give(w, v, "salt", 1)
	if Work.check(w, defs, v, "salt_meat").why == "":
		return "a villager could salt four"
	return _problems(w)


# --- 2. what was put down for a fight, taken up again -----------------------------------------

## A villager hauling with a cart and forty stone meets a foe: the cart and the stone go down; the
## fight ends; returns [world, hauler, pile].
func _dropped(p_seed := 913) -> Array:
	var w := Duel.world(defs, p_seed)
	w._defs = defs
	var at: Vector2i = Duel.wild_tile(w, w.pc_entity().pos, 14, 8)
	var e = Duel.person(w, defs, "Hauler", at, ["spear"], "defensive", "melee")
	_give(w, e, "handcart", 1)
	_give(w, e, "stone", 40)
	var foe = Duel.person(w, defs, "Foe", at + Vector2i(4, 0), ["club"], "aggressive", "melee")
	foe.hostile = true
	Combat.engage(w, defs, foe, e)
	if e.combat.is_empty():
		Combat.engage(w, defs, e, foe)
	var mem = e.ai.get(Carts.DROPPED)
	var pile = null
	if mem is Dictionary:
		for s in w.structures:
			if int(s.id) == int(mem.p):
				pile = s
	# the fight over: the foe gone
	Combat.leave_combat(w, foe)
	Combat.leave_combat(w, e)
	for st in foe.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	foe.inventory.clear()
	w.entities.erase(foe.id)
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	return [w, e, pile]


func _has_it_back(e) -> bool:
	return Inventory.count(e.inventory, "handcart") == 1 and Inventory.count(e.inventory, "stone") == 40


func _run_until_back(w: World, e, minutes: int) -> int:
	for m in minutes:
		Sim.run(w, defs, 60)
		if _has_it_back(e):
			return m + 1
	return -1


func a_villager_takes_up_the_cart_after_a_fight() -> String:
	var r := _dropped()
	var w: World = r[0]
	var e = r[1]
	if r[2] == null or Inventory.count(r[2].storage, "handcart") != 1:
		return "nothing remembered of the drop: %s" % [e.ai.get(Carts.DROPPED)]
	print("  (dropped: %s)" % [e.ai[Carts.DROPPED]])
	e.action = null
	e.pos = e.pos + Vector2i(-6, 0)   # (a few tiles off, as a fight's steps leave them: a walk back to it)
	var job := Carts.pick_up_job(w, defs, e)
	if job.is_empty() or float(job.score) <= 0.05:
		return "no job to take it up: %s" % [job]
	var took := _run_until_back(w, e, 60)
	print("  (cart and stone back in %d minutes)" % took)
	if took < 0:
		return "not taken up again within the hour: cart %d, stone %d, goal %s" % [Inventory.count(e.inventory, "handcart"), Inventory.count(e.inventory, "stone"), String(e.ai.get("goal", ""))]
	if e.ai.has(Carts.DROPPED):
		return "still remembered after taking it up"
	# the pile, emptied, is gone
	for s in w.structures:
		if int(s.id) == int(r[2].id):
			return "the empty pile still stands"
	# not while a hostile is near
	var r2 := _dropped(914)
	var w2: World = r2[0]
	var e2 = r2[1]
	var wolf = Duel.person(w2, defs, "Lurker", e2.pos + Vector2i(3, 0), ["club"], "aggressive", "melee")
	wolf.hostile = true
	if not Carts.pick_up_job(w2, defs, e2).is_empty():
		return "goes back for it with a hostile three tiles off"
	return _problems(w)


func the_memory_survives_a_reload() -> String:
	var r := _dropped()
	var w: World = r[0]
	var e = r[1]
	e.action = null
	e.pos = e.pos + Vector2i(-6, 0)
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	w2.checks = true
	var e2 = w2.entities.get(e.id)
	if e2 == null or not e2.ai.has(Carts.DROPPED):
		return "the memory wasn't saved"
	var took := _run_until_back(w2, e2, 60)
	if took < 0:
		return "the reloaded villager didn't take it up within the hour"
	var took1 := _run_until_back(w, e, 60)
	print("  (back in %d minutes reloaded, %d not)" % [took, took1])
	if took1 != took:
		return "a reload went on differently (%d against %d minutes)" % [took, took1]
	return _problems(w2)


func taken_by_someone_else_is_forgotten() -> String:
	var r := _dropped()
	var w: World = r[0]
	var e = r[1]
	var pile = r[2]
	var pc = w.pc_entity()
	for item in ["handcart", "stone"]:
		Inventory.move(pile.storage, pc.inventory, item, Inventory.count(pile.storage, item))
	if not Carts.pick_up_job(w, defs, e).is_empty():
		return "a job for a pile somebody else emptied"
	if e.ai.has(Carts.DROPPED):
		return "not forgotten"
	# partly taken: what is left is taken up
	var r2 := _dropped()
	var w2: World = r2[0]
	var e2 = r2[1]
	Inventory.move(r2[2].storage, w2.pc_entity().inventory, "handcart", 1)
	Carts.pick_up_now(w2, defs, e2)
	if Inventory.count(e2.inventory, "handcart") != 0 or Inventory.count(e2.inventory, "stone") <= 0 or e2.ai.has(Carts.DROPPED):
		return "the rest wasn't taken: %d stone" % Inventory.count(e2.inventory, "stone")
	return _problems(w2)


func away_it_is_taken_back_at_once() -> String:
	var r := _dropped()
	var w: World = r[0]
	var e = r[1]
	Carts.pick_up_now(w, defs, e)
	if not _has_it_back(e) or e.ai.has(Carts.DROPPED):
		return "the hourly tier's arm didn't take it back"
	# lowered into tier 3 straight from the fight
	var r2 := _dropped()
	var w2: World = r2[0]
	var e2 = r2[1]
	Tier3.lower(w2, defs, e2)
	if not _has_it_back(e2):
		return "lowering into tier 3 didn't take it back"
	return _problems(w)


# --- the designer's world (`--playtest <world.json>`) -------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var pc = w.pc_entity()
	# a villager in the bubble drops a cart for a fight and takes it up again
	var v = null
	for e in w.living_people():
		if e.id != w.pc and e.tier == 1 and e.combat.is_empty() and not e.in_break and Places.home_id(w, e) != "":
			v = e
			break
	if v != null:
		_give(w, v, "handcart", 1)
		var foe = Duel.person(w, defs, "Foe", v.pos + Vector2i(2, 0) if w.map.walkable(v.pos + Vector2i(2, 0)) else v.pos, ["club"], "aggressive", "melee")
		foe.hostile = true
		Combat.engage(w, defs, foe, v)
		var dropped: bool = v.ai.has(Carts.DROPPED)
		Combat.leave_combat(w, foe)
		Combat.leave_combat(w, v)
		for st in foe.inventory.duplicate():
			w.ledger_change(String(st.item), -int(st.qty))
		foe.inventory.clear()
		w.entities.erase(foe.id)
		var back := -1
		var hour0: int = w.time % Clock.DAY / Clock.HOUR
		# (a night's watch, 0.6, or a lamp to light comes first: the cart after, the same night or morning;
		# 1.3: a day, not 12 hours: dropped at 21:00 it waits through the watch and a night's sleep, to 09:00)
		for m in 24 * 60:
			Sim.run(w, defs, 60)
			if Inventory.count(v.inventory, "handcart") >= 1:
				back = m + 1
				break
		print("  (%s dropped the cart at %02d:00: %s; back in %d minutes)" % [v.name, hour0, dropped, back])
		if dropped and back < 0:
			return "%s didn't take the cart up again on the designer's world" % v.name
	else:
		print("  (nobody in the bubble to try the cart on)")
	Sim.run(w, defs, 3 * Clock.HOUR)
	var after := Invariants.check(w, defs)
	print("  three hours on, %d invariant notes (%d before)" % [after.size(), before])
	if after.size() > before:
		return "new invariant problems: %s" % [after]
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	return "" if r2.world != null else "didn't round-trip"
