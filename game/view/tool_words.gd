extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.43 (playtest: "I still don't know what axes and knives are for... Axe doesn't seem to make
## a difference when cutting poles or firewood, what am I missing"): a Do-sheet row's word on
## the tool that changes it, read from the data (view only; nothing saved).
##  - A by-hand gathering whose outputs a tool's process also makes on the same ground points
##    to it: "With your axe, Fell timber brings poles and firewood at once, quicker." (or, with
##    no axe, says what one would do).
##  - The tool's own process, out of reach for want of it, says what it would bring.
##  - A process a carried tool helps (`aided_by`: the knife) says so.
## 0.54.2 (sim/systems/tools.gd): tools in tiers. A needed tool's row says which will do and how
## much slower the stone one is; a row a tool speeds says which you'd work with (it goes in the
## tool slot when you start) or which would make it quicker.

const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")


static func words(defs, pc, pid: String, why: String) -> String:
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", {})
	var out := ""
	var need: Dictionary = Tools.needed(defs, d)
	if not need.is_empty() and Tools.refusal(defs, pc, d) != "":
		var outs := []
		for o in d.outputs:
			outs.append(defs.count_words(String(o.item), int(o.qty)))
		return " With %s, a round brings %s at once.%s" % [Tools.words(defs, need), Work.list_words(outs), _slower_words(defs, need)]
	if not need.is_empty():
		var t := Tools.used(defs, pc, d)
		var m := float(need.get(t, 1.0))
		if m > 1.0:   # (the full-pace one says nothing more, as the axe's row always did)
			out += " With your %s: %d%% of the pace (%s is quicker)." % [_label(defs, t), roundi(100.0 / m), _quickest(defs, need)]
	if need.is_empty() and String(d.get("kind", "")) == "gather" and String(req.get("terrain_tag", "")) != "":
		for qid in defs.ids("processes"):
			var q: Dictionary = defs.get_def("processes", qid)
			var qr: Dictionary = q.get("requires", {})
			var qneed: Dictionary = Tools.needed(defs, q)
			if qneed.is_empty() or qid == pid or String(qr.get("terrain_tag", "")) != String(req.terrain_tag):
				continue
			if not q.outputs.any(func(o): return d.outputs.any(func(p): return String(p.item) == String(o.item))):
				continue
			var outs := []
			for o in q.outputs:
				outs.append(String(defs.get_def("items", o.item).label).to_lower())
			var qt := Tools.used(defs, pc, q)
			if qt != "":
				out += " With your %s, %s brings %s at once, quicker." % [_label(defs, qt), String(q.label), Work.list_words(outs)]
			else:
				out += " (With %s, %s brings %s at once.)" % [Tools.words(defs, qneed), String(q.label), Work.list_words(outs)]   # (1.2: the list first, now that steel makes it three)
	# Speed-ups (`tools`, `aided_by`): the one you'd work with, or which would help.
	var help: Dictionary = Tools.helping(defs, d)
	var aid: Dictionary = d.get("aided_by", {})
	if not need.is_empty() and why == "" and aid.has("yield_mult"):   # 0.91: the needed tool in hand (a snare), what more would help (a knife)
		var a_item := String(aid.item)
		out += (" Your %s: more from a round." % _label(defs, a_item)) if Inventory.count(pc.inventory, a_item) > 0 else (" With %s: more from a round." % an_item(defs, a_item))
	if need.is_empty() and why == "" and (not help.is_empty() or not aid.is_empty()):
		var t2 := Tools.used(defs, pc, d)
		if t2 != "":
			var bits := []
			if float(help.get(t2, 1.0)) < 1.0:
				bits.append("%d%% of the time" % roundi(100.0 * float(help[t2])))
			if t2 == String(aid.get("item", "")) and aid.has("yield_mult"):
				bits.append("more from a round")
			out += " Your %s: %s." % [_label(defs, t2), Words.and_list(bits) if not bits.is_empty() else "no quicker"]
		else:
			var ups := {}
			for k in help:
				if float(help[k]) < 1.0:
					ups[k] = help[k]
			if not ups.is_empty():
				out += " Quicker with %s." % Tools.words(defs, ups)
			elif aid.has("yield_mult"):
				out += " With %s: more from a round." % an_item(defs, String(aid.item))
	return out


static func _slower_words(defs, need: Dictionary) -> String:
	var bits := []
	for k in need:
		if float(need[k]) > 1.0:
			bits.append("%s at %d%% of the pace" % [an_item(defs, String(k)), roundi(100.0 / float(need[k]))])
	if bits.is_empty():
		return ""
	var t := Work.list_words(bits)
	return " (%s%s.)" % [t.substr(0, 1).to_upper(), t.substr(1)]


static func _quickest(defs, m: Dictionary) -> String:
	var best := ""
	for k in m:
		if best == "" or float(m[k]) < float(m[best]):
			best = String(k)
	return an_item(defs, best)


static func _label(defs, item: String) -> String:
	return String(defs.get_def("items", item).label).to_lower()


static func an_item(defs, item: String) -> String:
	return Tools.an(defs, item)


## 0.68 (playtest: "holding any work/craft row shows the tool that speeds it and by how much"): the
## held card's line on the tools of a process, every one the data names (`requires.tool_any`,
## `tools`, `aided_by`), quickest first, each with a round's time in its hands and its share of
## the time: "Tools: sickle 36 min (60%), stone sickle 48 min (80%), by hand 1 hr. Yours: stone
## sickle." A tool it can't be done without says so ("one needed"); a knife's more from a round
## too. "" for work no tool changes. `round_min` is a round's minutes with no tool (the row's
## pace, its workshop's and the like already in it); `dur` writes minutes as the screen does.
static func tools_line(defs, pc, pid: String, round_min: float, dur: Callable) -> String:
	var d: Dictionary = defs.get_def("processes", pid)
	var help: Dictionary = Tools.helping(defs, d)
	var need: Dictionary = Tools.needed(defs, d)
	var aid: Dictionary = d.get("aided_by", {})
	if help.is_empty() and aid.is_empty():
		return ""
	var order: Array = help.keys()
	order.sort_custom(func(x, y): return float(help[x]) < float(help[y]) or (float(help[x]) == float(help[y]) and String(x) < String(y)))
	var bits := PackedStringArray()
	for k in order:
		var m := float(help[k])
		var b := "%s %s" % [_label(defs, String(k)), String(dur.call(maxi(1, roundi(round_min * m))))]
		if absf(m - 1.0) > 0.001:
			b += " (%d%%)" % roundi(100.0 * m)
		if String(k) == String(aid.get("item", "")) and float(aid.get("yield_mult", 1.0)) > 1.0:
			b += ", %d%% more from a round" % roundi(100.0 * (float(aid.yield_mult) - 1.0))
		bits.append(b)
	if need.is_empty():
		bits.append("by hand %s" % String(dur.call(maxi(1, roundi(round_min)))))
	var out := "Tools%s: %s." % [" (one needed)" if not need.is_empty() else "", ", ".join(bits)]
	var t := Tools.used(defs, pc, d)
	out += (" Yours: %s." % _label(defs, t)) if t != "" else (" You carry none." if not need.is_empty() or not help.is_empty() else "")
	return out
