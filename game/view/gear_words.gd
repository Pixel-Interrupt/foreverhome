extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.61 (playtest: "some sort of indicator of the stats of something when I'm crafting it. At the
## moment I've got lined cloaks, wool cloaks, wool coats, and I have no idea what's good and what's
## just chewing through mats"): what a piece of gear is, in a few words, and how it stands against
## what you have on now. The Craft rows show it under their title (`Sheet.next_gist`), the row's
## held card and the item's own card say the same. Reads Needs.worn / worn_grades (what is worn in
## each slot) and Arms.hand (what is in hand), so a later way of choosing what to wear is followed.
##
## `of(defs, e, item)` -> {"stats": "cloak · warmth 12 · rainproof", "vs": "+ warmer than your hide
## cloak (10)", "tone": "up" | "down" | "mixed" | "same" | ""}. Empty stats: not gear.

const Needs := preload("res://sim/systems/needs.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Finery := preload("res://sim/systems/finery.gd")   # 1.5 (fine_clothes_social)

const SLOT_WORDS := {"body": "body", "cloak": "cloak", "head": "head", "feet": "feet", "hands": "hands"}


static func of(defs, e, item: String) -> Dictionary:
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty():
		return {"stats": "", "vs": "", "tone": ""}
	var props: Dictionary = d.get("properties", {})
	var slot := String(d.get("slot", ""))
	if slot != "" or float(props.get("insulation", 0.0)) > 0.0 or int(d.get("armour", 0)) > 0:
		return _clothing(defs, e, item, d, slot)
	if d.has("weapon"):
		return _weapon(defs, e, item, d)
	if d.has("light"):
		var lt: Dictionary = d.light
		return {"stats": "light · %d tiles · %s" % [int(lt.get("radius", 0)), _hours(float(lt.get("hours", 0.0)))], "vs": "", "tone": ""}
	var jobs := _tool_jobs(defs, item)
	if not jobs.is_empty():
		return {"stats": "tool · " + ", ".join(PackedStringArray(jobs.slice(0, 2))) + (" +%d more" % (jobs.size() - 2) if jobs.size() > 2 else ""),
				"vs": "you have one" if e != null and _carries(e, item) else "", "tone": "same" if e != null and _carries(e, item) else ""}
	return {"stats": "", "vs": "", "tone": ""}


## One line: "cloak · warmth 12 · rainproof · + warmer than your hide cloak (10)".
static func line(defs, e, item: String) -> String:
	var g := of(defs, e, item)
	if String(g.stats) == "":
		return ""
	return String(g.stats) + ((" · " + String(g.vs)) if String(g.vs) != "" else "")


## As a sentence for a card: "Cloak: warmth 12, rainproof. Warmer than your hide cloak (10)."
static func sentence(defs, e, item: String) -> String:
	var g := of(defs, e, item)
	if String(g.stats) == "":
		return ""
	var bits := String(g.stats).split(" · ")
	var out := "%s%s." % [bits[0].capitalize(), (": " + ", ".join(bits.slice(1))) if bits.size() > 1 else ""]
	var vs := String(g.vs)
	for mark in ["+ ", "− "]:
		vs = vs.trim_prefix(mark)
	if vs != "":
		out += " " + vs.substr(0, 1).to_upper() + vs.substr(1) + "."
	return out


static func _clothing(defs, e, item: String, d: Dictionary, slot: String) -> Dictionary:
	var props: Dictionary = d.get("properties", {})
	var warm := float(props.get("insulation", 0.0))
	var arm := int(d.get("armour", 0))
	var parts := PackedStringArray([SLOT_WORDS.get(slot, "worn") if slot != "" else "worn"])
	if warm > 0.0:
		parts.append("warmth %s" % _num(warm))
	if arm > 0:
		parts.append("armour %d" % arm)
	if float(props.get("weatherproofing", 0.0)) > 0.0:
		parts.append("rainproof")
	if Finery.piece(defs, item) > 0:
		parts.append("finery %d" % Finery.piece(defs, item))   # 1.5
	var out := {"stats": " · ".join(parts), "vs": "", "tone": ""}
	if e == null or slot == "":
		return out
	var on: Dictionary = Needs.worn(defs, e)
	if not on.has(slot):
		out.vs = "+ nothing worn there now"
		out.tone = "up"
		return out
	var was := String(on[slot])
	var q := int(Needs.worn_grades(defs, e).get(slot, 0))
	var wd: Dictionary = defs.get_def("items", was)
	var w_was: float = Needs._warmth(defs, was, q)
	var w_new: float = Needs._warmth(defs, item, 0)
	var a_was := int(wd.get("armour", 0))
	var name := String(wd.get("label", was)).to_lower()
	var figs := PackedStringArray()
	if w_was > 0.0 or w_new > 0.0:
		figs.append(_num(float(wd.get("properties", {}).get("insulation", 0.0)) + float(Needs.GRADE_INSULATION) * q))
	if a_was > 0 or arm > 0:
		figs.append("armour %d" % a_was)
	var fig := (" (%s)" % ", ".join(figs)) if not figs.is_empty() else ""
	if was == item and q == 0:
		out.vs = "same as worn"
		out.tone = "same"
		return out
	var up := PackedStringArray()
	var down := PackedStringArray()
	if w_new > w_was + 0.01:
		up.append("warmer")
	elif w_new < w_was - 0.01:
		down.append("less warm")
	if arm > a_was:
		up.append("more armour")
	elif arm < a_was:
		down.append("less armour")
	if up.is_empty() and down.is_empty():
		out.vs = "as good as your %s%s" % [name, fig]
		out.tone = "same"
	elif down.is_empty():
		out.vs = "+ %s than your %s%s" % [Words.and_list(up), name, fig]
		out.tone = "up"
	elif up.is_empty():
		out.vs = "− %s than your %s%s" % [Words.and_list(down), name, fig]
		out.tone = "down"
	else:
		out.vs = "%s but %s than your %s%s" % [Words.and_list(up), Words.and_list(down), name, fig]
		out.tone = "mixed"
	return out


static func _weapon(defs, e, item: String, d: Dictionary) -> Dictionary:
	var w: Dictionary = d.weapon
	var kind := String(w.get("kind", "melee"))
	var parts := PackedStringArray([kind if kind == "ranged" else "melee", String(w.get("damage", "d4"))])
	if kind == "ranged":
		parts.append("%d tiles" % int(w.get("range", 1)))
	elif int(w.get("range", 1)) > 1:
		parts.append("reach %d" % int(w.range))
	parts.append(Arms.hands_word(w))
	var out := {"stats": " · ".join(parts), "vs": "", "tone": ""}
	if e == null:
		return out
	var hand: Dictionary = Arms.hand(defs, e, kind)
	var had := String(hand.get("item", ""))
	if had == "":
		out.vs = "+ no %s weapon carried" % ("ranged" if kind == "ranged" else "melee")
		out.tone = "up"
		return out
	var hw: Dictionary = hand.get("weapon", {})
	var name := String(defs.get_def("items", had).get("label", had)).to_lower()
	if had == item:
		out.vs = "same as in hand"
		out.tone = "same"
		return out
	var dn: float = Arms.avg(String(w.get("damage", "d4")))
	var dw: float = Arms.avg(String(hw.get("damage", "d4"))) + float(hw.get("bonus", 0))
	var fig := " (%s)" % String(hw.get("damage", "d4"))
	if dn > dw + 0.01:
		out.vs = "+ hits harder than your %s%s" % [name, fig]
		out.tone = "up"
	elif dn < dw - 0.01:
		out.vs = "− hits softer than your %s%s" % [name, fig]
		out.tone = "down"
	else:
		out.vs = "as hard as your %s%s" % [name, fig]
		out.tone = "same"
	return out


## The work an item opens up or speeds, as short words ("felling", "quicker digging"), in the data's order.
## 0.95 (the Do menu's opening): fixed by the data, so kept per definitions.
static var _jobs_defs = null
static var _jobs := {}

static func _tool_jobs(defs, item: String) -> Array:
	if not is_same(_jobs_defs, defs):
		_jobs_defs = defs
		_jobs = {}
	if _jobs.has(item):
		return _jobs[item]
	var out := []
	_jobs[item] = out
	for pid in defs.listed("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var label := String(p.get("label", pid)).to_lower()
		if Tools.needed(defs, p).has(item):
			out.append(label)
		elif float(Tools.helping(defs, p).get(item, 1.0)) < 1.0:
			out.append("quicker " + label)
	return out


static func _carries(e, item: String) -> bool:
	for s in e.inventory:
		if String(s.item) == item:
			return true
	return false


static func _num(x: float) -> String:
	return str(roundi(x)) if absf(x - roundf(x)) < 0.05 else "%.1f" % x


static func _hours(h: float) -> String:
	return ("%d h" % roundi(h)) if h >= 1.0 else ("%d min" % roundi(h * 60.0))
