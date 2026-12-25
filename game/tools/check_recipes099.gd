extends SceneTree
## 0.99 (ruin_recipes; new_map_oak_teacher; the designer, the Oaksung longbow and Glaive unlearnable in
## their world: "Ruins hold recipes, and make sure new maps generated in Ylliel's world have a chance
## of containing an oaksinger teacher that knows them").
## tests/test_recipes099.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const GLAIVE := "process:sing_oaksung_glaive"
const LONGBOW := "process:sing_oaksung_longbow"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["a_ruin_holds_written_recipes", "a_recipe_nobody_knows_comes_up_oftener", "a_found_recipe_is_read_and_learned",
			"a_new_lands_oaksinging_teacher_may_know_the_glaive"]:
		if only.size() > 0 and not name in only:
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
	w._defs = defs
	return w


func _written(e) -> Array:
	return e.inventory.filter(func(s): return String(s.item) == "written_plan")


func a_ruin_holds_written_recipes() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var recipes := 0
	var buildings := 0
	for i in 60:
		var item := Plans.find(w, defs, pc)
		var key := Plans.found_key
		if item == "":
			return "a find came up empty"
		if key.begins_with(Knowledge.PROCESS):
			recipes += 1
			if Knowledge.is_default(defs, key) or Knowledge.knows(w, defs, pc, key):
				return "a recipe found was one already known: %s" % key
		elif key.begins_with(Knowledge.STRUCTURE):
			buildings += 1
	if recipes < 15 or buildings < 15:
		return "in 60 finds, %d recipes and %d building plans: both should come up often" % [recipes, buildings]
	return ""


func a_recipe_nobody_knows_comes_up_oftener() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var someone = null
	for o in w.living_people():
		if o != pc:
			someone = o
			break
	var rs: Array = someone.ai.get("recipes", []).duplicate()
	if not rs.has("sing_oaksung_longbow"):
		rs.append("sing_oaksung_longbow")   # someone alive knows the longbow; nobody the Glaive
		rs.sort()
	someone.ai["recipes"] = rs
	for o in w.living_people():
		if o != someone and o.ai.has("recipes"):
			o.ai["recipes"] = o.ai.recipes.filter(func(x): return x != "sing_oaksung_glaive" and x != "sing_oaksung_longbow")
	var glaive := 0
	var longbow := 0
	for i in 4000:
		var k := Plans._find_recipe(w, defs, pc)
		if k == GLAIVE:
			glaive += 1
		elif k == LONGBOW:
			longbow += 1
	if glaive == 0:
		return "the Glaive, known by nobody, never came up in 4000 finds"
	if glaive < longbow * 2:
		return "the Glaive (known by nobody) came up %d times, the longbow (known by someone) %d: the lost one should be likelier" % [glaive, longbow]
	return ""


func a_found_recipe_is_read_and_learned() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Inventory.add(pc.inventory, "written_plan", 1, 0.0, 0, Inventory.NO_EN, GLAIVE)
	w.ledger_change("written_plan", 1)
	var why := Commands.apply(w, defs, {"type": "read", "item": "written_plan", "plan": GLAIVE})
	if why != "":
		return "reading the written Glaive was refused: %s" % why
	if not Knowledge.knows(w, defs, pc, GLAIVE):
		return "read, and still not known"
	return "" if _written(pc).is_empty() else "the written recipe wasn't used up"


## A far land (Atlas.build's way: the summary's villages as wishes), every village a hunters' one:
## their heads teach Oaksinging, and about half are masters whose role holds the Glaive.
func a_new_lands_oaksinging_teacher_may_know_the_glaive() -> String:
	var wishes := []
	for i in 6:
		wishes.append({"name": "Huntholm %d" % i, "kind": "hunters", "folk": 3, "food": 1.0})
	var teachers := 0
	var masters := 0
	for sd in [21, 34, 55]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd, wishes)
		for p in src.meta.people:
			var lvl := int(p.get("skills", {}).get("oaksinging", 0))
			if lvl < 4:
				continue
			teachers += 1
			var keys: Array = Knowledge.role_keys(defs, p.get("skills", {}), p.get("plans", []))
			if not keys.has(LONGBOW):
				return "an Oaksinging teacher (level %d) doesn't know the longbow" % lvl
			if lvl >= 6:
				masters += 1
				if not keys.has(GLAIVE):
					return "a master (level %d) doesn't know the Glaive" % lvl
	print("  teachers %d, masters %d" % [teachers, masters])
	if teachers == 0:
		return "no Oaksinging teacher in three far lands of hunters"
	if masters == 0 or masters == teachers:
		return "%d masters of %d teachers: some should be, some not" % [masters, teachers]
	return ""
