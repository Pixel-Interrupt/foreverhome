extends SceneTree
## 0.68.1: the designer's fixes after the 0.68 playtest, headless.
##  - Armour is kept in the armoury first: anything with an armour value (a jerkin, a hide cloak),
##    whatever its warmth, for the player and villagers alike (Places.store_for, the one order).
##  - Villagers put armour on when threatened: a band expected at home (the watch) or a fight
##    starting; the best they carry, or the stores' at home; back to the warmest after, and what
##    they took goes back to the armoury. Not the player.
##  - Taking apart goes on through a whole stack, as a craft's rounds do; never what is worn or held.
##  - The Arena: a stance changed takes up the weapon for it; the armoury's arms drawn for the match
##    (the best-fitting offered) on the copies only; each person's blow-by-blow from the match.
## tests/test_fix0681.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fix0681.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Unmake := preload("res://sim/systems/unmake.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-01T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["armour_goes_to_the_armoury_first", "villagers_arm_when_a_band_is_expected", "villagers_arm_as_a_fight_starts",
			"taking_apart_goes_through_the_stack", "arena_stance_takes_up_its_weapon", "arena_draws_from_the_armoury",
			"arena_blow_by_blow"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	return w


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _build(w: World, type: String) -> Dictionary:
	var home := _home(w)
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _give(w: World, stacks: Array, item: String, n: int, q := 0) -> void:
	Inventory.add(stacks, item, n, 0.0, q)
	w.ledger_change(item, n)


func _clear(w: World, stacks: Array, pred: Callable) -> void:
	for st in stacks.duplicate():
		if pred.call(String(st.item)):
			var got := Inventory.take(stacks, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))


func _villager(w: World):
	for e in Places.members(w, "homestead"):
		if e.id != w.pc and e.alive and e.kind == "person":
			return e
	return null


func _slot_of(item: String) -> String:
	return String(defs.get_def("items", item).get("slot", ""))


## A villager in a wool cloak (warmer than a hide cloak, no armour), any armour and cloak taken
## off, at home; an armoury with a hide cloak in it, the stores' other cloaks taken out.
func _dressed(w: World, e, armoury: Dictionary) -> void:
	_clear(w, e.inventory, func(i): return _slot_of(i) == "cloak" or float(defs.get_def("items", i).get("armour", 0)) > 0.0)
	_give(w, e.inventory, "wool_cloak", 1)
	for s in Places.stores(w, defs, _home(w)):
		_clear(w, s.storage, func(i): return _slot_of(i) == "cloak" or float(defs.get_def("items", i).get("armour", 0)) > 0.0)
	_give(w, armoury.storage, "hide_cloak", 1)
	e.pos = Vector2i(_home(w).get_center())


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- 1. armour in the armoury ---------------------------------------------------------------------

func armour_goes_to_the_armoury_first() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	if armoury.is_empty():
		return "an armoury"
	var home := _home(w)
	var e = _villager(w)
	for who in [w.pc_entity(), e]:
		for item in ["quilted_jerkin", "hide_cloak", "iron_cap"]:
			var s = Places.store_for(w, defs, who, home, item)
			if s == null or int(s.id) != int(armoury.id):
				return "%s's %s goes to %s, not the armoury" % [who.name, item, s.type if s != null else "nowhere"]
			if int(Places.put_order(w, defs, who, home, item)[0].id) != int(armoury.id):
				return "the armoury first of every store for %s" % item
		var c = Places.store_for(w, defs, who, home, "peasant_clothes")
		if c != null and int(c.id) == int(armoury.id):
			return "peasant clothes (no armour) are not the armoury's"
	return ""


# --- 2. armour on when threatened -----------------------------------------------------------------

func _expect_band(w: World, on: bool) -> void:
	var pe = w.entities[int(w.place_ids["homestead"])]
	var story: Dictionary = pe.ai.get("story", {})
	story["on"] = [{"refused_by": "check", "stage": "raid"}] if on else []
	pe.ai["story"] = story


func villagers_arm_when_a_band_is_expected() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	var pc = w.pc_entity()
	if e == null or armoury.is_empty():
		return "a villager and an armoury"
	_dressed(w, e, armoury)
	_clear(w, pc.inventory, func(i): return _slot_of(i) == "cloak")
	_give(w, pc.inventory, "wool_cloak", 1)
	_give(w, pc.inventory, "hide_cloak", 1)
	pc.pos = e.pos
	if String(Needs.worn(defs, e).get("cloak", "")) != "wool_cloak":
		return "dressed warm at first (%s)" % Needs.worn(defs, e)
	_expect_band(w, true)
	Clothes.armed_hour(w, defs)
	if String(Needs.worn(defs, e).get("cloak", "")) != "hide_cloak":
		return "a band expected: the hide cloak from the armoury on (%s)" % Needs.worn(defs, e)
	if Inventory.count(armoury.storage, "hide_cloak") != 0 or Inventory.count(e.inventory, "wool_cloak") != 1:
		return "the hide cloak taken from the armoury, the clothes still carried"
	if not Clothes.better_in(defs, e, armoury).is_empty():
		return "not dressed for warmth while armed"
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak":
		return "the player is not dressed for them (%s)" % Needs.worn(defs, pc)
	var arm0: int = Needs.carried_armour(defs, e)
	if arm0 < 1:
		return "the hide cloak's armour counts (%d)" % arm0
	# the band no longer expected: the warmest back on, the hide cloak back in the armoury
	_expect_band(w, false)
	Clothes.armed_hour(w, defs)
	if e.ai.has(Needs.ARMED) or String(Needs.worn(defs, e).get("cloak", "")) != "wool_cloak":
		return "stood down: warm clothes on again (%s)" % Needs.worn(defs, e)
	if Inventory.count(armoury.storage, "hide_cloak") != 1 or Inventory.count(e.inventory, "hide_cloak") != 0:
		return "the hide cloak put back in the armoury"
	return _problems(w)


func villagers_arm_as_a_fight_starts() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	if e == null or armoury.is_empty():
		return "a villager"
	_dressed(w, e, armoury)
	Inventory.take(armoury.storage, "hide_cloak", 1)
	_give(w, e.inventory, "hide_cloak", 1)
	w.ledger_change("hide_cloak", -1)
	e.pos = Vector2i(_home(w).end + Vector2i(30, 30))   # away from home: what they carry
	if String(Needs.worn(defs, e).get("cloak", "")) != "wool_cloak":
		return "warm at first"
	e.combat = {"next": w.time}
	Combat._began(w, e)
	if String(Needs.worn(defs, e).get("cloak", "")) != "hide_cloak":
		return "a fight: the hide cloak carried put on (%s)" % Needs.worn(defs, e)
	e.combat = {}
	Clothes.armed_hour(w, defs)
	if String(Needs.worn(defs, e).get("cloak", "")) != "wool_cloak" or Inventory.count(e.inventory, "hide_cloak") != 1:
		return "after it: warm again, the hide cloak still theirs (%s)" % Needs.worn(defs, e)
	# the player never
	var pc = w.pc_entity()
	_clear(w, pc.inventory, func(i): return _slot_of(i) == "cloak")
	_give(w, pc.inventory, "wool_cloak", 1)
	_give(w, pc.inventory, "hide_cloak", 1)
	pc.combat = {"next": w.time}
	Combat._began(w, pc)
	var on := String(Needs.worn(defs, pc).get("cloak", ""))
	pc.combat = {}
	if on != "wool_cloak" or pc.ai.has(Needs.ARMED):
		return "the player chooses their own (%s)" % on
	return _problems(w)


# --- 3. taking apart a stack ----------------------------------------------------------------------

func taking_apart_goes_through_the_stack() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var item := ""
	for cand in ["peasant_clothes", "spear", "club"]:
		_give(w, pc.inventory, cand, 6)
		if Unmake.refusal(w, defs, pc, cand) == "":
			item = cand
			break
		_clear(w, pc.inventory, func(i): return i == cand)
	if item == "":
		return "something the player can take apart where they stand"
	var keep := 0
	var on: Dictionary = Needs.worn(defs, pc)
	for slot in on:
		if slot != "" and String(on[slot]) == item:
			keep += 1
	for kind in ["melee", "ranged"]:
		if String(Arms.hand(defs, pc, kind).get("item", "")) == item:
			keep += 1
	var n0 := Inventory.count(pc.inventory, item)
	var r = Commands.apply(w, defs, {"type": "take_apart", "item": item})
	if pc.action == null or String(pc.action.type) != "unmake":
		return "begun (%s)" % [r]
	var took := 0
	for i in 600:
		Sim.run(w, defs, 60)
		took = w.events.filter(func(ev): return ev.kind == "took_apart" and int(ev.who[0]) == pc.id).size()
		if pc.action == null or String(pc.action.get("type", "")) != "unmake":
			break
		pc.needs["rest"] = 100.0
		pc.needs["hunger"] = 100.0
		pc.needs["thirst"] = 100.0
	var left := Inventory.count(pc.inventory, item)
	print("  %s: %d → %d, %d taken apart (kept %d worn or held)" % [item, n0, left, took, keep])
	if took < 2 or left != keep:
		return "one press goes through the stack: %d taken apart, %d left (%d kept)" % [took, left, keep]
	return _problems(w)


# --- 5./6. the Arena --------------------------------------------------------------------------------

func _arena_world() -> Array:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	_dressed(w, e, armoury)
	_clear(w, e.inventory, func(i): return defs.get_def("items", i).has("weapon"))
	_give(w, e.inventory, "club", 1)
	_give(w, e.inventory, "sling", 1)
	_give(w, armoury.storage, "longbow", 1)
	e.ai["hand"] = {"melee": ["club", 0], "ranged": ["sling", 0]}
	e.stance = {"intent": "defensive", "method": "melee"}
	return [w, armoury, e]


func _copy_of(a, real_id: int):
	for id in a.arena.sides.you:
		if int(a.arena.real.get(int(id), -1)) == real_id:
			return a.entities[int(id)]
	return null


func arena_stance_takes_up_its_weapon() -> String:
	var got := _arena_world()
	var w: World = got[0]
	var e = got[2]
	var a = Arena.build(w, defs, {"ground": "field", "foe": "band", "side": [w.pc, e.id], "bout": 1, "draws": {e.id: []},
			"stances": {e.id: {"intent": "aggressive", "method": "ranged"}}})
	var c = _copy_of(a, e.id)
	if c == null or String(c.stance.method) != "ranged":
		return "the copy fights ranged"
	if String(Arms.hand(defs, c, "ranged").get("item", "")) != "sling" or c.ai.get("hand", {}).has("ranged"):
		return "ranged: the sling taken up by the stance's rule (%s)" % [c.ai.get("hand")]
	# magic: a caster in hand
	_give(w, e.inventory, "staff", 1)
	var st: Dictionary = {}
	for sp in defs.listed("spells"):
		if String(defs.get_def("spells", sp).get("kind", "")) == "bolt" or defs.get_def("spells", sp).get("effect", {}).has("damage"):
			e.ai["spells"] = (e.ai.get("spells", []) as Array) + [sp]
			break
	Arena.fit_hand(defs, e, "magic")
	if String(e.ai.get("tool", "")) != "staff":
		return "magic: the staff in hand (%s)" % e.ai.get("tool", "")
	return ""


func arena_draws_from_the_armoury() -> String:
	var got := _arena_world()
	var w: World = got[0]
	var armoury: Dictionary = got[1]
	var e = got[2]
	var before := JSON.stringify(Codec.to_dict(w, defs, "check").duplicate(true).merged({"saved_at_utc": ""}, true))
	var stock: Array = Arena.armoury_stock(w, defs)
	if not stock.any(func(k): return String(k[0]) == "longbow") or not stock.any(func(k): return String(k[0]) == "hide_cloak"):
		return "the armoury's stock (%s)" % [stock]
	var offer: Array = Arena.offer(defs, e, "ranged", stock)
	if not offer.any(func(p): return String(p[0]) == "longbow") or not offer.any(func(p): return String(p[0]) == "hide_cloak"):
		return "ranged: the longbow and the jerkin offered (%s)" % [offer]
	if Arena.offer(defs, e, "melee", stock).any(func(p): return String(p[0]) == "longbow"):
		return "melee: no bow offered"
	var a = Arena.build(w, defs, {"ground": "field", "foe": "band", "side": [w.pc, e.id], "bout": 1, "draws": {w.pc: []},
			"stances": {e.id: {"intent": "aggressive", "method": "ranged"}}})
	var c = _copy_of(a, e.id)
	if c == null or Inventory.count(c.inventory, "longbow") != 1 or Inventory.count(c.inventory, "hide_cloak") != 1:
		return "the copy drew the longbow and the hide cloak (%s; draws %s)" % [c.inventory if c != null else "no copy", Arena.draws_for(w, defs, [w.pc_entity(), e], {e.id: {"intent": "aggressive", "method": "ranged"}}, {})]
	if String(Arms.hand(defs, c, "ranged").get("item", "")) != "longbow":
		return "the longbow in hand (%s)" % Arms.hand(defs, c, "ranged")
	if String(Needs.worn(defs, c).get("cloak", "")) != "hide_cloak":
		return "the jerkin worn in the match (%s)" % Needs.worn(defs, c)
	if Inventory.count(armoury.storage, "longbow") != 1 or Inventory.count(e.inventory, "longbow") != 0:
		return "the real armoury keeps its own"
	# a tap's choice: none drawn
	var a2 = Arena.build(w, defs, {"ground": "field", "foe": "band", "side": [w.pc, e.id], "bout": 2, "draws": {e.id: []}})
	var c2 = _copy_of(a2, e.id)
	if Inventory.count(c2.inventory, "longbow") != 0:
		return "nothing drawn when none is chosen"
	# one jerkin, two who'd want it: only one draws it
	var d: Dictionary = Arena.draws_for(w, defs, [w.pc_entity(), e], {}, {w.pc: [["hide_cloak", 0]], e.id: [["hide_cloak", 0]]})
	if d[w.pc].size() + d[e.id].size() != 1:
		return "one jerkin drawn once (%s)" % [d]
	var after := JSON.stringify(Codec.to_dict(w, defs, "check").duplicate(true).merged({"saved_at_utc": ""}, true))
	if after != before:
		return "the real world untouched"
	return ""


func arena_blow_by_blow() -> String:
	var got := _arena_world()
	var w: World = got[0]
	var e = got[2]
	var a = Arena.build(w, defs, {"ground": "field", "foe": "band", "side": [w.pc, e.id], "bout": 1})
	var c = _copy_of(a, e.id)
	var foe = a.entities[int(a.arena.sides.foe[0])]
	var spell := "ward"
	a.time += 42
	a.record("attacked", [c.id, foe.id], {"target": foe.id, "damage": 6, "item": "longbow", "method": "ranged"})
	a.record("attacked", [foe.id, c.id], {"target": c.id, "damage": 3, "item": "spear", "method": "melee"})
	a.record("attacked", [c.id, foe.id], {"target": foe.id, "damage": 0, "missed": true, "method": "ranged", "item": "longbow"})
	a.record("killed", [c.id, foe.id], {})
	a.record("fled", [c.id], {})
	a.record("rallied", [c.id], {})
	a.record("cast", [c.id], {"spell": spell, "target": -1})
	a.record("mended", [c.id, a.pc], {"spell": spell, "hp": 4})
	a.record("unwove", [c.id, foe.id], {"spell": spell, "took": 1})
	var lines: Array = Arena.lines_for(a, defs, c.id)
	var words := lines.map(func(l): return String(l[1]))
	print("  " + "\n  ".join(lines.map(func(l): return "%s %s" % l)))
	var pc_name := String(a.pc_entity().name)
	var sl := String(defs.get_def("spells", spell).label)
	var want := ["hit %s with a longbow for 6" % foe.name, "was hit by %s's spear for 3" % foe.name, "missed %s with a longbow" % foe.name,
			"slew %s" % foe.name, "fled", "rallied", "cast %s" % sl, "healed %s for 4" % pc_name, "unwove %s's %s" % [foe.name, sl.to_lower()]]
	if words != want:
		return "the lines in order: %s, wanted %s" % [words, want]
	if String(lines[0][0]) != "0:42":
		return "the match's time by each (%s)" % lines[0][0]
	return ""
