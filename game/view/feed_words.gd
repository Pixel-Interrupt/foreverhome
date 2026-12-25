extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.54.2 (playtest: "the homestead has 15 days of food for the 4 people who live here and 10 days
## of food for the goats and chickens... and then somewhere (chore sheet?) an indicator of how
## much hay and barley I need to bring in for winter"): the herd's feed in words, read from
## `Livestock.feed_pools` (the day step's own feeding: every store at home, the seed reserve kept
## back, a round when an animal's food runs down to HUNGRY_BELOW). View only, nothing saved.
##
## `days(world, defs, place_id)` -> [text, colour]: how long the feed put by lasts the herd, or
## that it is grazing ("" text when nothing kept there eats from the store). Beside the food days
## (the store sheet, the Food sheet's "At home") and on the chore board.
## `winter(world, defs, place_id, always)` -> [text, colour]: the coming stretch without grazing,
## each pool's want against what is put by. The chore board from late summer through winter
## (`due`), the season card's "Your animals" always: one function, so the two never disagree.

const Livestock := preload("res://sim/systems/livestock.gd")
const Palette := preload("res://view/palette.gd")

const ALIKE := 1.5   # the pools' days within this of each other: one figure for the whole herd


static func days(world, defs, place_id: String) -> Array:
	var fp: Dictionary = Livestock.feed_pools(world, defs, place_id)
	var pools: Array = fp.pools
	if pools.is_empty():
		return ["", Palette.MUTED]
	var parts := PackedStringArray()
	var worst := INF
	var eating := pools.filter(func(p): return float(p.now) > 0.0)
	var lo := INF
	var hi := 0.0
	for p in eating:
		var d: float = float(p.have) / float(p.now)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	if eating.size() > 1 and eating.size() == pools.size() and lo >= 1.0 and hi <= lo * ALIKE:
		var heads := {}
		for p in pools:
			heads.merge(p.heads)
		parts.append("about %d days of feed for %s" % [int(lo), who(defs, heads)])
		worst = lo
	else:
		for p in pools:
			var items := item_words(defs, p.items)
			if float(p.now) > 0.0:
				var d: float = float(p.have) / float(p.now)
				worst = minf(worst, d)
				if int(p.have) == 0:
					parts.append("no %s for %s" % [items, who(defs, p.heads)])
				else:
					parts.append("%s of %s for %s" % [_days(d), items, who(defs, p.heads)])
			else:
				parts.append("%s %s grazing: no feed needed till %s (%s)" % [who(defs, p.heads), "is" if _n(p.heads) == 1 else "are", String(p.season),
						("%d %s put by, %s of it then" % [int(p.have), items, _days(float(p.have) / maxf(0.001, float(p.per_day)))]) if int(p.have) > 0 else "none put by yet"])
	var own: Dictionary = {}
	for k in fp.finds_own:
		own[k] = Livestock.owned(world, place_id).filter(func(a): return a.alive and a.animal == k).size()
	if not own.is_empty():
		parts.append("%s %s" % [who(defs, own), "finds its own" if _n(own) == 1 else "find their own"])
	var colour: Color = Palette.GOOD if worst >= 5.0 else (Palette.HEARTH if worst >= 2.0 else Palette.DANGER)
	return ["; ".join(parts), colour]


## Whether the winter's want belongs on the board: a stretch without grazing under way, or
## beginning within a season and a half (late summer on).
static func due(world, defs, place_id: String) -> bool:
	var sd := int(defs.config.calendar.season_days)
	for p in Livestock.feed_pools(world, defs, place_id).pools:
		if int(p.starts_in) <= sd + sd / 2:
			return true
	return false


static func winter(world, defs, place_id: String, always := false) -> Array:
	var pools: Array = Livestock.feed_pools(world, defs, place_id).pools
	if pools.is_empty() or (not always and not due(world, defs, place_id)):
		return ["", Palette.MUTED]
	var first: Dictionary = pools[0]
	for p in pools:
		if int(p.starts_in) < int(first.starts_in):
			first = p
	var head := "For %s: " % String(first.season)
	if int(first.starts_in) == 0:
		head = ("For the rest of %s (%d more day%s): " % [String(first.season), int(first.cover), "" if int(first.cover) == 1 else "s"]) if int(first.cover) > 0 \
				else "For the last day of %s: " % String(first.season)
	var parts := PackedStringArray()
	var short := false
	for i in pools.size():
		var p: Dictionary = pools[i]
		var name := kinds_words(defs, p.heads)
		var verb := ("wants " if _n(p.heads) == 1 else "want ") if i == 0 else ""
		var have := "have none: bring in %d" % int(p.want) if int(p.have) == 0 else (
				"have %d: bring in %d more" % [int(p.have), int(p.short)] if int(p.short) > 0 else "have %d: enough" % int(p.have))
		short = short or int(p.short) > 0
		if int(p.want) == 0:
			parts.append("%s %s (have %d)" % [name, ("wants no more" if _n(p.heads) == 1 else "want no more") if i == 0 else "no more", int(p.have)])
			continue
		parts.append("%s %sabout %d %s (%s)" % [name, verb, int(p.want), item_words(defs, p.items), have])
	return [head + "; ".join(parts) + ".", Palette.HEARTH if short else Palette.GOOD]


## "the 3 goats and 4 hens", "the goat", "the 3 goats and the hen".
static func who(defs, heads: Dictionary) -> String:
	var kinds: Array = heads.keys()
	kinds.sort()
	var bits := PackedStringArray()
	for k in kinds:
		var n := int(heads[k])
		if n == 1:
			bits.append("the " + Livestock.label(defs, k))
		else:
			bits.append(("the %d %s" if bits.is_empty() else "%d %s") % [n, Livestock.plural(defs, k)])
	return _and(bits)


## "goats", "goats and sheep", "the goat".
static func kinds_words(defs, heads: Dictionary) -> String:
	var kinds: Array = heads.keys()
	kinds.sort()
	if kinds.size() == 1 and int(heads[kinds[0]]) == 1:
		return "the " + Livestock.label(defs, kinds[0])
	return _and(PackedStringArray(kinds.map(func(k): return Livestock.label(defs, k) if int(heads[k]) == 1 else Livestock.plural(defs, k))))


## "hay", "barley or seed" (a later label that begins with an earlier one says only the rest).
static func item_words(defs, items: Array) -> String:
	var labels := PackedStringArray()
	for i in items:
		var l := String(defs.get_def("items", i).get("label", i)).to_lower()
		for was in labels:
			if l.begins_with(was + " "):
				l = l.substr(was.length() + 1)
				break
		if not l in labels:
			labels.append(l)
	return Words.or_list(labels)


static func _n(heads: Dictionary) -> int:
	var n := 0
	for k in heads:
		n += int(heads[k])
	return n


static func _days(d: float) -> String:
	if d < 1.0:
		return "less than a day"
	return "about %d day%s" % [int(d), "" if int(d) == 1 else "s"]


static func _and(bits: PackedStringArray) -> String:
	if bits.size() <= 1:
		return "".join(bits)
	return Words.and_list(bits)
