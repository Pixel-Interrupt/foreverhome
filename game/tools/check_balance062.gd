extends SceneTree
## 0.62: items by what goes in (CLAUDE.md "0.62: items by what goes in"). Every item a person
## wears, fights with or works with is costed from the data: its making walked back through
## data/processes to raw materials, each raw at its gathering time (RAW for the ones no single
## gathering makes: wool, flax, hide), so one figure, hours, compares them all. The table prints
## that cost beside what the item gives, and the balance rules below hold the data to it, so a
## later change to a recipe or a stat that breaks them fails here.
## tests/test_balance062.py runs it. Prints the table, PASS/FAIL per rule, then "ALL PASS" or
## "FAILED n".
##   godot --headless --path game --script res://tools/check_balance062.gd -- [--only rule] [--quiet]

const Defs := preload("res://sim/defs/defs.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Args := preload("res://tools/args.gd")

## Raw materials with no one gathering round to read their time from, in hours a unit:
## [hours, why].
const RAW := {
	"wool": [2.0, "a sheep gives 3 a year: an hour's shearing, a winter's hay and care (~6 h a sheep-year)"],
	"flax": [0.5, "a field of 4 seed gives 24: ~11 h of clearing, sowing, tending and pulling"],
	"hide": [3.0, "a hunted deer, wolf or boar, or a slaughtered beast (shared with its meat); else 4 rabbit pelts"],
	"rabbit_pelt": [0.75, "a snared or hunted rabbit's (1.1: the fur hood and pelt cloak): a quarter of a hide, as four stitch into one"],
}

## Raw materials that are hard to come by, and why (the table's scarcity column).
const SCARCE := {
	"iron_ore": "ore at a few outcrops",
	"hide": "hunted",
	"wool": "sheep",
	"flax": "a flax field",
	"rabbit_pelt": "hunted",
}

## Process kinds and keys that make nothing a person carries away (fields, animals, ruins, drill).
const NOT_MAKING := ["plants", "animal_work", "searches", "drill", "crop_work", "buries", "tends_planting"]

const EPS := 0.01

var defs: Defs
var memo := {}
var tool_items := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	_find_tools()
	if not args.has("quiet"):
		_table()
	var names := ["every_item_is_costed", "no_dearer_piece_is_worse_in_its_slot", "the_dearest_piece_in_a_slot_is_its_warmest",
			"the_jerkin_earns_its_cost", "woven_cloth_is_warmer_than_hide", "two_hands_hit_harder",
			"damage_rises_with_cost", "no_dearer_weapon_is_worse_at_everything", "worth_at_least_what_goes_in",
			"the_ceilings_hold"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var why: String = call(name)
		if why == "":
			print("PASS %s" % name)
		else:
			print("FAIL %s: %s" % [name, why])
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- what an item is for --------------------------------------------------------------------

## Items any process needs or goes better with (a tool's role), and the knife's dressing:
## {item: {job: true}}, the job a process id or "dressing".
func _find_tools() -> void:
	for pid in defs.ids("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = p.get("requires", {})
		if req.has("tool"):
			_tool_job(String(req.tool), pid)
		for k in req.get("tool_any", {}):
			_tool_job(String(k), pid)
		for k in p.get("tools", {}):
			_tool_job(String(k), pid)
		if p.has("aided_by"):
			_tool_job(String(p.aided_by.item), pid)
	for id in defs.ids("items"):
		if defs.get_def("items", id).has("dressing"):
			_tool_job(id, "dressing")


func _tool_job(item: String, job: String) -> void:
	if not tool_items.has(item):
		tool_items[item] = {}
	tool_items[item][job] = true


## Items a person wears, fights with or works with: clothing in a slot, weapons, shields,
## caster blanks (an imbued one is its blank), lights, carts and tools.
func gear() -> Array:
	var out := []
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if d.has("caster") and d.caster.has("blank"):
			continue
		if d.has("slot") or d.has("weapon") or int(d.get("block", 0)) > 0 or d.has("caster") or d.has("light") \
				or d.has("carry_mult") or tool_items.has(id):
			out.append(id)
	return out


func clothing(slot := "") -> Array:
	return gear().filter(func(id): return defs.get_def("items", id).has("slot") and (slot == "" or String(defs.get_def("items", id).slot) == slot))


func slots() -> Array:
	var out := []
	for id in clothing():
		var s := String(defs.get_def("items", id).slot)
		if not s in out:
			out.append(s)
	return out


func weapons(kind := "") -> Array:
	return gear().filter(func(id): return defs.get_def("items", id).has("weapon") and (kind == "" or String(defs.get_def("items", id).weapon.kind) == kind))


## A weapon whose only role is the fight: no tool, caster or light.
func fighting_only(id: String) -> bool:
	var d: Dictionary = defs.get_def("items", id)
	return d.has("weapon") and not tool_items.has(id) and not d.has("caster") and not d.has("light")


## What else a weapon is for: "tool:<job>" for each job it does (1.3: by job, so a steel knife
## that dresses game is not weighed as a handaxe that fells timber), "caster", "light".
func roles(id: String) -> Array:
	var d: Dictionary = defs.get_def("items", id)
	var out := []
	for job in tool_items.get(id, {}):
		out.append("tool:" + String(job))
	if d.has("caster"):
		out.append("caster")
	if d.has("light"):
		out.append("light")
	return out


## 0.25 -> "0.25", 2.0 -> "2", 0.6667 -> "0.67".
func _num(v: float) -> String:
	return str(snappedf(v, 0.01))


func warmth(id: String) -> float:
	return Needs._warmth(defs, id)


func prop(id: String, p: String) -> float:
	return float(defs.get_def("items", id).get("properties", {}).get(p, 0.0))


## 0.68: the coin a pouch holds (`pouch` on the item), 0 for anything else; 0.92: the potions a
## belt holds (`belt`), its worth in its slot likewise.
func holds(id: String) -> int:
	var d: Dictionary = defs.get_def("items", id)
	return int(d.get("pouch", 0)) + int(d.get("belt", 0))


func armour(id: String) -> int:
	return int(defs.get_def("items", id).get("armour", 0))


## 1.2 (steel): with the weapon's `bonus`, the damage a blow does on average (a steel axe's edge is a
## point over an iron one's, the same dice).
func dmg(id: String) -> float:
	var w: Dictionary = defs.get_def("items", id).weapon
	return Arms.avg(String(w.damage)) + float(w.get("bonus", 0))


# --- cost -------------------------------------------------------------------------------------

## What one of `item` costs: {h (hours, raw at gathering time), labour (hours of making), raw
## {item: qty}, needs {skill level, station, taught, lore, tool: true}, scarce {raw: why},
## how (the process)}. {} when nothing makes it.
func cost(item: String) -> Dictionary:
	if memo.has(item):
		return memo[item]
	memo[item] = {}   # a cycle reads as not made
	var best := {}
	if RAW.has(item):
		best = {"h": float(RAW[item][0]), "labour": 0.0, "raw": {item: 1.0}, "needs": {}, "scarce": {}, "how": "raw"}
		if SCARCE.has(item):
			best.scarce[item] = SCARCE[item]
	else:
		var d: Dictionary = defs.get_def("items", item)
		if d.has("caster") and d.caster.has("blank"):   # an imbued focus is its blank, imbued at a spell's needs
			best = cost(String(d.caster.blank))
		for pid in defs.ids("processes"):
			var c := _by_process(pid, item)
			if c.is_empty():
				continue
			if best.is_empty() or float(c.h) < float(best.h):
				best = c
	memo[item] = best
	return best


func _by_process(pid: String, item: String) -> Dictionary:
	var p: Dictionary = defs.get_def("processes", pid)
	if not p.outputs.any(func(o): return String(o.item) == item):
		return {}
	for k in NOT_MAKING:
		if p.has(k):
			return {}
	if String(p.kind) in ["clear", "take"]:
		return {}
	var req: Dictionary = p.get("requires", {})
	# a gathering needing a tool is counted only where nothing else gathers it (felling vs cutting poles)
	if String(p.kind) == "gather" and req.has("tool_any") and _gathered_without_tool(item):
		return {}
	var out_qty := 0.0
	for o in p.outputs:
		out_qty += float(o.qty)
	var labour := float(p.labour_minutes) / 60.0
	if req.has("tool_any"):
		var m := INF
		for k in req.tool_any:
			m = minf(m, float(req.tool_any[k]))
		labour *= m
	var c := {"h": labour, "labour": labour, "raw": {}, "needs": {}, "scarce": {}, "how": pid}
	if String(p.kind) == "gather":
		c.raw[item] = out_qty
	for i in p.inputs:
		var ic := cost(String(i.item))
		if ic.is_empty():
			return {}
		var q := float(i.qty)
		c.h += float(ic.h) * q
		c.labour += float(ic.labour) * q
		for r in ic.raw:
			c.raw[r] = float(c.raw.get(r, 0.0)) + float(ic.raw[r]) * q
		c.needs.merge(ic.needs)
		c.scarce.merge(ic.scarce)
	var skill := String(p.get("skill", ""))
	if int(req.get("skill_level", 0)) > 0:
		var key := "%s %d" % [skill, int(req.skill_level)]
		c.needs[key] = true
	if req.has("station"):
		c.needs[String(req.station)] = true
	if req.get("taught", false):
		c.needs["%s taught" % skill] = true
	if req.has("lore"):
		c.needs["lore " + String(req.lore)] = true
	if req.has("tool"):
		c.needs[String(req.tool)] = true
	if req.has("tool_any"):
		c.needs["/".join(req.tool_any.keys())] = true
	if String(p.kind) == "gather" and SCARCE.has(item):
		c.scarce[item] = SCARCE[item]
	# per unit made
	c.h /= out_qty
	c.labour /= out_qty
	for r in c.raw:
		c.raw[r] = float(c.raw[r]) / out_qty
	return c


func _gathered_without_tool(item: String) -> bool:
	for pid in defs.ids("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		if String(p.kind) == "gather" and not p.get("requires", {}).has("tool_any") and p.outputs.any(func(o): return String(o.item) == item):
			return true
	return false


func h(id: String) -> float:
	var c := cost(id)
	return INF if c.is_empty() else float(c.h)


# --- the table --------------------------------------------------------------------------------

func _table() -> void:
	print("RAW hours a unit: %s" % ", ".join(RAW.keys().map(func(k): return "%s %.1f (%s)" % [k, RAW[k][0], RAW[k][1]])))
	for r in ["poles", "thatch", "stone", "firewood", "iron_ore", "charcoal", "iron", "yarn", "wool_cloth", "linen_thread", "linen"]:
		print("  %s %.2f h" % [r, h(r)])
	print("CLOTHING  item | slot | cost h | of which making | raw | needs | scarce | insulation | rain | warmth | armour | kg | worth")
	for slot in slots():
		var ids := clothing(slot)
		ids.sort_custom(func(a, b): return h(a) < h(b))
		for id in ids:
			_row(id, "%s | %.0f | %.0f | %.1f | %d | %.1f" % [slot, prop(id, "insulation"), prop(id, "weatherproofing"), warmth(id), armour(id), float(defs.get_def("items", id).weight)])
	print("WEAPONS  item | kind | cost h | of which making | raw | needs | scarce | dice | avg | reach | hands | traits | kg | worth")
	for kind in ["melee", "ranged"]:
		var ids := weapons(kind)
		ids.sort_custom(func(a, b): return h(a) < h(b))
		for id in ids:
			var w: Dictionary = defs.get_def("items", id).weapon
			var role := "" if fighting_only(id) else (" (caster)" if defs.get_def("items", id).has("caster") else (" (light)" if defs.get_def("items", id).has("light") else " (tool)"))
			_row(id, "%s%s | %s | %.1f | %d | %d | %s | %.1f" % [kind, role, String(w.damage), dmg(id), int(w.get("range", 1)), Arms.hands(w), ",".join(w.get("traits", [])), float(defs.get_def("items", id).weight)])
	print("OTHER GEAR  item | what | cost h | of which making | raw | needs | scarce | gives | kg | worth")
	for id in gear():
		var d: Dictionary = defs.get_def("items", id)
		if d.has("slot") or d.has("weapon"):
			continue
		var gives := ""
		if int(d.get("block", 0)) > 0:
			gives = "shield, block %d" % int(d.block)
		elif d.has("caster"):
			gives = "caster x%.2f, breaks %.2f, %d hand(s)" % [float(d.caster.mult), float(d.caster.breaks), int(d.caster.get("hands", 1))]
		elif d.has("light"):
			gives = "light %d tiles, %d h" % [int(d.light.radius), int(d.light.hours)]
		elif d.has("carry_mult"):
			gives = "carry x%d" % int(d.carry_mult)
		else:
			gives = "tool: " + _tool_words(id)
		_row(id, "%s | %.1f" % [gives, float(d.weight)], true)


func _row(id: String, values: String, other := false) -> void:
	var c := cost(id)
	if c.is_empty():
		print("  %s | %s | not made" % [id, values])
		return
	var raw := PackedStringArray()
	var keys: Array = c.raw.keys()
	keys.sort()
	for r in keys:
		raw.append("%s %s" % [r, _num(float(c.raw[r]))])
	var needs: Array = c.needs.keys()
	needs.sort()
	var scarce: Array = c.scarce.keys()
	scarce.sort()
	if other:
		var bits := values.split(" | ")
		print("  %s | %s | %.1f | %.1f | %s | %s | %s | %s | %.1f" % [id, bits[0], float(c.h), float(c.labour), ", ".join(raw), ", ".join(needs), ", ".join(scarce), bits[1], Trade.base_worth(defs, id)])
		return
	var head := values.split(" | ")
	var kind: String = head[0]
	head.remove_at(0)
	print("  %s | %s | %.1f | %.1f | %s | %s | %s | %s | %.1f" % [id, kind, float(c.h), float(c.labour), ", ".join(raw), ", ".join(needs), ", ".join(scarce), " | ".join(head), Trade.base_worth(defs, id)])


func _tool_words(id: String) -> String:
	var bits := PackedStringArray()
	for pid in defs.ids("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = p.get("requires", {})
		if String(req.get("tool", "")) == id:
			bits.append("%s needs it" % pid)
		if req.get("tool_any", {}).has(id):
			bits.append("%s x%s" % [pid, _num(float(req.tool_any[id]))])
		if p.get("tools", {}).has(id):
			bits.append("%s x%s" % [pid, _num(float(p.tools[id]))])
		if p.has("aided_by") and String(p.aided_by.item) == id:
			bits.append("%s aided" % pid)
	return ", ".join(bits)


# --- the rules --------------------------------------------------------------------------------

## Everything worn, fought with or worked with has a making the data can walk back to raw.
func every_item_is_costed() -> String:
	var bad := gear().filter(func(id): return cost(id).is_empty())
	return "" if bad.is_empty() else "no making found for %s" % ", ".join(bad)


## Within a slot, a piece that costs more is better at something clothes are for: warmer,
## keeping the rain off, or armour. (Lightness is no reason to pay three times as much.)
## 0.95: a sung work (Oaksinging: its making has `sung`) is priced in a taught art, rest and the
## land's strain, not hours of gathering: a second ladder, for those with no iron. It is held to the
## rules against the other sung works only (and every other rule as any piece).
var _sung := {}
func sung(id: String) -> bool:
	if _sung.is_empty():
		_sung["-"] = false
		for pid in defs.ids("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.has("sung"):
				for o in d.get("outputs", []):
					_sung[String(o.item)] = true
	return bool(_sung.get(id, false))


## 1.5 (hide_leather_hands_feet; the designer, 2026-12-27: "That balance looks good for 1.5"): on the feet and
## hands hide is the warmest though it is cheap, and heavy; leather is dry and tough, felt and wool light.
const HIDE_SLOTS := ["feet", "hands"]

func no_dearer_piece_is_worse_in_its_slot() -> String:
	var bad := PackedStringArray()
	for slot in slots():
		var ids := clothing(slot)
		for a in ids:
			for b in ids:
				if h(b) <= h(a) * (1.0 + EPS) or sung(a) != sung(b):
					continue
				if warmth(b) > warmth(a) + EPS or prop(b, "weatherproofing") > prop(a, "weatherproofing") + EPS or armour(b) > armour(a):
					continue
				if holds(b) > holds(a):
					continue   # 0.68: a pouch's worth in its slot is the coin it holds
				if slot in HIDE_SLOTS and float(defs.get_def("items", b).weight) < float(defs.get_def("items", a).weight) - EPS:
					continue   # 1.5: felt and wool are the light choice there
				if Dyes.is_dyed(defs, b):
					continue   # 1.3 (dyes): a dyed piece's worth beyond the plain one is its colour (esteem), not its slot; 1.6: nor beyond the same one in another colour
				bad.append("%s (%.0f h, warmth %.1f, armour %d, holds %d) is no better than %s (%.0f h, warmth %.1f, armour %d, holds %d)" % [b, h(b), warmth(b), armour(b), holds(b), a, h(a), warmth(a), armour(a), holds(a)])
	return "; ".join(bad)


## The dearest piece in each slot is also its warmest: the top of a slot earns its cost.
## 1.1 changed it (hf_pelts: a fur hood beside the iron cap): a slot whose dearest piece is armour
## (it turns more of a blow than any other piece there, and has no warmth to speak of: iron is cold)
## earns its cost that way; a cheaper warm piece beside it is the other choice for that slot, not a
## better one. Every other slot is held to warmth as before.
func the_dearest_piece_in_a_slot_is_its_warmest() -> String:
	var bad := PackedStringArray()
	for slot in slots():
		var ids := clothing(slot)
		if ids.size() < 2 or slot in HIDE_SLOTS:
			continue
		ids.sort_custom(func(a, b): return h(a) > h(b))
		var armoured := armour(ids[0]) > 0 and warmth(ids[0]) <= EPS and ids.all(func(o): return o == ids[0] or armour(o) < armour(ids[0]))
		for other in ids:
			if armoured:
				continue
			if warmth(other) > warmth(ids[0]) + EPS:
				bad.append("%s's dearest is %s (warmth %.1f) but %s is warmer (%.1f)" % [slot, ids[0], warmth(ids[0]), other, warmth(other)])
	return "; ".join(bad)


## (playtest: "quilted jerkins seem a bit pointless, they have 1 armour but so do hide cloaks and
## hide cloaks have two more warmth than something that has both wool and linen in it?") The
## jerkin, of linen, wool cloth and raw wool, is the warmest and best-armoured thing on the body,
## warmer than a hide cloak and turning more of a blow.
## 0.88 changed it (playtest: "Should a quilted jerkin have both more armour and more warmth than a
## leather jerkin? ... it makes leather kind of pointless"): the quilted jerkin is the warmest thing
## on the body and still turns a point; leather and studded leather turn more and are colder.
func the_jerkin_earns_its_cost() -> String:
	var j := "quilted_jerkin"
	for id in clothing("body"):
		if id.ends_with(j) and Dyes.is_dyed(defs, id):
			continue   # 1.6 (dye_the_garment): the jerkin itself, dyed
		if id != j and warmth(id) >= warmth(j):
			return "%s (warmth %.1f) is no warmer than %s (%.1f)" % [j, warmth(j), id, warmth(id)]
	if warmth(j) <= warmth("hide_cloak"):
		return "a hide cloak (%.1f) is as warm as the jerkin (%.1f)" % [warmth("hide_cloak"), warmth(j)]
	if armour(j) < 1:
		return "the jerkin still turns a point (%d)" % armour(j)
	for pair in [["leather_jerkin", j], ["studded_jerkin", "leather_jerkin"]]:
		if defs.has("items", pair[0]) and (armour(pair[0]) <= armour(pair[1]) or warmth(pair[0]) >= warmth(pair[1])):
			return "%s should turn more and be colder than %s (%d/%.1f against %d/%.1f)" % [pair[0], pair[1], armour(pair[0]), warmth(pair[0]), armour(pair[1]), warmth(pair[1])]
	print("  the jerkin: %.0f h for warmth %.1f, armour %d; a wool tunic %.0f h for %.1f; a hide cloak %.0f h for %.1f, armour %d" % [h(j), warmth(j), armour(j), h("wool_tunic"), warmth("wool_tunic"), h("hide_cloak"), warmth("hide_cloak"), armour("hide_cloak")])
	return ""


## Six wool, a loom and eighteen hours make a cloak warmer than two hides and four hours do; the
## hide cloak keeps its armour, so each has its place.
func woven_cloth_is_warmer_than_hide() -> String:
	if warmth("wool_cloak") <= warmth("hide_cloak"):
		return "a wool cloak (%.0f h, %.1f) is no warmer than a hide cloak (%.0f h, %.1f)" % [h("wool_cloak"), warmth("wool_cloak"), h("hide_cloak"), warmth("hide_cloak")]
	if armour("hide_cloak") <= armour("wool_cloak"):
		return "the hide cloak has lost its armour"
	return ""


## Both hands buy a harder blow: a two-handed fighting weapon averages more than every
## one-handed one of its kind that costs no more (a shield goes with the one hand).
func two_hands_hit_harder() -> String:
	var bad := PackedStringArray()
	for kind in ["melee", "ranged"]:
		for b in weapons(kind):
			if not fighting_only(b) or Arms.hands(defs.get_def("items", b).weapon) < 2:
				continue
			for a in weapons(kind):
				if Arms.hands(defs.get_def("items", a).weapon) != 1 or h(a) > h(b) * (1.0 + EPS):
					continue
				if dmg(b) <= dmg(a):
					bad.append("%s (two hands, %.0f h, %.1f) hits no harder than %s (one hand, %.0f h, %.1f)" % [b, h(b), dmg(b), a, h(a), dmg(a)])
	return "; ".join(bad)


## Within a kind, a weapon that is only for fighting hits at least as hard on average as every
## cheaper one (the knife and the axe are tools, the staff a caster, the torch a light).
func damage_rises_with_cost() -> String:
	var bad := PackedStringArray()
	for kind in ["melee", "ranged"]:
		var ids := weapons(kind).filter(fighting_only)
		ids.sort_custom(func(a, b): return h(a) < h(b))
		var line := PackedStringArray()
		for i in ids.size():
			line.append("%s %.0f h %.1f" % [ids[i], h(ids[i]), dmg(ids[i])])
			for j in i:
				if dmg(ids[i]) + EPS < dmg(ids[j]) and h(ids[i]) > h(ids[j]) * (1.0 + EPS) and sung(ids[i]) == sung(ids[j]):
					bad.append("%s (%.0f h) hits less (%.1f) than %s (%.0f h, %.1f)" % [ids[i], h(ids[i]), dmg(ids[i]), ids[j], h(ids[j]), dmg(ids[j])])
		print("  %s by cost: %s" % [kind, ", ".join(line)])
	return "; ".join(bad)


## A weapon that costs more than another of its kind is better at something: harder, further,
## one hand, a trait the other lacks, or another use (a tool, a caster, a light).
func no_dearer_weapon_is_worse_at_everything() -> String:
	var bad := PackedStringArray()
	for kind in ["melee", "ranged"]:
		var ids := weapons(kind)
		for a in ids:
			for b in ids:
				if h(b) <= h(a) * (1.0 + EPS) or sung(a) != sung(b):
					continue
				var wa: Dictionary = defs.get_def("items", a).weapon
				var wb: Dictionary = defs.get_def("items", b).weapon
				if dmg(b) > dmg(a) + EPS or int(wb.get("range", 1)) > int(wa.get("range", 1)) or Arms.hands(wb) < Arms.hands(wa):
					continue
				if wb.get("traits", []).any(func(t): return not t in wa.get("traits", [])):
					continue
				if roles(b).any(func(r): return not r in roles(a)):
					continue
				bad.append("%s (%.0f h) is no better than %s (%.0f h)" % [b, h(b), a, h(a)])
	return "; ".join(bad)


## (0.54's rule, "each step is worth at least its inputs", for all gear) An item's plentiful
## worth in trade is at least what goes into it.
func worth_at_least_what_goes_in() -> String:
	var bad := PackedStringArray()
	for id in gear():
		var c := cost(id)
		if c.is_empty() or String(c.how) == "raw" or not defs.has("processes", String(c.how)):
			continue
		var p: Dictionary = defs.get_def("processes", String(c.how))
		var made := 0.0
		for o in p.outputs:
			made += Trade.base_worth(defs, String(o.item)) * float(o.qty)
		var ins := 0.0
		for i in p.inputs:
			ins += Trade.base_worth(defs, String(i.item)) * float(i.qty)
		if made + EPS < ins:
			bad.append("%s worth %.1f from %.1f of inputs" % [id, made, ins])
	return "; ".join(bad)


## Armour stays within Needs.ARMOUR_MAX (reached only by pieces in more than one place and a shield); what the
## land gives (peasant clothes and a reed cape) still dresses someone to person.winter_insulation,
## the mark villagers make clothes to; the best of everything stays near 0.57's 24.
func the_ceilings_hold() -> String:
	var most := 0
	var best_warm := 0.0
	var line := PackedStringArray()
	for slot in slots():
		var a := 0
		var wbest := ""
		for id in clothing(slot):
			a = maxi(a, armour(id))
			if wbest == "" or prop(id, "insulation") > prop(wbest, "insulation"):
				wbest = id
		if a >= Needs.ARMOUR_MAX:
			return "one piece in %s gives the whole armour cap (%d)" % [slot, a]
		most += a
		best_warm += prop(wbest, "insulation")
		line.append("%s %s %.0f" % [slot, wbest, prop(wbest, "insulation")])
	var shield := 0   # (0.63: the cap is 5, reached with the shield in the other hand)
	for id in defs.listed("items"):
		shield = maxi(shield, int(defs.get_def("items", id).get("block", 0)))
	if most + shield < Needs.ARMOUR_MAX:
		return "the armour cap (%d) can't be reached: %d at most with a shield" % [Needs.ARMOUR_MAX, most + shield]
	var land := prop("peasant_clothes", "insulation") + prop("reed_cape", "insulation")
	var target := float(defs.config.person.winter_insulation)
	if land < target:
		return "peasant clothes and a reed cape (%.0f) fall short of winter_insulation %.0f" % [land, target]
	if best_warm > 28.0 or best_warm < 22.0:   # (1.5: two more, hide on the feet and hands)
		return "the best of everything is %.0f insulation (keep it near 26)" % best_warm
	print("  armour at most %d of the cap %d; the land's clothes %.0f (winter_insulation %.0f); the best of everything %.0f (%s)" % [most, Needs.ARMOUR_MAX, land, target, best_warm, ", ".join(line)])
	return ""
