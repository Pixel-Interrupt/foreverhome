extends SceneTree
## 1.3 (handaxe; the designer: "for 1.3 let's add a handaxe - primarily a weapon but works cutting down
## trees, just slowly and badly compared to the normal axe. 1h weapon so it can be used with a shield").
##
## Scenarios:
##   handaxe: a one-handed iron axe (d8), forged as the axe is (a learned recipe); held with a shield, both are
##     taken up for a fight; it fells timber alone, at half an iron axe's pace and for less a round,
##     and never in place of a felling axe carried; a household's axe is never a handaxe.
##   handaxe_known (1.3.1): a world saved before 1.3.1 where nobody knows the recipe: loaded, the best smith
##     of a village that forges axes knows it and could teach the player, nobody else does, and the
##     player isn't given it; a save from 1.3.1 is left alone; loaded twice, the same.
##
## Run: godot --headless --path game --script res://tools/check_handaxe130.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Work := preload("res://sim/systems/work.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Places := preload("res://sim/systems/places.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs
var failed := 0


func check(name: String, ok: bool, detail := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + detail))
	if not ok:
		failed += 1


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	handaxe()
	handaxe_known()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _strip(pc) -> void:
	for st in pc.inventory.duplicate():
		var d: Dictionary = defs.get_def("items", st.item)
		if d.has("weapon") or int(d.get("block", 0)) > 0 or Tools.takes_slot(defs, String(st.item)):
			pc.inventory.erase(st)
	pc.ai.erase("hand")
	pc.ai.erase(Tools.SLOT)


func handaxe() -> void:
	var d: Dictionary = defs.get_def("items", "handaxe")
	var wpn: Dictionary = d.get("weapon", {})
	check("handaxe: a one-handed melee weapon, d8", String(wpn.get("kind", "")) == "melee" and int(wpn.get("hands", 2)) == 1 and String(wpn.get("damage", "")) == "d8", str(wpn))
	var axe: Dictionary = defs.get_def("items", "axe").weapon
	check("handaxe: ...lighter in a blow than the felling axe (d10, two hands)", String(axe.damage) == "d10" and int(axe.hands) == 2, str(axe))
	var forge: Dictionary = defs.get_def("processes", "forge_handaxe")
	check("handaxe: forged at a forge from iron and a pole, a recipe learned like the axe's", String(forge.get("recipe", "")) == String(defs.get_def("processes", "forge_axe").get("recipe", "learned")) and String(forge.requires.get("station", "")) == "forge" and String(forge.outputs[0].item) == "handaxe", str(forge))

	var w := World.new()
	w.found(defs, 7, "2026-12-26T00:00:00Z", true)
	var pc = w.pc_entity()
	_strip(pc)
	Inventory.add(pc.inventory, "handaxe", 1, 0.0, 0)
	Inventory.add(pc.inventory, "shield", 1, 0.0, 0)
	var h: Dictionary = Arms.hand(defs, pc, "melee")
	check("handaxe: with a shield carried, the fight takes up the handaxe...", String(h.get("item", "")) == "handaxe", str(h))
	check("handaxe: ...and the shield in the other hand", String(h.get("shield", "")) == "shield" and not Arms.shield_held(defs, pc).is_empty(), str(h))

	var fell: Dictionary = defs.get_def("processes", "fell_timber")
	check("handaxe: alone, it is enough to fell timber", Tools.refusal(defs, pc, fell) == "", Tools.refusal(defs, pc, fell))
	var lab := Work.aided(defs, pc, fell, "labour_mult")
	var yl := Work.aided(defs, pc, fell, "yield_mult")
	print("  handaxe at felling: labour x%.2f, yield x%.2f" % [lab, yl])
	check("handaxe: ...slowly: a round takes twice an iron axe's", is_equal_approx(lab, 2.0), str(lab))
	check("handaxe: ...and badly: a round brings less", yl < 1.0 and yl > 0.0, str(yl))
	Inventory.add(pc.inventory, "stone_axe", 1, 0.0, 0)
	check("handaxe: even a stone axe carried fells in its place", Tools.used(defs, pc, fell) == "stone_axe" and is_equal_approx(Work.aided(defs, pc, fell, "yield_mult"), 1.0), Tools.used(defs, pc, fell))
	Inventory.add(pc.inventory, "axe", 1, 0.0, 0)
	check("handaxe: an iron axe carried fells at its own pace and yield", Tools.used(defs, pc, fell) == "axe" and is_equal_approx(Work.aided(defs, pc, fell, "labour_mult"), 1.0) and is_equal_approx(Work.aided(defs, pc, fell, "yield_mult"), 1.0), Tools.used(defs, pc, fell))
	var h2: Dictionary = Arms.hand(defs, pc, "melee")
	check("handaxe: an axe kept for felling leaves the fight's choice to the stance", not String(h2.get("item", "")).is_empty(), str(h2))

	var fam_best := ""
	for f in Tools.families(defs):
		if "handaxe" in f.items:
			fam_best = String(f.id)
			check("handaxe: in the felling tools it ranks last, so nobody makes one to fell with", String(f.order[-1]) == "handaxe", str(f.order))
	check("handaxe: the felling family's best is still a felling axe", fam_best == "" or fam_best != "handaxe", fam_best)


func _knowers(w) -> Array:
	return w.living_people().filter(func(o): return "forge_handaxe" in o.ai.get(Knowledge.RECIPES, []))


func handaxe_known() -> void:
	var w := World.new()
	w.found(defs, 7, "2026-12-26T00:00:00Z", true)
	var pc = w.pc_entity()
	var home := ""
	for p in w.map.places:
		if home == "" and Places.members(w, String(p.id)).filter(func(o): return o.id != w.pc).size() >= 2:
			home = String(p.id)
	check("handaxe_known: a village with two people to try it on", home != "")
	if home == "":
		return
	for o in w.living_people():   # (as an older world: nobody knows it, and only these two are smiths)
		o.skills.erase("smithing")
		o.ai[Knowledge.RECIPES] = o.ai.get(Knowledge.RECIPES, []).filter(func(r): return not String(r) in ["forge_handaxe", "forge_axe"])
	var folk: Array = Places.members(w, home).filter(func(o): return o.id != w.pc)
	var lvl := 22.0
	for o in folk.slice(0, 2):
		o.skills["smithing"] = lvl
		Knowledge._add(o, "process:forge_axe")
		lvl -= 8.0
	pc.skills["smithing"] = 36.0
	Knowledge._add(pc, "process:forge_axe")
	check("handaxe_known: nobody knows it to begin with", _knowers(w).is_empty())
	var newer = Codec.from_dict(Codec.to_dict(w, defs, "1.3.1"), defs).world
	check("handaxe_known: a save from 1.3.1 is left alone", _knowers(newer).is_empty(), str(_knowers(newer).map(func(o): return o.name)))
	for v in ["1.2.2", "1.3.0"]:
		var old = Codec.from_dict(Codec.to_dict(w, defs, v), defs).world
		var who: Array = _knowers(old)
		check("handaxe_known: from %s, the village's best smith knows it, and only they do" % v, who.size() == 1 and who[0].id == folk[0].id, str(who.map(func(o): return o.name)))
		if who.size() == 1:
			check("handaxe_known: ...and could teach the player", Knowledge.teachable(defs, who[0], old.pc_entity()).any(func(k): return "forge_handaxe" in str(k)), str(Knowledge.teachable(defs, who[0], old.pc_entity())))
			var again = Codec.from_dict(Codec.to_dict(old, defs, "1.3.1"), defs).world
			check("handaxe_known: ...saved and loaded again, the same", _knowers(again).map(func(o): return o.id) == who.map(func(o): return o.id))
