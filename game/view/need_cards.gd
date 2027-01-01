extends RefCounted
## 1.5 (need_card_lines; the designer, of the Esteem card's dense paragraph: "split it into lines with the values
## on the left in red or green"): what a need settles towards, a line each, "+12 : what people think of you".
## The sheet draws such lines with the value at the left (Sheet.describe, Sheet.value_line). The lines add
## up to the target, base and all, unless it is past 0 or 100. View only: read off the sim's own parts.

const Needs := preload("res://sim/systems/needs.gd")
const Words := preload("res://sim/core/words.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Company := preload("res://sim/systems/company.gd")

const START := "where everyone starts"
const SAFETY := {"shelter": "a bed under a roof", "fire": "a lit fire at home", "walls": "the walls around you", "ring": "walls across the roads to home",
		"watch": "a watchtower at home", "light": "lamps lit around home at night", "health": "being whole and well",
		"threat": "danger near", "word": "word of trouble near home", "fear": "trouble that came to your own, not forgotten yet", "stranger": "a stranger about, up to who knows what"}


## [[value, words], ...] as lines, rounded so that they add up to the rounded whole; a nothing isn't said.
static func lines(parts: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var sum := 0.0
	for p in parts:
		var was := roundi(sum)
		sum += float(p[0])
		var v := roundi(sum) - was
		if v != 0:
			out.append("%+d : %s" % [v, String(p[1])])
	return out


## "Settles towards 83", then the lines.
static func settles(target: float, parts: Array) -> String:
	return "\n".join(PackedStringArray(["Settles towards %d" % roundi(target)]) + lines(parts))


## "Esteem contributes to mood", and by how much now when it does.
static func foot(defs, e, id: String) -> String:
	var v := int(Needs.stage_of(defs, e, id).get("effects", {}).get("mood", 0)) + int(Needs.well_of(defs, e, id).get("mood", 0))
	return "\n\n%s contributes to mood%s" % [String(defs.get_def("needs", id).label), " (%+d now)" % v if v != 0 else ""]


static func safety(world, defs, e, c: Dictionary) -> Array:
	var p: Dictionary = Lazy.l("res://sim/systems/standing.gd").safety(world, defs, e, c)
	var out := [[float(p.base), START]]
	for k in SAFETY:
		if p.has(k):
			out.append([float(p[k]), SAFETY[k]])
	return out


static func esteem(world, defs, e, c: Dictionary) -> Array:
	var p: Dictionary = Lazy.l("res://sim/systems/standing.gd").esteem(world, e, c)
	var best := ""
	for sk in e.skills:
		if best == "" or float(e.skills[sk]) > float(e.skills[best]):
			best = String(sk)
	var n := int(p.admirers)
	return [[float(c.base), START], [float(p.regard), "what people think of you"],
			[minf(float(c.admirers_max), n * float(c.per_admirer)), "being admired by %s" % ("one person" if n == 1 else "%d people" % n)],
			[float(p.mastery), "being good at %s" % String(defs.get_def("skills", best).label).to_lower() if best != "" else "being good at something"],
			[float(p.get("dress", 0.0)), "the clothes you wear"],
			[float(p.get("work", 0.0)), "things you made lately"]]


static func purpose(world, defs, e, c: Dictionary, goal: String) -> Array:
	var Purpose = Lazy.l("res://sim/systems/purpose.gd")
	var t: float = Purpose.target(world, defs, e, c)
	var done: Array = e.ai.get("achieved", [])
	var reached: bool = not done.is_empty() and world.time - int(done[-1].get("t", -9999999999)) < int(float(c.achieved_days) * Clock.DAY)   # (Purpose.target's own test)
	var work: float = 0.0 if reached else float(Lazy.l("res://sim/systems/longing.gd").eased(e, c, "p"))   # 1.6
	return [[float(c.base), START], [work, "time at the work you live for"], [t - float(c.base) - work, "a purpose reached not long ago" if reached else "how far along you are to %s" % goal]]


const LACKS := {"bed": "a bed of your own", "roof": "a roof that keeps the weather out", "clothes": "decent clothes", "variety": "food that varies", "feast": "a feast now and then"}

static func comfort_parts(p: Dictionary) -> Array:
	var ago := int(p.feast_ago)
	var more := {"variety": " (%s of %s kinds lately)" % [_num(float(p.variety_n)), _num(float(p.variety_want))],
			"feast": " (none yet)" if ago < 0 else (" (one today)" if ago == 0 else " (the last %d day%s ago)" % [ago, "" if ago == 1 else "s"])}
	var out := [[float(p.base), START]]
	for k in LACKS:
		if p.has(k):
			out.append([float(p[k]), "wanting " + _lack(p, k) + String(more.get(k, ""))])
	if p.has("paths"):   # 0.88: more than was expected
		out.append([float(p.paths), "paths laid around home"])
	if p.has("hanging"):   # 1.3 (systems/dyes.gd)
		out.append([float(p.hanging), "a hanging on the wall"])
	return out


static func _lack(p: Dictionary, k: String) -> String:
	return "a stone roof" if k == "roof" and int(p.band) >= 4 else String(LACKS[k])


## What home has of what is expected of it ("" for nothing).
static func comfort_has(p: Dictionary) -> String:
	var have := PackedStringArray()
	for k in LACKS:
		if p.have.has(k) and not p.has(k):
			have.append(_lack(p, k))
	return "" if have.is_empty() else "You have %s." % Words.and_list(have)


## Belonging: every part of Needs.belonging_target, by what gives it.
static func belonging(world, defs, e, c: Dictionary) -> Array:
	var close := 0
	var homes := 0
	var groups := 0
	for b in world.bond_index().get(e.id, []):
		var other: int = b.b if b.a == e.id else (b.a if b.b == e.id else -1)
		if other < 0 or not world.entities.has(other):
			continue
		var o = world.entities[other]
		if o.kind == "place":
			homes += 1
		elif o.kind == "group" and o.alive and Needs._group_provides(defs, b, "belonging"):
			groups += 1
		elif o.kind != "group" and float(world.opinions.get(Vector2i(e.id, other), 0.0)) >= float(c.opinion_at_least):
			close += 1
	var out := [[float(c.per_bond) * close, "friends and family you care for (%d)" % close],
			[Company.home_gives(defs, e, c) * homes, "a quiet home of your own" if Company.keeps_alone(defs, e) else "a home to go to"],   # 1.6 (home_is_people, true_hermits)
			[float(c.per_place_bond) * groups, "the people you travel with"]]
	if e.kind == "person" and float(c.get("per_housemate", 0.0)) > 0.0:
		for part in Needs.together_parts(world, defs, e, c):
			out.append([float(part[1]), {"home": "the people you live with", "work": "pulling your weight at home", "talk": "talking with people lately", "feast": "a feast lately"}.get(String(part[0]), "life together")])
	if e.ai.get("fit") != null:
		var f := float(e.ai.fit) / 100.0
		out.append([float(c.get("per_shared_view", 0.0)) * f, "sharing your village's ways" if f >= 0.0 else "being at odds with your village's ways"])
	if e.ai.get("land_fit") != null:
		var f := float(e.ai.land_fit) / 100.0
		out.append([float(c.get("per_shared_land", 0.0)) * f, "land around home that suits you" if f >= 0.0 else "land around home that doesn't suit you"])
	if e.ai.has("worship"):
		out.append([float(Lazy.l("res://sim/systems/worship.gd").belonging(world, defs, e, c)), "keeping the day of prayer"])
	if e.ai.has("faith"):
		var g := float(Lazy.l("res://sim/systems/gods.gd").belonging(defs, e))
		out.append([g, "others at home who follow your god" if g >= 0.0 else "nobody at home who follows your god"])
	if float(c.get("per_pet", 0.0)) > 0.0 and e.kind == "person" and Lazy.l("res://sim/systems/pets.gd").has_fed_pet(world, defs, e):
		out.append([float(c.per_pet), "a pet of your own"])
	# what lasting changes make of it (a people's nature, a purpose reached, magic's price), and never under what long loneliness has hardened them to
	var plain: float = Needs.belonging_target(world, defs, e, c)
	var company: float = Needs.company_goal(world, defs, e, "belonging", c)
	out.append([company - plain, "lasting changes in you"])
	out.append([Needs.belonging_goal(world, defs, e, "belonging", c) - company, "being used to your own company"])
	return out


## 1.6 (home_is_people): what would help, under the Belonging card's lines, in the order it helps most.
static func company_wanted(world, defs, e, c: Dictionary) -> String:
	if e.kind != "person" or Needs.belonging_goal(world, defs, e, "belonging", c) >= float(defs.get_def("needs", "belonging").well.at_or_above):
		return ""
	if Company.keeps_alone(defs, e):
		return "Quiet suits you. Friends, a pet, and a feast now and then would still do you good."
	var had: Array = Needs.together_parts(world, defs, e, c).map(func(p): return String(p[0]))
	var bits := PackedStringArray()
	var n: int = Needs.housemates(world, e)
	if n < int(c.get("housemates_most", 3)):
		bits.append("somebody to live with" if n == 0 else "more people at home")
	bits.append("friends")
	if not had.has("talk"):
		bits.append("talk")
	if not had.has("feast"):
		bits.append("a feast")
	var said: String = Words.and_list(bits)
	return ("An empty house gives little. " if n == 0 else "") + said.left(1).to_upper() + said.substr(1) + " would help."


static func _num(v: float) -> String:
	return str(roundi(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v
