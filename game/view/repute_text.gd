extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Reputation in words (0.59, sim/systems/repute.gd). The player chose words only: no number shows.
## The Character sheet's "What people say of you", a village's sheet ("What they've heard of
## you here"), a stranger's greeting on the Talk sheet, and the news piece itself.

const Places := preload("res://sim/systems/places.gd")
const Repute := preload("res://sim/systems/repute.gd")
const EventText := preload("res://view/event_text.gd")

const KNOWS_SHARE := 0.5   # a village "knows" a name when this share of its people have heard it
const WELL := 50.0         # a name this strong is known well
const LITTLE := 20.0       # ...below this, only a little


static func _place(world, id: String) -> String:
	if id == "":
		return "nowhere"
	var label := EventText._place(world, id)
	return "the" + label.substr(3) if label.begins_with("The ") else label


static func _list(names: Array) -> String:
	if names.size() <= 1:
		return "".join(PackedStringArray(names))
	return Words.and_list(names)


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


## The news piece: "Yara of Hearthfold heals the sick."
static func piece_words(world, defs, it: Dictionary) -> String:
	var d := Repute.deed_def(defs, String(it.get("s", "")))
	var from := String(it.get("p", ""))
	var nm := String(it.get("nm", "Someone"))
	var who := "%s of %s" % [nm, _place(world, from)] if from != "" else nm
	var n := Repute.piece_n(world, it)
	var how := "" if n >= LITTLE else ", now and then"
	if n >= WELL and bool(d.get("good", true)):
		how = ", they say, and well"
	return "%s %s%s." % [who, String(d.get("says", "is spoken of")), how]


## For each kind `x` has a name for, the villages that know it: [{kind, good, n, knows: [place],
## some: [place]}], strongest first. A place knows it when half its people carry it; some there
## when fewer. Read off what people carry, nothing kept.
static func spread(world, defs, x) -> Array:
	var kinds := {}
	for k in Repute.kinds(defs):
		var n := Repute.strength(world, defs, x, k)
		if n >= float(Repute.cfg(defs).get("least", 5)):
			kinds[k] = n
	if kinds.is_empty():
		return []
	var out := []
	for k in kinds:
		out.append({"kind": k, "good": not Repute.is_bad(defs, k), "n": kinds[k], "knows": [], "some": []})
	out.sort_custom(func(a, b): return float(a.n) > float(b.n) or (float(a.n) == float(b.n) and String(a.kind) < String(b.kind)))
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid):
			continue
		var ms: Array = Places.members(world, pid).filter(func(o): return o.id != x.id)
		if ms.is_empty():
			continue
		for row in out:
			var heard := 0
			for o in ms:
				if Repute.heard_as(world, o, x.id, String(row.kind)) > 0.0:
					heard += 1
			if heard == 0:
				continue
			(row.knows if float(heard) >= KNOWS_SHARE * ms.size() else row.some).append(_place(world, pid))
	return out


## "What people say of you" (the Character sheet): [[text, good]].
static func known_lines(world, defs, x) -> Array:
	var out := []
	for row in spread(world, defs, x):
		var d := Repute.deed_def(defs, String(row.kind))
		var knows: Array = row.knows
		var some: Array = row.some
		var good: bool = row.good
		var n := float(row.n)
		var line := ""
		if not knows.is_empty():
			var one := knows.size() == 1
			if good and n >= LITTLE:
				line = "%s %s you %sas %s" % [_list(knows), "knows" if one else "know", "well " if n >= WELL else "", String(d.as)]
			else:
				line = "%s %s heard you %s" % [_list(knows), "has" if one else "have", String(d.verb)]
		if not some.is_empty():
			var bit := "a few at %s have heard you %s" % [_list(some), String(d.verb)]
			line = (line + "; " + bit) if line != "" else _cap(bit)
		if line == "":
			line = "You %s, but word of it hasn't got about yet" % String(d.verb)
		out.append([_cap(line) + ".", good])
	return out


## What a village has heard of `x`: [[text, good]] ("Most here know you as a healer.").
static func place_lines(world, defs, place_id: String, x) -> Array:
	var ms: Array = Places.members(world, place_id).filter(func(o): return o.id != x.id)
	if ms.is_empty():
		return []
	var out := []
	for k in Repute.kinds(defs):
		var heard := 0
		var best := 0.0
		for o in ms:
			var n := Repute.heard_as(world, o, x.id, k)
			if n > 0.0:
				heard += 1
				best = maxf(best, n)
		if heard == 0:
			continue
		var d := Repute.deed_def(defs, k)
		var who := "Everyone here" if heard == ms.size() else ("Most here" if float(heard) >= KNOWS_SHARE * ms.size() else ("%d here" % heard if heard > 1 else "One here"))
		var good := not Repute.is_bad(defs, k)
		var has := "has" if heard == 1 or who == "Everyone here" else "have"
		var text := ("%s %s heard you %s." % [who, has, String(d.verb)]) if not good or best < LITTLE else ("%s %s you as %s." % [who, "knows" if heard == 1 or who == "Everyone here" else "know", String(d.as)])
		out.append([text, good, heard])
	out.sort_custom(func(a, b): return int(a[2]) > int(b[2]) or (int(a[2]) == int(b[2]) and String(a[0]) < String(b[0])))
	return out.map(func(r): return [r[0], r[1]])


## What a stranger who knows `x` by hearsay says first ("" when they've nothing to say of it).
static func greeting(world, defs, o, x) -> Array:
	if Repute.shuns(world, defs, o, x):
		return ["\"We've heard about you. Go on, get out of here.\"", false]
	if not Repute.by_hearsay(o, x.id):
		return []
	var names := Repute.names_heard(world, o, x.id)
	if names.is_empty():
		return []
	var home := Places.home_id(world, x)
	var from := _place(world, home) if home != "" and not Places.is_group_home(home) else "these parts"
	for r in names:   # the best they've heard first, if it's any good
		var d := Repute.deed_def(defs, String(r[0]))
		if bool(d.get("good", true)) and d.has("greet") and Repute.value(world, defs, o, String(r[0]), float(r[1])) > 0.0:
			return ["\"%s\"" % (String(d.greet) % from if String(d.greet).contains("%s") else String(d.greet)), true]
	var d0 := Repute.deed_def(defs, String(names[0][0]))
	return ["\"So you're the one from %s who %s.\"" % [from, String(d0.says)], bool(d0.get("good", true))]
