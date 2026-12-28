extends RefCounted
## 0.50: the reading of who could use a hand (sim/systems/sight.gd) in words: few of them, plain.

const Places := preload("res://sim/systems/places.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Words := preload("res://sim/core/words.gd")

const KIND_WORDS := {"sick": "sick", "hurt": "hurt", "wounded": "badly wounded", "hungry": "going hungry",
		"thirsty": "thirsty", "cold": "freezing", "break": "not themselves", "risk": "at risk",
		"short_food": "short of food", "short_fuel": "short of firewood", "threat": "under threat"}


## "Tam" or "Brackenford" for a case.
static func who(world, c: Dictionary) -> String:
	var e = world.entities.get(int(c.get("who", -1)))
	if e != null:
		return e.name
	return place(world, String(c.get("home", "")))


static func place(world, id: String) -> String:
	if id == "" or not world.place_ids.has(id):
		return "out in the wilds"
	return Places.label(world, id)


## What is wrong, in a few words: "fever (burning), 2 days to treat", "going hungry".
static func what(world, defs, c: Dictionary) -> String:
	var k := String(c.k)
	match k:
		"sick":
			var d: Dictionary = defs.get_def("diseases", String(c.get("what", "")))
			var s := "%s (%s)" % [String(d.get("label", "sick")).to_lower(), String(c.get("stage", ""))]
			if int(c.get("grave", -1)) == 2:
				s += ", may not live"
			elif int(c.get("grave", -1)) == 1:
				s += ", could turn deadly"
			if c.has("left"):
				var h := int(c.left)
				s += ", %s to treat" % ("%d hours" % h if h < 48 else "%d days" % (h / 24))
			return s
		"hurt":
			var d: Dictionary = defs.get_def("injuries", String(c.get("what", "")))
			return "%s%s" % [String(d.get("label", "hurt")).to_lower(), " (set)" if String(c.get("stage", "")) == "set" else ""]
		"risk":
			return "near someone with %s" % String(defs.get_def("diseases", String(c.get("what", ""))).get("label", "a sickness")).to_lower()
		"hungry", "thirsty", "cold":
			return String(c.get("stage", KIND_WORDS[k])).to_lower()
		"short_food":
			return "short of food (%s a head)" % _days(int(c.get("days", 0)))
		"short_fuel":
			return "short of firewood (%s)" % _days(int(c.get("days", 0)))
		"threat":
			var what := "a band camped" if String(c.get("what", "")) == "band" else "danger"
			if c.has("at") and int(c.at[0]) >= 0 and String(c.get("home", "")) != "":   # 0.57: where, from the place's middle
				var mid: Vector2i = Places.area(world, String(c.home)).get_center()
				var off := Vector2i(int(c.at[0]), int(c.at[1])) - mid
				var dd := maxi(absi(off.x), absi(off.y))
				if dd > 2:
					return "%s %d tiles %s of it" % [what, dd, _compass(off)]
			return "a band camped near" if String(c.get("what", "")) == "band" else "danger at hand"
	return String(KIND_WORDS.get(k, k))


static func _days(tenths: int) -> String:
	var d := tenths / 10.0
	return "under a day" if d < 1.0 else ("about a day" if d < 1.5 else "about %d days" % roundi(d))


## What the reader could do: "you could treat them", "give them a fever draught", "" for little.
static func how(defs, c: Dictionary) -> String:
	var h := String(c.get("how", ""))
	if h.begins_with("dose:"):
		return "a %s would help" % String(defs.get_def("items", h.substr(5)).get("label", "remedy")).to_lower()
	match h:
		"treat":
			return "you can treat them"
		"mend":
			return "you could mend them"
		"knit":
			return "you could knit it"
		"food":
			return "you have food to spare"
		"water":
			return "you have water to give"
		"glow":
			return "a Hearthglow would warm them"
		"fuel":
			return "you carry firewood"
		"calm":
			return "you could calm them"
		"fight":
			return "you could stand with them" if float(c.get("can", 0.0)) >= Sight.ABLE else ""
		"watch":
			return "watch for the first signs" if float(c.get("can", 0.0)) >= Sight.ABLE else ""
	return ""


## "Tam: fever (burning), 2 days to treat · you can treat them"
static func case_line(world, defs, c: Dictionary) -> String:
	var bits := PackedStringArray([what(world, defs, c)])
	var h := how(defs, c)
	if h != "":
		bits.append(h)
	if int(c.get("who", -1)) >= 0:
		return "%s: %s" % [who(world, c), " · ".join(bits)]
	return _cap(" · ".join(bits))


## A household's heading: "Brackenford · 140 tiles east" (or "Home", "here").
static func group_head(world, g: Dictionary, reader) -> String:
	var home := String(g.get("home", ""))
	var where := ""
	if not g.cases.is_empty() and reader != null and reader.pos != null:
		var d := int(g.cases[0].get("d", 0))
		where = "here" if d <= 2 else ("%d tiles %s" % [d, _compass(Vector2i(int(g.cases[0].x), int(g.cases[0].y)) - reader.pos)])
	var name := "Home" if reader != null and home != "" and home == Places.home_id(world, reader) else place(world, home)
	return name + ((" · " + where) if where != "" else "")


static func group_line(world, defs, g: Dictionary, reader = null) -> String:
	var parts := PackedStringArray()
	for c in g.cases:
		parts.append(case_line(world, defs, c))
	var more := int(g.get("more", 0))
	var head: String = "Home" if reader != null and String(g.home) != "" and String(g.home) == Places.home_id(world, reader) else place(world, String(g.home))
	return "%s: %s%s" % [head, "; ".join(parts), ("; and %d more" % more) if more > 0 else ""]


## The morning's one line: "Could use a hand: Tam (fever, Brackenford) and 2 more · Talk" or "".
static func morning(world, defs, reader, groups: Array) -> String:
	if groups.is_empty():
		return ""
	var first: Dictionary = groups[0].cases[0]
	var n := 0
	for g in groups:
		n += g.cases.size() + int(g.get("more", 0))
	n += Sight.left_out(groups)
	var at := String(first.get("home", ""))
	var here: bool = reader != null and at == Places.home_id(world, reader)
	var name: String = "Home" if here and int(first.get("who", -1)) < 0 else who(world, first)
	var lead := "%s (%s%s)" % [name, _short(defs, first), "" if here or int(first.get("who", -1)) < 0 else ", " + place(world, at)]
	return "Could use a hand: %s. Talk → Need you." % Words.and_more([lead], n - 1)   # 1.3 (and_more_oxford): the one joiner


static func _short(defs, c: Dictionary) -> String:
	match String(c.k):
		"sick":
			return String(defs.get_def("diseases", String(c.get("what", ""))).get("label", "sick")).to_lower()
		"hurt":
			return String(defs.get_def("injuries", String(c.get("what", ""))).get("label", "hurt")).to_lower()
	return String(KIND_WORDS.get(String(c.k), String(c.k)))


static func _compass(d: Vector2i) -> String:
	if d == Vector2i.ZERO:
		return ""
	var a := atan2(float(d.y), float(d.x))
	var names := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return names[posmod(roundi(a / (PI / 4.0)), 8)]


static func _cap(s: String) -> String:
	return s if s == "" else s.substr(0, 1).to_upper() + s.substr(1)
