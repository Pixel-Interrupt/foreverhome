extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## A fight written down (sim/systems/fights.gd) told as a few sentences (0.43; playtest: "Wren
## killed <bandit> with a firebolt. <Bandit> scarred Bree with a spear. Bree killed <bandit>
## with an axe"). Names come from the record itself, so the dead and the long gone are
## still named.

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")   # 0.45: a home in words
const EventText := preload("res://view/event_text.gd")

## What an injury does to someone, as a verb phrase about them: "scarred Bree".
const WOUND_WORDS := {
	"scar": "scarred %s",
	"deep_cut": "cut %s deep",
	"lost_eye": "took %s's eye",
	"limp": "lamed %s",
	"broken_arm": "broke %s's arm",
}


## The heading line: when, where, who against whom.
static func heading(world, defs, ev) -> String:
	var d: Dictionary = ev.data
	var cal: Dictionary = defs.config.calendar
	var where := ""
	var place := String(d.get("place", ""))
	if place != "":
		where = " · %s" % _place_label(world, place)
	return "%s%s" % [Clock.describe(int(d.get("start", ev.t)), cal), where]


## "Wren, Bree and Hale against three bandits" or "against a wolf".
static func sides_line(world, defs, ev) -> String:
	var d: Dictionary = ev.data
	var sides: Array = d.get("sides", [[], []])
	return "%s against %s." % [_cap(_group(world, defs, d, sides[0])), _group(world, defs, d, sides[1])]


## The sentences, in order.
static func story(world, defs, ev) -> PackedStringArray:
	var d: Dictionary = ev.data
	var out := PackedStringArray()
	# Joinings told together by whom they came for.
	var came := {}
	var came_order := []
	for l in d.get("lines", []):
		if String(l[0]) == "joined":
			var b := int(l[2])
			if not came.has(b):
				came[b] = []
				came_order.append(b)
			if not int(l[1]) in came[b]:
				came[b].append(int(l[1]))
	for b in came_order:
		var who := PackedStringArray()
		for a in came[b]:
			who.append(_name(defs, d, a))
		out.append("%s came to %s's side." % [_cap(_and(who)), _name(defs, d, b)])
	for l in d.get("lines", []):
		var a := int(l[1]) if not l[1] is Array else -1
		var b := int(l[2])
		match String(l[0]):
			"struck":
				out.append(_struck(defs, d, a, b, String(l[3]), int(l[4])))
			"missed":   # 0.54.2: shots that missed
				out.append(_missed(defs, d, a, b, String(l[3]), int(l[4])))
			"parried", "blocked", "riposte":   # 0.95: blows parried, shots blocked, struck back
				out.append(_turned(defs, d, String(l[0]), a, b, String(l[3]), int(l[4])))
			"wounded":
				var words: String = WOUND_WORDS.get(String(l[4]), "wounded %s")
				out.append("%s %s%s." % [_cap(_name(defs, d, a)), words % _name(defs, d, b), _with(defs, String(l[3]))])
			"killed":
				out.append("%s killed %s%s." % [_cap(_name(defs, d, a)), _name(defs, d, b), _with(defs, String(l[3]))])
			"fled":
				out.append("%s broke and ran." % _cap(_name(defs, d, a)))
			"covered":   # 0.44: a Protect before its charge, a friend covering the hurt
				out.append("%s stepped in front of %s." % [_cap(_name(defs, d, a)), _name(defs, d, b)])
			"cast":
				var sp := EventText.spell_label(defs, String(l[3])).to_lower()
				out.append(("%s cast %s on %s." % [_cap(_name(defs, d, a)), sp, "themself" if a == b else _name(defs, d, b)]))
			"idle":
				var who := PackedStringArray()
				for x in l[1]:
					who.append(_name(defs, d, int(x)))
				out.append("%s stood with them but landed no blow." % _cap(_and(who)))
	return out


static func _struck(defs, d: Dictionary, a: int, b: int, how: String, n: int) -> String:
	var who := _cap(_name(defs, d, a))
	var at := _name(defs, d, b)
	if how.begins_with("spell:"):
		var sp := EventText.spell_label(defs, how.substr(6)).to_lower()
		return "%s threw %s at %s." % [who, ("a " + sp) if n == 1 else "%d %ss" % [n, sp], at]
	var times := "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)
	if how == "ranged" or (defs.has("items", how) and String(defs.get_def("items", how).get("weapon", {}).get("kind", "")) == "ranged"):
		return "%s hit %s %s%s." % [who, at, times, _with(defs, how)]
	return "%s struck %s %s%s." % [who, at, times, _with(defs, how)]


## 0.54.2: "Wren missed the wolf twice with a bow." / "Wren's firebolt missed the bandit."
static func _missed(defs, d: Dictionary, a: int, b: int, how: String, n: int) -> String:
	var times := "" if n == 1 else (" twice" if n == 2 else " %d times" % n)
	if how.begins_with("spell:"):
		var sp := EventText.spell_label(defs, how.substr(6)).to_lower()
		return "%s's %s missed %s%s." % [_cap(_name(defs, d, a)), sp, _name(defs, d, b), times]
	return "%s missed %s%s%s." % [_cap(_name(defs, d, a)), _name(defs, d, b), times, _with(defs, how)]


## 0.95: "Bree parried the bandit's blows twice with a spear.", "Ash took two of the archer's shots on
## a shield.", "Bree struck back at the bandit once with an axe."
static func _turned(defs, d: Dictionary, kind: String, a: int, b: int, how: String, n: int) -> String:
	var who := _cap(_name(defs, d, a))
	var at := _name(defs, d, b)
	var times := "once" if n == 1 else ("twice" if n == 2 else "%d times" % n)
	match kind:
		"parried":
			return "%s parried %s's %s%s." % [who, at, "blow" if n == 1 else "blows " + times, _with(defs, how)]
		"blocked":
			return "%s took %s of %s's shots on %s." % [who, "one" if n == 1 else str(n), at, EventText._an(String(defs.get_def("items", how).get("label", "shield")).to_lower()) if defs.has("items", how) else "a shield"]
	return "%s struck back at %s %s%s." % [who, at, times, _with(defs, how)]


## " with a firebolt", " with an axe"; "" when all we know is the method.
static func _with(defs, how: String) -> String:
	if how.begins_with("spell:"):
		return " with %s" % EventText._an(EventText.spell_label(defs, how.substr(6)).to_lower())
	if defs.has("items", how):
		return " with %s" % EventText._an(String(defs.get_def("items", how).get("label", how)).to_lower())
	return ""


static func _name(defs, d: Dictionary, id: int) -> String:
	var names: Dictionary = d.get("names", {})
	if names.has(str(id)):
		return String(names[str(id)])
	var beasts: Dictionary = d.get("beasts", {})
	if beasts.has(str(id)):
		return "the %s" % EventText.animal_label(defs, String(beasts[str(id)])).to_lower()
	return "someone"


## A side: people by name; beasts counted ("two wolves").
static func _group(world, defs, d: Dictionary, ids: Array) -> String:
	var names: Dictionary = d.get("names", {})
	var beasts: Dictionary = d.get("beasts", {})
	var people := PackedStringArray()
	var kinds := {}
	var order := []
	for id in ids:
		if names.has(str(id)):
			people.append(String(names[str(id)]))
		elif beasts.has(str(id)):
			var k := String(beasts[str(id)])
			if not kinds.has(k):
				order.append(k)
			kinds[k] = int(kinds.get(k, 0)) + 1
	for k in order:
		var label := EventText.animal_label(defs, k).to_lower()
		people.append(EventText._an(label) if kinds[k] == 1 else "%s %s" % [_number(kinds[k]), _plural(label)])
	return _and(people) if not people.is_empty() else "no one"


static func _place_label(world, place_id: String) -> String:
	return Places.label(world, place_id)   # 0.45: a band's camp by its name


static func _and(parts: PackedStringArray) -> String:
	if parts.size() <= 1:
		return "".join(parts)
	return Words.and_list(parts)


static func _number(n: int) -> String:
	var words := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
	return words[n] if n < words.size() else str(n)


static func _plural(s: String) -> String:
	if s.ends_with("f"):
		return s.left(-1) + "ves"
	if s == "deer" or s == "sheep":
		return s
	return s + "s"


static func _cap(s: String) -> String:
	return s if s == "" else s[0].to_upper() + s.substr(1)
