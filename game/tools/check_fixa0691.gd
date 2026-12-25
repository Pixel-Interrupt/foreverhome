extends SceneTree
## 0.69.1's small fixes (branch fixa0691), the simulation's half, headless:
##  - a craft's toast says each grade's count when things come out mixed ("+1 fine staff, +1 good
##    staff"), not the best grade for all of them; one grade alone reads as before
##  - Trade.loads_after: each side's load if the table went through, the asker's the very sum the
##    trade refuses on, the other's what of the table lands in their pack
##  - Arena.preview: someone as their copy will be in a match (the stance's weapon taken up, the
##    armoury's pieces drawn and worn), the same as Arena.build makes them, the real person untouched
##  - blight's marks are dark brown, nothing red in them
## tests/test_fixa0691.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fixa0691.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Work := preload("res://sim/systems/work.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Needs := preload("res://sim/systems/needs.gd")
const MapFx := preload("res://view/map_fx.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-03T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["mixed_grades_each_counted", "one_grade_reads_as_before", "a_real_craft_records_the_mix",
			"loads_after_the_table", "arena_preview_is_the_copy", "blight_is_dark_brown"]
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


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	return w


func _give(w: World, stacks: Array, item: String, n: int, q := 0) -> void:
	Inventory.add(stacks, item, n, 0.0, q)
	w.ledger_change(item, n)


func _build(w: World, type: String) -> Dictionary:
	var home: Rect2i = Places.area(w, "homestead")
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


func _villager(w: World):
	for e in Places.members(w, "homestead"):
		if e.id != w.pc and e.alive and e.kind == "person":
			return e
	return null


# --- craft toasts ---------------------------------------------------------------------------

func mixed_grades_each_counted() -> String:
	var data := Work.made_data("make_staff", {"staff": 2}, {"staff": 2}, "", {"staff": [0, 1, 1]})
	var bits := Array(Quality.made_bits(defs, data))
	if bits != ["+1 fine staff", "+1 good staff"]:
		return "two staves, one fine and one good: %s" % [bits]
	data = Work.made_data("make_staff", {"staff": 3}, {"staff": 2}, "poles", {"staff": [2, 0, 1]})
	bits = Array(Quality.made_bits(defs, data))
	if bits != ["+1 fine staff", "+2 staves", "1 pole saved"]:
		return "one fine and two plain, a pole saved: %s" % [bits]
	return ""


func one_grade_reads_as_before() -> String:
	var bits := Array(Quality.made_bits(defs, Work.made_data("make_staff", {"staff": 2}, {"staff": 2}, "")))
	if bits != ["+2 fine staves"]:
		return "two fine staves: %s" % [bits]
	if Work.made_data("x", {"staff": 1}, {}, "").has("qn"):
		return "no mix, no qn"
	return ""


func a_real_craft_records_the_mix() -> String:
	# Quality.add_made with a skilled maker, again and again: whenever a round's things come out in
	# more than one grade, the mix says how many of each, and they add up to what was made
	var w := _world()
	var e = _villager(w)
	e.skills["crafting"] = 14.0
	var d := {"kind": "craft", "skill": "crafting"}
	var mixed := 0
	for i in 60:
		var mix := {}
		var stacks := []
		var best := Quality.add_made(w, defs, e, d, stacks, "spear", 3, mix)
		var by := [0, 0, 0]
		for st in stacks:
			by[int(st.get("q", 0))] += int(st.qty)
		var kinds := by.count(0)
		if kinds < 2:
			mixed += 1
			if not mix.has("spear") or mix.spear != by:
				return "a mixed round's count %s against what was made %s" % [mix.get("spear"), by]
		elif mix.has("spear"):
			return "one grade only, yet a mix: %s" % [mix]
		if best != (2 if by[2] > 0 else (1 if by[1] > 0 else 0)):
			return "the best grade %d for %s" % [best, by]
	if mixed == 0:
		return "no round came out mixed in 60 (skill 14)"
	return ""


# --- trade loads ----------------------------------------------------------------------------

func loads_after_the_table() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e = _villager(w)
	e.pos = pc.pos + Vector2i(1, 0)
	var la := Trade.loads_after(w, defs, pc, e, {}, {})
	if absf(float(la.you[0]) - Inventory.weight(defs, pc.inventory)) > 0.001 or absf(float(la.them[0]) - Inventory.weight(defs, e.inventory)) > 0.001:
		return "an empty table: as they are (%s)" % [la]
	if absf(float(la.you[1]) - Inventory.carry_limit(defs, pc)) > 0.001:
		return "your limit"
	# they hand you stones, more than you can carry: your load past your limit, theirs lighter
	var heavy := "stone"
	var n := int(ceil(Inventory.carry_limit(defs, pc) / float(defs.get_def("items", heavy).weight))) + 3
	_give(w, e.inventory, heavy, n)
	var take := {heavy: n}
	la = Trade.loads_after(w, defs, pc, e, {}, take)
	var mine := Inventory.weight(defs, pc.inventory) + n * float(defs.get_def("items", heavy).weight)
	if absf(float(la.you[0]) - mine) > 0.001 or float(la.you[0]) <= float(la.you[1]):
		return "you over (%s, want %.1f)" % [la.you, mine]
	if absf(float(la.them[0]) - Inventory.weight(defs, e.inventory) + n * float(defs.get_def("items", heavy).weight)) > 0.001:
		return "theirs lighter by the stones (%s)" % [la.them]
	# what you give lands in their pack away from home, so it weighs on them
	var light := "poles"
	_give(w, pc.inventory, light, 2)
	e.pos = Vector2i(2, 2)
	la = Trade.loads_after(w, defs, pc, e, {light: 2}, {})
	if absf(float(la.them[0]) - (Inventory.weight(defs, e.inventory) + 2.0 * float(defs.get_def("items", light).weight))) > 0.001:
		return "what you give lands in their pack, away from home (%s)" % [la.them]
	return ""


# --- the Arena's preview ----------------------------------------------------------------------

func arena_preview_is_the_copy() -> String:
	var w := _world()
	var e = _villager(w)
	for st in e.inventory.duplicate():
		if defs.get_def("items", String(st.item)).has("weapon"):
			Inventory.take(e.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))
	_give(w, e.inventory, "club", 1)
	_give(w, e.inventory, "sling", 1)
	e.ai["hand"] = {"melee": ["club", 0], "ranged": ["sling", 0]}
	e.stance = {"intent": "defensive", "method": "melee"}
	var armoury := _build(w, "armoury")
	if armoury.is_empty():
		return "no room for an armoury"
	_give(w, armoury.storage, "iron_cap", 1)
	var before := JSON.stringify(e.to_dict())
	for want in [{"intent": "aggressive", "method": "ranged"}, {"intent": "protect", "method": "melee"}]:
		# what the setup draws for them (ArenaView.draws_of: the side in order, the player first)
		var drawn: Array = Arena.draws_for(w, defs, [w.pc_entity(), e], {e.id: want}, {w.pc: [], e.id: [["iron_cap", 0]]}).get(e.id, [])
		var kit = Arena.preview(defs, e, want, drawn, false)
		var a = Arena.build(w, defs, {"ground": "field", "foe": "band", "side": [w.pc, e.id], "bout": 1, "stances": {e.id: want}, "draws": {w.pc: [], e.id: [["iron_cap", 0]]}})
		var c = null
		for id in a.arena.sides.you:
			if int(a.arena.real.get(int(id), -1)) == e.id:
				c = a.entities[int(id)]
		if c == null:
			return "no copy"
		for kind in ["melee", "ranged"]:
			if String(Arms.hand(defs, kit, kind).get("item", "")) != String(Arms.hand(defs, c, kind).get("item", "")):
				return "%s: %s in hand on the sheet, %s in the match" % [kind, Arms.hand(defs, kit, kind).get("item"), Arms.hand(defs, c, kind).get("item")]
		if String(kit.stance.method) != String(want.method) or String(c.stance.method) != String(want.method):
			return "the stance's method"
		if Needs.worn(defs, kit) != Needs.worn(defs, c):
			return "worn: %s on the sheet, %s in the match (caps carried %d / %d; ai %s / %s)" % [Needs.worn(defs, kit), Needs.worn(defs, c), Inventory.count(kit.inventory, "iron_cap"), Inventory.count(c.inventory, "iron_cap"), kit.ai.keys(), c.ai.keys()]
		if not Needs.worn(defs, kit).values().has("iron_cap"):
			return "the drawn cap worn (%s)" % [Needs.worn(defs, kit)]
	if JSON.stringify(e.to_dict()) != before:
		return "the real person changed"
	return ""


# --- blight ---------------------------------------------------------------------------------

func blight_is_dark_brown() -> String:
	for c in [MapFx.BLIGHT_DARK, MapFx.BLIGHT_RUST, MapFx.BLIGHT_WILT]:
		var col: Color = c
		if col.r > 0.5 or col.r - col.g > 0.15 or col.g < col.b or col.get_luminance() > 0.4:
			return "%s is not a dark brown" % col.to_html(false)
	return ""
