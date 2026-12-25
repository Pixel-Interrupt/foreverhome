extends RefCounted
## The peoples (design 3): humans, and elves, dwarves and orcs living among them as common
## neighbours. Each is a definition in data/peoples; every person has one (`e.people`, world
## format 14). Their traits hang off what is already there rather than standing alone:
##
##  - needs and intents: a need's rate (`need_rates`) is a lasting `modifiers` entry with
##    source "people:<id>", which Needs.rate_mult already multiplies in with hardening and
##    spells' learn costs (and, for a need from bonds, divides its goal). `sync` keeps those
##    entries what the data says, never doubled: at creation and on every load, so a change
##    to the data reaches people already in the world. Breaks (`break_mult`), the body's
##    baseline (`attributes`, where use and disuse settle: Body), the pace of work and of
##    learning by doing (`aptitudes`: Body.speed and Work.grow_skill), walking (`walk`: the
##    shared route grid is unchanged, only the time a step takes: Movement), the guard
##    (`hp`), and how long a life runs (`lifespan`: old age and the body's decline);
##  - relationships and bonds: beasts take to an orc (`tames`: a stray's regard for a meal,
##    Companion), and two of one people who are few among humans (not the default people)
##    warm a little more in a chat (`KIN_CHAT`, Social.chatted): kin among strangers.
##
## Who arrives as what (`pick`, by `weight`, from world.rng): newcomers, migrants, passers-by;
## a far place has a people of its own (`folk` on the place, drawn once) whose travellers are
## mostly its own (`FAR_OWN_SHARE`); a child takes a parent's (`of_child`). The map's cast are
## the default people.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const SOURCE := "people:"
const FAR_OWN_SHARE := 0.75   # a far place's traveller is of its own people this often, else drawn by weight
const KIN_CHAT := 1.0         # extra regard a chat gives two of one people who aren't the default


## The default people's id ("" with data from before the peoples).
static func default_id(defs) -> String:
	for id in defs.ids("peoples"):
		if defs.get_def("peoples", id).get("default", false):
			return id
	return ""


## A person's people's definition ({} if none).
static func def_of(defs, e) -> Dictionary:
	if e == null or String(e.people) == "":
		return {}
	return defs.get_def("peoples", String(e.people))


## A people drawn by weight (newcomers, migrants, passers-by, a far place's own).
static func pick(world, defs) -> String:
	var ids: Array = defs.ids("peoples")
	if ids.is_empty():
		return ""
	var total := 0.0
	for id in ids:
		total += float(defs.get_def("peoples", id).weight)
	if total <= 0.0:
		return default_id(defs)
	var r: float = world.rng.randf() * total
	for id in ids:
		r -= float(defs.get_def("peoples", id).weight)
		if r < 0.0:
			return id
	return ids[ids.size() - 1]


## Someone from a far place: of its people mostly (drawing the place's people first if it
## has none yet: a far world founded before the peoples), else by weight.
static func for_far(world, defs, p: Dictionary) -> String:
	if defs.ids("peoples").is_empty():
		return ""
	var own := folk(world, defs, p)
	if world.rng.randf() < FAR_OWN_SHARE:
		return own
	return pick(world, defs)


## A far place's own people, drawn once (whole-number-safe: a string on the place).
static func folk(world, defs, p: Dictionary) -> String:
	var f := String(p.get("folk", ""))
	if f == "" or not defs.has("peoples", f):
		f = pick(world, defs)
		p["folk"] = f
	return f


## A child's people: the parents' if they are one people, else one of theirs at random.
static func of_child(world, defs, a, b) -> String:
	var pa := String(a.people) if a != null else ""
	var pb := String(b.people) if b != null else ""
	if pa == "" or pa == pb:
		return pb if pa == "" else pa
	if pb == "":
		return pa
	return pa if world.rng.randf() < 0.5 else pb


## A name for a newcomer of this people: from its own list when it has one (Newcomer's rule:
## a name nobody in the world has, if one is left).
## 0.93: a name comes from a naming culture (systems/tongues.gd), not the people: `tongue` (a
## village's), else the one the people leans to. Never a living name, nor `avoid` (0.45).
static func name_for(world, defs, pid: String, fallback: Array, avoid := [], tongue := "") -> String:
	var Tongues = Lazy.l("res://sim/systems/tongues.gd")
	var t: String = tongue if Tongues.has(defs, tongue) else Tongues.for_people(defs, pid)
	var names: Array = Tongues.names(defs, t)
	if names.is_empty():
		names = defs.get_def("peoples", pid).get("names", []) if pid != "" else []
	return Lazy.l("res://sim/systems/newcomer.gd")._unused_name(world, names if not names.is_empty() else fallback, avoid)


## Makes a newly made person one of a people: their starting attributes, skills and guard,
## and the lasting need rates. Once, on a person not yet of any people (offsets add up).
static func become(defs, e, pid: String) -> void:
	e.people = pid
	var d: Dictionary = defs.get_def("peoples", pid) if pid != "" else {}
	var attrs: Dictionary = d.get("attributes", {})
	for a in ["strength", "dexterity", "willpower"]:
		if attrs.has(a):
			e.attributes[a] = maxi(1, int(e.attributes.get(a, 10)) + int(attrs[a]))
	var top: float = float(defs.config.skills.max_level)
	for sk in d.get("skills", {}):
		e.skills[sk] = minf(top, float(e.skills.get(sk, 0.0)) + float(d.skills[sk]))
	var base: int = int(e.hp_max) if int(e.hp_max) > 0 else int(defs.config.combat.base_hp)
	e.hp_max = maxi(1, base + int(d.get("hp", 0)))
	e.hp = e.hp_max
	sync(defs, e)


## Keeps the people's need rates in `modifiers` exactly what the data says: one entry a need,
## in need order after any others, rewritten only when they differ (so a load that changes
## nothing changes nothing).
static func sync(defs, e) -> void:
	if e.kind != "person":
		return
	var want := []
	var rates: Dictionary = def_of(defs, e).get("need_rates", {})
	for n in defs.ids("needs"):
		if rates.has(n) and float(rates[n]) != 1.0:
			want.append({"need": n, "rate_mult": float(rates[n]), "source": SOURCE + String(e.people)})
	var have := []
	for m in e.modifiers:
		if String(m.get("source", "")).begins_with(SOURCE):
			have.append(m)
	if have == want:
		return
	for m in have:
		e.modifiers.erase(m)
	e.modifiers.append_array(want)


## Every person's need rates as the data says (on load: Codec.from_dict).
static func sync_all(world, defs) -> void:
	for id in world.entity_ids():
		sync(defs, world.entities[id])


## The pace of work at a skill and of learning it by doing (1 = as anyone).
static func aptitude(defs, e, skill: String) -> float:
	if skill == "" or e == null or String(e.people) == "":
		return 1.0
	return float(def_of(defs, e).get("aptitudes", {}).get(skill, 1.0))


## Where an attribute settles: 10 plus the people's offset (Body: disuse wanes to it, use
## grows to Body.CAP plus it).
static func baseline(defs, e, a: String) -> int:
	if _baseline_defs != defs:   # 0.46 (speed): fixed by the data, per people and attribute
		_baseline_cache = {}
		_baseline_defs = defs
	var key := String(e.people) + "|" + a if e != null else "|" + a
	var got = _baseline_cache.get(key)
	if got == null:
		got = 10 + int(def_of(defs, e).get("attributes", {}).get(a, 0))
		_baseline_cache[key] = got
	return got

static var _baseline_defs = null
static var _baseline_cache := {}


## The chance of a mental break, as a share of the usual.
static func break_mult(defs, e) -> float:
	return float(def_of(defs, e).get("break_mult", 1.0))


## Age counts as age / this for old age (Chronicle) and the body's decline (Body).
static func lifespan(defs, e) -> float:
	return maxf(0.1, float(def_of(defs, e).get("lifespan", 1.0)))


## How much faster than anyone they cover the step onto `to` (1 = as anyone).
## 0.99 (npe_isle_pace): in the tutorial dream the isles' folk go at Dreaming.FOLK_PACE (one
## emptiness test on any other world).
static func walk_mult(world, defs, e, to: Vector2i) -> float:
	if e == null or e.kind != "person" or String(e.people) == "":
		return 1.0
	var dm: float = 1.0 if world.dreaming.is_empty() else float(Lazy.l("res://sim/systems/dreaming.gd").pace(world, e))
	var w: Dictionary = def_of(defs, e).get("walk", {})
	if w.is_empty():
		return dm
	var m := float(w.get("pace", 1.0)) * dm
	var by_tag: Dictionary = w.get("terrain", {})
	for t in by_tag:
		if world.map.has_tag(to, t):
			m *= float(by_tag[t])
	return m


## What a meal tossed to a stray wins of its regard, as a share of the usual.
static func tames_mult(defs, e) -> float:
	return float(def_of(defs, e).get("tames", 1.0))


## Two of one people who are few among humans: kin among strangers.
static func kin(defs, a, b) -> bool:
	if a == null or b == null or a.kind != "person" or b.kind != "person":
		return false
	var p := String(a.people)
	return p != "" and p == String(b.people) and p != default_id(defs)


## "an elf", "a human" ("" without peoples in the data).
static func one(defs, e) -> String:
	return String(def_of(defs, e).get("one", ""))


## "Elf", "Human".
static func label(defs, e) -> String:
	return String(def_of(defs, e).get("label", ""))


## What being of a people means, a short sentence a trait, read from the data (the
## Character sheet, the help). Empty for a people with no traits (the default).
static func words(defs, pid: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d: Dictionary = defs.get_def("peoples", pid) if pid != "" else {}
	if d.is_empty():
		return out
	for n in defs.ids("needs"):
		var r := float(d.get("need_rates", {}).get(n, 1.0))
		if r != 1.0:
			var nd: Dictionary = defs.get_def("needs", n)
			out.append("%s runs down %d%% %s." % [String(nd.get("label", n)), absi(roundi((r - 1.0) * 100.0)), "faster" if r > 1.0 else "slower"])
	var apt := PackedStringArray()
	for sk in defs.ids("skills"):
		var a := float(d.get("aptitudes", {}).get(sk, 1.0))
		if a != 1.0:
			apt.append("%s %s%d%%" % [String(defs.get_def("skills", sk).label).to_lower(), "+" if a > 1.0 else "-", absi(roundi((a - 1.0) * 100.0))])
	if not apt.is_empty():
		out.append("A gift for %s: the work goes that much faster, and so does learning it by doing." % ", ".join(apt))
	var start := PackedStringArray()
	for sk in defs.ids("skills"):
		if d.get("skills", {}).has(sk):
			start.append("%s +%s" % [String(defs.get_def("skills", sk).label).to_lower(), str(d.skills[sk])])
	if not start.is_empty():
		out.append("Grows up with some of it: %s levels to start." % ", ".join(start))
	var attrs := PackedStringArray()
	for a in ["strength", "dexterity", "willpower"]:
		var by := int(d.get("attributes", {}).get(a, 0))
		if by != 0:
			attrs.append("%s %s%d" % [a.capitalize(), "+" if by > 0 else "", by])
	if not attrs.is_empty():
		out.append("%s: where use and disuse settle, as 10 does for others." % ", ".join(attrs))
	if int(d.get("hp", 0)) != 0:
		out.append("Guard (HP) %s%d." % ["+" if int(d.hp) > 0 else "", int(d.hp)])
	if float(d.get("break_mult", 1.0)) != 1.0:
		var b := float(d.break_mult)
		out.append("A bad spell (a break) is %d%% %s likely." % [absi(roundi((b - 1.0) * 100.0)), "more" if b > 1.0 else "less"])
	if float(d.get("lifespan", 1.0)) != 1.0:
		out.append("Lives about %s times as long: old age and the body's decline come that much later." % str(snappedf(float(d.lifespan), 0.01)))
	var w: Dictionary = d.get("walk", {})
	if float(w.get("pace", 1.0)) != 1.0:
		var p := float(w.pace)
		out.append("Walks %d%% %s everywhere." % [absi(roundi((p - 1.0) * 100.0)), "faster" if p > 1.0 else "slower"])
	for t in w.get("terrain", {}):
		var m := float(w.terrain[t])
		out.append("Walks %d%% %s through %s." % [absi(roundi((m - 1.0) * 100.0)), "faster" if m > 1.0 else "slower", t])
	if float(d.get("tames", 1.0)) != 1.0:
		out.append("Beasts take to them: a stray is won over %d%% %s." % [absi(roundi((float(d.tames) - 1.0) * 100.0)), "faster" if float(d.tames) > 1.0 else "slower"])
	return out
