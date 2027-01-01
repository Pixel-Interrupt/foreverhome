extends RefCounted
## Leanings (0.46; playtest: "make sure the villagers are more likely to learn niche skills... use
## the personality of the villager to decide what they have a propensity to learn and improve.
## Not straight 'roles' but 'I'm more likely to learn and spend time framing than medicine, but
## there's a small chance I'll learn medicine as well'").
##
## Everyone settled has a lasting leaning for each skill, `ai.lean` {skill: percent}, worked
## out once (the first day they're about) from:
##  - their traits (config `traits`, each with `skills` multipliers: the caring lean to medicine,
##    animals and the cooking pot; the bold to the fight and the hunt; ...);
##  - the attribute the skill leans on (ATTR_STEP a point either side of 10);
##  - a wobble of their own from a hash of the id and the skill (no draw from world.rng).
## A skill the data adds later is worked out when first missed, so every skill there is, is
## covered. The player's character has none unless they had one as a villager: what the
## player practises is the player's choice.
##
## What a leaning does:
##  - learning sticks faster or slower (`mult`, MIN_MULT..MAX_MULT): every hour of a skill in
##    Work.grow_skill, a gated skill's lesson hours, Injuries' practice;
##  - what a villager wants to learn (`want` = weight x scarcity): which lesson a teacher gives
##    them (Fellowship.lesson_for), whether they take up a gated skill at all (`takes_up`, which
##    falls with every gated skill they already know: people deepen a few, they don't collect
##    them all), which craft they set out to master (Purpose), and what they practise with a
##    spare hour (`ai.focus`: AI pursue_aim, the day step's spare hours).
## Scarcity is the household's (everyone of the home place): a skill few of the others know at
## a useful level is wanted more, one most of them know less. 8 of 10 builders and one healer:
## the next learner leans to medicine, away from building.

const Lazy := preload("res://sim/core/lazy.gd")

const MIN_MULT := 0.6        # learning, far outside their leanings
const MAX_MULT := 1.4        # learning, right up their street
const ATTR_STEP := 0.04      # x(1 + this x (the skill's attribute - 10))
const WOBBLE := 0.15         # their own, either way, from the id
const USEFUL := 5.0          # a level that counts as knowing a skill, for the household's count
const WEIGHT_FLOOR := 0.5    # a leaning's weight is its square, between these (a small chance for anything)
const WEIGHT_CAP := 1.7
const SCARCE_MIN := 0.3
const SCARCE_MAX := 3.0
const ROOM_FROM := 20.0      # a skill past this is less worth the practice, the further past it the less
const ROOM_FALL := 10.0
const GATED_TAKE := 0.3      # takes_up: want x this ...
const BREADTH_FALL := 0.35   # ... x this for each gated skill already known
const TAKE_MIN := 0.02
const TAKE_MAX := 0.95
const PRACTICE_HOURS := 1.5  # a day's spare hours given to their focus, at most (the day step)
const PRACTICE_RATE := 0.5   # honing a skill with no work to show for it, against doing it
const SHOW_AT := 115         # the leanings the screen names ("leans to ...")


static func _traits():
	return Lazy.l("res://sim/systems/traits.gd")


## A stable 0..1 for a person and a skill (a hash: the same in every replay, no dice used).
static func _u(id: int, sk: String) -> float:
	var h: int = absi(int(id) * 2654435761 + sk.hash() * 40503 + 977)
	return float(h % 10007) / 10007.0


static func _raw(defs, e, sk: String) -> float:
	var Traits = _traits()
	var m := 1.0
	for t in Traits.of(defs, e):
		m *= float(Traits.def_of(defs, String(t)).get("skills", {}).get(sk, 1.0))
	var attr := String(defs.get_def("skills", sk).get("attribute", ""))
	if attr != "":
		m *= 1.0 + ATTR_STEP * (float(e.attributes.get(attr, 10)) - 10.0)
	return m * (1.0 - WOBBLE + 2.0 * WOBBLE * _u(e.id, sk))


## Their leanings, {skill: percent}, worked out (and kept) for any skill not yet there.
## `keep` false (the screen) works them out without keeping them: looking changes nothing.
static func of(defs, e, keep := true) -> Dictionary:
	var lean: Dictionary = e.ai.get("lean", {})
	if keep and lean.size() == _gated(defs).size():
		return lean   # (every skill has one: the usual case, asked daily)
	if not keep:
		lean = lean.duplicate()
	var added := false
	for sk in defs.listed("skills"):
		if not lean.has(sk):
			lean[sk] = roundi(_raw(defs, e, String(sk)) * 100.0)
			added = true
	if keep and (added or not e.ai.has("lean")):
		e.ai["lean"] = lean
	return lean


## How fast a skill sticks for them (1 without leanings: the player, a stranger not yet settled).
static func mult(e, sk: String) -> float:
	var lean = e.ai.get("lean")
	if lean == null:
		return 1.0
	var v = lean.get(sk)
	if v == null:
		return 1.0
	return clampf(float(v) / 100.0, MIN_MULT, MAX_MULT)


## How much their nature draws them to a skill: the leaning squared, kept within bounds.
static func weight(defs, e, sk: String) -> float:
	var lean = e.ai.get("lean")
	var got = lean.get(sk) if lean != null else null
	if got == null:
		got = of(defs, e).get(sk, 100)
	var v := float(got) / 100.0
	return clampf(v * v, WEIGHT_FLOOR * WEIGHT_FLOOR, WEIGHT_CAP * WEIGHT_CAP)


## Skill id -> taught_gated, for every listed skill: fixed by the data (the day's census and
## choosing ask it for every person and skill).
static var _gated_defs = null
static var _gated_cache := {}

static func _gated(defs) -> Dictionary:
	if _gated_defs != defs:
		_gated_cache = {}
		for sk in defs.listed("skills"):
			_gated_cache[String(sk)] = bool(defs.get_def("skills", sk).get("taught_gated", false))
		_gated_defs = defs
	return _gated_cache


## How much one person counts toward their household knowing a skill (0..1).
static func _counts_for(defs, e, sk: String, gated: bool) -> float:
	if not e.skills.has(sk):
		return 0.0
	var c := minf(1.0, float(e.skills[sk]) / USEFUL)
	return maxf(0.5, c) if gated else c


## For a day's choosing: each home's members and how many of them know each skill.
## {home id: {"n": members, "c": {skill: count}}}.
static func census(world, defs, people: Array) -> Dictionary:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var out := {}
	var G := _gated(defs)
	for e in people:
		var h: String = Places.home_id(world, e)
		if h == "":
			continue
		if not out.has(h):
			out[h] = {"n": 0, "c": {}}
		var row: Dictionary = out[h]
		row.n = int(row.n) + 1
		for sk in e.skills:
			var g = G.get(sk)
			if g == null:
				continue
			var k := _counts_for(defs, e, sk, g)
			if k > 0.0:
				row.c[sk] = float(row.c.get(sk, 0.0)) + k
	return out


## The census of one person's home alone (when no day's census is to hand).
static func census_of(world, defs, e) -> Dictionary:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var h: String = Places.home_id(world, e)
	var mem := []
	if h != "":
		for id in world.entity_ids():
			var o = world.entities[id]
			if o.kind == "person" and o.alive and Places.home_id(world, o) == h:
				mem.append(o)
	if not e in mem:
		mem.append(e)
	return census(world, defs, mem)


## How much a skill is wanted at their home: a few of the others knowing it, more; most, less.
## sqrt((1 + others without it) / (1 + others with it)), within SCARCE_MIN..SCARCE_MAX.
static func scarcity(world, defs, e, sk: String, cen: Dictionary) -> float:
	return _scarce_in(defs, e, sk, _row(world, e, cen))


static func _row(world, e, cen: Dictionary) -> Dictionary:
	return cen.get(Lazy.l("res://sim/systems/places.gd").home_id(world, e), NO_ROW)

const NO_ROW := {}

static func _scarce_in(defs, e, sk: String, row: Dictionary) -> float:
	if row.is_empty():
		return 1.0
	var others := float(int(row.n) - 1)
	var with := float(row.c.get(sk, 0.0)) - _counts_for(defs, e, sk, bool(_gated(defs).get(sk, false)))
	with = clampf(with, 0.0, others)
	return clampf(sqrt((1.0 + others - with) / (1.0 + with)), SCARCE_MIN, SCARCE_MAX)


## How much they want to learn a skill now: their nature x their household's lack of it.
static func want(world, defs, e, sk: String, cen: Dictionary) -> float:
	return weight(defs, e, sk) * _scarce_in(defs, e, sk, _row(world, e, cen)) * Lazy.l("res://sim/systems/bent.gd").skill_mult(world, defs, e, sk)   # 0.54: what their village is given to


## Less worth the practice the further past ROOM_FROM.
static func room(level: float) -> float:
	return 1.0 / (1.0 + maxf(0.0, level - ROOM_FROM) / ROOM_FALL)


static func gated_known(defs, e) -> int:
	var n := 0
	var G := _gated(defs)
	for sk in e.skills:
		if G.get(sk, false):
			n += 1
	return n


## Whether they'd take up a gated skill they don't have (a lesson offered): their want for it,
## less for every gated skill they already carry, against their own stable reckoning (a hash:
## the same answer while things stay as they are; a household losing its healer changes it).
static func takes_up(world, defs, e, sk: String, cen: Dictionary) -> bool:
	if e.id == world.pc:
		return true   # (the player asks for their own lessons)
	var p := want(world, defs, e, sk, cen) * GATED_TAKE * pow(BREADTH_FALL, gated_known(defs, e))
	return _u(e.id + 7919, sk) < clampf(p, TAKE_MIN, TAKE_MAX)


## How many skills they know at a useful level (1.6: not the gathering ones, which everyone has).
static func breadth(e) -> int:
	var n := 0
	for sk in e.skills:
		if float(e.skills[sk]) >= USEFUL and Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
			n += 1
	return n


## Whether they'd still put time into a skill: one they know well, or anything while they know
## fewer than BREADTH well. Past that, spare hours and lessons deepen what they have.
const BREADTH := 7   # (the household's chores alone make four or five)

static func open_to(e, sk: String, wide := -1) -> bool:
	if float(e.skills.get(sk, 0.0)) >= USEFUL or not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
		return true
	return (wide if wide >= 0 else breadth(e)) < BREADTH


## The skill they'd give a spare hour to: of the FOCUS_OF most wanted they can grow (a gated
## skill only once taught; once they know BREADTH well, only those), the one most worth it,
## less as it nears its height; the one they're at now holds unless another is FOCUS_STICK
## times the better. So spare hours deepen a few skills rather than round out all. "" if none.
const FOCUS_OF := 3
const FOCUS_STICK := 1.5

static func focus_of(world, defs, e, cen: Dictionary) -> String:
	var rows := []   # [want, listed index, skill]
	var i := 0
	var wide := breadth(e)
	var top := float(defs.config.skills.max_level)
	var row := _row(world, e, cen)
	var G := _gated(defs)
	for sk in defs.listed("skills"):
		i += 1
		if G[sk] and not e.skills.has(sk):
			continue
		if not open_to(e, sk, wide) or float(e.skills.get(sk, 0.0)) >= top:
			continue
		rows.append([weight(defs, e, sk) * _scarce_in(defs, e, sk, row) * Lazy.l("res://sim/systems/bent.gd").skill_mult(world, defs, e, sk), i, sk])   # 0.54: and their village's ways
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var now := String(e.ai.get("focus", ""))
	var best := ""
	var best_v := 0.0
	for r in rows.slice(0, FOCUS_OF):
		var v: float = float(r[0]) * room(float(e.skills.get(r[2], 0.0)))
		if r[2] == now:
			v *= FOCUS_STICK
		if v > best_v:
			best = r[2]
			best_v = v
	return best


## A skill to master (a life aim), drawn by want (world.rng) among those under `level` they
## can grow. "" if none.
static func aim_skill(world, defs, e, level: float) -> String:
	var cen := census_of(world, defs, e)
	var opts := []
	var total := 0.0
	for sk in defs.listed("skills"):
		var d: Dictionary = defs.get_def("skills", sk)
		if bool(d.get("taught_gated", false)) and not e.skills.has(sk):
			continue
		if float(e.skills.get(sk, 0.0)) >= level or not open_to(e, sk) or sk in Lazy.l("res://sim/systems/purpose.gd").NOT_CRAFTS:
			continue   # (0.93: fighting has its own road)
		var v := want(world, defs, e, sk, cen)
		opts.append([sk, v])
		total += v
	if opts.is_empty():
		return ""
	var r: float = world.rng.randf() * total
	for o in opts:
		r -= float(o[1])
		if r <= 0.0:
			return String(o[0])
	return String(opts[-1][0])


## Whether a master-a-craft aim is open to them (a skill under the level they could grow).
static func could_master(defs, e, level: float) -> bool:
	for sk in defs.listed("skills"):
		if bool(defs.get_def("skills", sk).get("taught_gated", false)) and not e.skills.has(sk):
			continue
		if float(e.skills.get(sk, 0.0)) < level and open_to(e, sk) and not sk in Lazy.l("res://sim/systems/purpose.gd").NOT_CRAFTS:
			return true
	return false


## Once a day (every Fellowship day: SKIP_EVERY while skipping): leanings for any who lack
## them, and each settled person's focus (`ai.focus`), by their home's census.
static func day(world, defs, people: Array, cen: Dictionary) -> void:
	for e in people:
		if not e.ai.has("lean") and _raised_here(world, e):
			raised(world, defs, e)
		of(defs, e)
		var f := focus_of(world, defs, e, cen)
		if f == "":
			e.ai.erase("focus")
		else:
			e.ai["focus"] = f


## 0.54 (systems/bent.gd): someone who grew up in the village (a parent bond: a child come of age)
## leans, for life, toward what it is given to: each leaning x the square root of the village's
## weight for the skill (Bent.skill_mult), worked out once with the rest of their leanings.
static func _raised_here(world, e) -> bool:
	for b in Lazy.l("res://sim/systems/social.gd").bonds_of(world, e.id, "parent"):
		if int(b.b) == e.id:
			return true
	return false


static func raised(world, defs, e) -> void:
	var lean := of(defs, e)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	for sk in lean.keys():
		lean[sk] = roundi(float(lean[sk]) * sqrt(Bent.skill_mult(world, defs, e, String(sk))))
	e.ai["lean"] = lean
	e.ai["raised_in"] = Lazy.l("res://sim/systems/places.gd").home_id(world, e)


## The skills the screen names: their leanings at SHOW_AT or more, strongest first (at most 3).
static func shown(defs, e) -> Array:
	var lean := of(defs, e, false)
	var rows := []
	for sk in defs.listed("skills"):
		if int(lean.get(sk, 100)) >= SHOW_AT:
			rows.append([String(sk), int(lean[sk])])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	return rows.slice(0, 3).map(func(r): return r[0])


static func words(defs, e) -> String:
	var names: Array = shown(defs, e).map(func(sk): return String(defs.get_def("skills", sk).get("label", sk)).to_lower())
	return ", ".join(PackedStringArray(names))
