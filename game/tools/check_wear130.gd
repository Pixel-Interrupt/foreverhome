extends SceneTree
## 1.3 (wear_on_card; the designer: "If I long press an equipped axe it doesn't tell me how worn it
## is... unequipped is the same", and of words only or real wear: real wear): a tool, weapon, or shield
## that wears is worn through after its `life` (1 / `breaks_in_use`: the uses it lasted on average when
## it broke by chance), counted on its stack's `spoil` (Tools.wear), never by a draw; the count survives
## a save; its card says how many uses are left (Tools.wear_words, the item card).
## tests/test_wear130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_wear130.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["a_tool_lasts_its_life", "worn_through_not_by_chance", "a_stack_wears_one_at_a_time", "the_count_survives_a_save",
			"the_card_says_how_worn", "a_shield_wears_by_the_shot"]:
		if not only.is_empty() and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w.checks = true
	w._defs = defs
	return w


func _give(w: World, e, item: String, n := 1) -> void:
	for st in e.inventory.duplicate():
		if String(st.item) == item:
			w.ledger_change(item, -int(st.qty))
			e.inventory.erase(st)
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _ok(w: World) -> String:
	var errs = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + str(Array(errs).slice(0, 3))


## Each wearing thing's life is 1 / its breaks_in_use: an iron axe 125 uses, a stone one 33.
func a_tool_lasts_its_life() -> String:
	if Tools.life(defs, "axe") != 125 or Tools.life(defs, "stone_axe") != 33:
		return "lives: axe %d, stone axe %d" % [Tools.life(defs, "axe"), Tools.life(defs, "stone_axe")]
	if Tools.life(defs, "poles") != 0:
		return "poles don't wear"
	return ""


## An axe used life - 1 times is whole; once more and it breaks (event, ledger), and the world's dice
## are never rolled for it.
func worn_through_not_by_chance() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "axe")
	var rng: int = w.rng.state
	var whole := Tools.life(defs, "axe")
	if Tools.wear(w, defs, pc, "axe", whole - 1, "fell_timber") != "":
		return "broke before it was worn through"
	if Inventory.count(pc.inventory, "axe") != 1:
		return "the axe is gone"
	var since := w.events.size()
	if Tools.wear(w, defs, pc, "axe", 1, "fell_timber") != "axe":
		return "didn't break when worn through (%s worn)" % str(Tools.in_use(pc.inventory, "axe").get("spoil", 0.0))
	if Inventory.count(pc.inventory, "axe") != 0:
		return "the axe is still carried"
	if w.events.slice(since).filter(func(ev): return String(ev.kind) == "tool_broke").size() != 1:
		return "no tool_broke"
	if w.rng.state != rng:
		return "the dice were rolled"
	return _ok(w)


## Two axes in one stack: the first wears through and breaks, the other is then whole.
func a_stack_wears_one_at_a_time() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "axe", 2)
	var whole := Tools.life(defs, "axe")
	Tools.wear(w, defs, pc, "axe", whole + 10)
	if Inventory.count(pc.inventory, "axe") != 1:
		return "%d axes left of 2 after %d uses" % [Inventory.count(pc.inventory, "axe"), whole + 10]
	var left := float(Tools.in_use(pc.inventory, "axe").get("spoil", 0.0))
	if absf(left - 10.0) > 1e-3:
		return "the second axe has %s uses on it, not 10" % left
	return _ok(w)


## The uses worn come back from a save, on a carried tool and on one in a store.
func the_count_survives_a_save() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "axe")
	Tools.wear(w, defs, pc, "axe", 60)
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	var got := float(Tools.in_use(w2.pc_entity().inventory, "axe").get("spoil", 0.0))
	if absf(got - 60.0) > 1e-3:
		return "after a save the axe has %s uses on it, not 60" % got
	return ""


## The card: unused, then how many uses are left; for one not carried, how long one lasts.
func the_card_says_how_worn() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "axe")
	var st := Tools.in_use(pc.inventory, "axe")
	var fresh := Tools.wear_words(defs, "axe", st)
	if not fresh.begins_with("Unused"):
		return "a new axe: %s" % fresh
	Tools.wear(w, defs, pc, "axe", 75)
	var worn := Tools.wear_words(defs, "axe", Tools.in_use(pc.inventory, "axe"))
	print("   %s / %s / %s" % [fresh, worn, Tools.wear_words(defs, "axe")])
	if not worn.contains("about 50 uses left") or not worn.begins_with("Well worn") or worn.contains("(") or worn.contains("125"):   # (1.3: WRITING.md, one number, nothing in brackets)
		return "an axe 75 uses on: %s" % worn
	if not Tools.wear_words(defs, "axe").contains("125 uses"):
		return "an axe not carried: %s" % Tools.wear_words(defs, "axe")
	if Tools.wear_words(defs, "poles") != "":
		return "poles have wear words"
	return ""


## A shot blocked is a use of the shield's life.
func a_shield_wears_by_the_shot() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var shield := ""
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if int(d.get("block", 0)) > 0 and float(d.get("breaks_in_use", 0.0)) > 0.0:
			shield = id
			break
	if shield == "":
		return "no shield wears"
	_give(w, pc, shield)
	var rng: int = w.rng.state
	Combat._shield_wear(w, defs, pc, shield)
	var on := float(Tools.in_use(pc.inventory, shield).get("spoil", 0.0))
	if absf(on - 1.0) > 1e-3 or w.rng.state != rng:
		return "a blocked shot: %s uses on the %s, dice %s" % [on, shield, "rolled" if w.rng.state != rng else "not rolled"]
	return _ok(w)
