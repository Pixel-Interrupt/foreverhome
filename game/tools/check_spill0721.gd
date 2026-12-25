extends SceneTree
## 0.72.1: a full pack mid-work spills onto a pile and the work carries on (Work.spills,
## Work._spill_over). The playtest's day-339 save: felling timber stopped three times in a day,
## "Yara's pack is too full. Store or use something first." Now what won't fit goes on a pile at
## the worker's feet (systems/piles.gd tidies it into the stores after its grace, where it lies
## at a place), the player is told once a run, and the rule is everyone's: a villager's round
## spills the same way. Starting work on a pack already full is still refused.
## tests/test_spill0721.py runs it.
##   godot --headless --path game --script res://tools/check_spill0721.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Work := preload("res://sim/systems/work.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const PEN_AT := Vector2i(52, 133)
const BY_PEN := Vector2i(51, 134)

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["felling_carries_on_with_a_full_pack", "a_full_pack_still_cant_start", "a_villagers_round_spills_the_same",
			"a_slaughter_spills_its_drops", "the_pile_is_tidied_at_home"]
	if args.has("only"):
		names = [String(args.only)]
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

func _world(people := false) -> World:
	var w := World.new()
	w.found(defs, 7, UTC, people)
	w._defs = defs
	w.checks = true
	var summer: int = int(defs.config.calendar.seasons.find("summer")) * int(defs.config.calendar.season_days)
	w.time = (summer + 2) * Clock.DAY + 8 * Clock.HOUR
	w.weather = {"day": int(w.time / Clock.DAY), "offset": 0.0}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


## A walkable tile with forest all round it, near the start.
func _in_woods(w: World, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(1, from.y - 60), mini(w.map.height - 1, from.y + 60)):
		for x in range(maxi(1, from.x - 60), mini(w.map.width - 1, from.x + 60)):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != "forest" or w.structure_at(p) != null:
				continue
			var all := true
			for off in Work.AROUND:
				if w.map.terrain_at(p + off) != "forest":
					all = false
			var d: int = absi(x - from.x) + absi(y - from.y)
			if all and d < best_d:
				best = p
				best_d = d
	return best


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


## Stone into `e`'s pack until it holds within `room` kg of its limit.
func _fill(w: World, e, room: float) -> void:
	var kg: float = float(defs.get_def("items", "stone").get("weight", 1.0))
	var n := int(floor((Inventory.carry_limit(defs, e) - room - Inventory.weight(defs, e.inventory)) / kg))
	if n > 0:
		_give(w, e, "stone", n)


func _round_kg(e, pid: String) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var kg := 0.0
	for o in d.outputs:
		kg += float(defs.get_def("items", o.item).get("weight", 0.0)) * ceili(o.qty * Work.yield_mult(defs, e, d))
	return kg


## Every pile on or beside `p` and what it holds of `item`.
func _piled(w: World, p: Vector2i, item: String) -> int:
	var n := 0
	for s in w.structures:
		if Commands.is_loose(defs, s) and absi(int(s.pos[0]) - p.x) <= 1 and absi(int(s.pos[1]) - p.y) <= 1:
			n += Inventory.count(s.storage, item)
	return n


func _events(w: World, kind: String, who: int, since: int) -> Array:
	var out := []
	for ev in w.events:
		if int(ev.t) >= since and ev.kind == kind and ev.who.has(who):
			out.append(ev)
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- the checks -------------------------------------------------------------------------------

## The save's case: the player fells timber, repeating, and the pack fills after the first round.
## The work carries on; what won't fit lies on a pile at their feet; they are told once.
func felling_carries_on_with_a_full_pack() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _in_woods(w, pc.pos)
	if at.x < 0:
		return "no woods near the start"
	pc.pos = at
	_give(w, pc, "axe", 1)
	_fill(w, pc, _round_kg(pc, "fell_timber") + 0.5)   # room for one round, not two
	var since: int = w.time
	var err := Commands.apply(w, defs, {"type": "work", "process": "fell_timber", "repeat": true})
	if err != "":
		return "felling starts with room for a round: %s" % err
	for h in 10:
		_feed(pc)
		Sim.run(w, defs, Clock.HOUR)
		if pc.action == null:
			break
	var made := _events(w, "made", pc.id, since).size()
	var stopped := _events(w, "work_stopped", pc.id, since)
	var spilled := _events(w, "spilled", pc.id, since)
	var poles := _piled(w, pc.pos, "poles")
	var wood := _piled(w, pc.pos, "firewood")
	print("  felling: %d rounds, %d stops, %d told; piled %d poles, %d firewood; pack %.1f of %.1f kg" % [made, stopped.size(), spilled.size(), poles, wood, Inventory.weight(defs, pc.inventory), Inventory.carry_limit(defs, pc)])
	for ev in stopped:
		if String(ev.data.get("why", "")).contains("too full"):
			return "the work carries on, not stopped for a full pack: %s" % ev.data.why
	if made < 3:
		return "felling went on round after round: %d" % made
	if poles + wood <= 0:
		return "what won't fit lies on a pile at the feller's feet"
	if spilled.size() != 1:
		return "told once a run: %d" % spilled.size()
	if Inventory.weight(defs, pc.inventory) > Inventory.carry_limit(defs, pc) + 1e-6:
		return "the pack is never over its limit"
	return _problems(w)


## A pack already full when the work is asked for: refused, as before (only work under way spills).
## 0.91.1: but wood (`piles_when_full`: felling, as chopping firewood and cutting poles) is stacked
## where it's cut, so felling starts on a full pack; anything else is still refused
## (check_fix0911 `other_gathering_still_refuses`).
func a_full_pack_still_cant_start() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _in_woods(w, pc.pos)
	pc.pos = at
	_give(w, pc, "axe", 1)
	_fill(w, pc, 0.5)
	var err := Commands.apply(w, defs, {"type": "work", "process": "fell_timber", "repeat": true})
	if err != "":
		return "felling starts on a full pack (0.91.1): %s" % err
	return _problems(w)


## A villager's round of felling under way whose pack fills: the same rule (Work.tick, not the AI).
func a_villagers_round_spills_the_same() -> String:
	var w := _world(true)
	var hale = _who(w, "Hale")
	var at := _in_woods(w, hale.pos)
	hale.pos = at
	_give(w, hale, "axe", 1)
	var since: int = w.time
	if Work.start(w, defs, hale, "fell_timber", false) != "":
		return "Hale starts felling: %s" % Work.check(w, defs, hale, "fell_timber").why
	_fill(w, hale, 0.5)   # the pack fills while the tree comes down
	var t := 0
	while hale.action != null and t < 6 * 60:
		Work.tick(w, defs, hale, 60)
		t += 1
	var made := _events(w, "made", hale.id, since).size()
	var piled := _piled(w, hale.pos, "poles") + _piled(w, hale.pos, "firewood")
	print("  villager: %d round, %d piled; told %d" % [made, piled, _events(w, "spilled", hale.id, since).size()])
	if made != 1 or piled <= 0:
		return "Hale's round done and its overflow piled: %d made, %d piled; stopped %s" % [made, piled, _events(w, "work_stopped", hale.id, since)]
	if Inventory.weight(defs, hale.inventory) > Inventory.carry_limit(defs, hale) + 1e-6:
		return "Hale's pack is never over its limit"
	return ""


## Animal work too: a goat slaughtered with the pack filling meanwhile gives all its drops (they
## were capped at the pack's room before), the rest on a pile.
func a_slaughter_spills_its_drops() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if Building.placement_problem(w, defs, "pen", PEN_AT) != "":
		return "no room for a pen"
	var pen := w.add_structure(defs, "pen", PEN_AT)
	var goat := Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))
	Livestock.keep(w, defs, "goat", "homestead", Livestock.pen_tile(w, defs, pen, BY_PEN))   # (a village keeps its last: MIN_KEPT)
	pc.pos = BY_PEN
	var since: int = w.time
	var err := Commands.apply(w, defs, {"type": "work", "process": "slaughter_goat", "target": int(goat.id)})
	if err != "":
		return "slaughtering starts: %s" % err
	_fill(w, pc, 0.5)
	for m in 12:
		_feed(pc)
		Sim.run(w, defs, 10 * Clock.MINUTE)
		if pc.action == null:
			break
	var meat := Inventory.count(pc.inventory, "raw_meat") + _piled(w, pc.pos, "raw_meat")
	var hide := Inventory.count(pc.inventory, "hide") + _piled(w, pc.pos, "hide")
	print("  slaughter: %d meat, %d hide (%d meat piled)" % [meat, hide, _piled(w, pc.pos, "raw_meat")])
	if meat < 3 or hide < 1:
		return "every drop kept (3 meat and a hide at least): %d meat, %d hide" % [meat, hide]
	if _piled(w, pc.pos, "raw_meat") + _piled(w, pc.pos, "hide") <= 0:
		return "the drops that won't fit lie on a pile"
	if _events(w, "spilled", pc.id, since).size() != 1:
		return "told once"
	return _problems(w)


## A pile spilled at home is one the household tidies into its stores after its grace, as any
## pile (systems/piles.gd): on the tidy list then, and a day's sweep carries it in.
func the_pile_is_tidied_at_home() -> String:
	var w := _world(true)
	var pc = w.pc_entity()
	var home := Places.area(w, "homestead")
	var at := Vector2i(-1, -1)
	for y in range(home.position.y + 1, home.end.y - 1):
		for x in range(home.position.x + 1, home.end.x - 1):
			if at.x < 0 and w.structure_at(Vector2i(x, y)) == null and w.map.walkable(Vector2i(x, y)):
				at = Vector2i(x, y)
	pc.pos = at
	pc.action = {"type": "work", "process": "chop_firewood", "progress": 0, "repeat": true, "done": 0}
	_fill(w, pc, 0.5)
	_give(w, pc, "firewood", 6)
	Work._spill_over(w, defs, pc, {"firewood": 6})
	pc.action = null
	var pile = Commands.pile_at(w, defs, at)
	if pile == null or Inventory.count(pile.storage, "firewood") <= 0:
		return "the firewood that won't fit lies at the player's feet"
	var Piles = load("res://sim/systems/piles.gd")
	if Piles.at_place(w, defs, "homestead").has(pile):
		return "a pile lies its grace first (the player may come back for it)"
	w.time += (Piles.GRACE_HOURS + 1) * Clock.HOUR
	if not Piles.at_place(w, defs, "homestead").has(pile):
		return "past its grace the household tidies it"
	Piles.sweep(w, defs, "homestead", Places.members(w, "homestead"))
	Commands.clear_empty_piles(w, defs)
	if Commands.pile_at(w, defs, at) != null:
		return "a day's sweep carries it in"
	return ""
