extends RefCounted
## The body over a life (0.31; design 4.8: Strength, Dexterity and Willpower grow with use,
## wither with disuse, fall with age; hardship builds Willpower; 4.5: decline from about 50).
## Until now everyone stayed at 10 for life, and each skill's `attribute` was read by nothing.
##
##  - Work goes at `speed` times the pace: (1 + SPEED_PER_POINT x (the skill's attribute - 10)).
##  - Use: every hour of a skill is an hour of its attribute (`used`, from Work.grow_skill).
##    A day with USE_HOURS or more of one counts towards it; GROW_DAYS such days raise it by
##    one, up to CAP. Willpower is used by hardship: a day ending with a need in a bad stage.
##  - Disuse: above 10, ATROPHY_DAYS without a day's use lowers it by one (not below 10).
##  - Age: from AGE_FROM years, Strength and Dexterity fall one point at a time, about every
##    AGE_YEARS_A_POINT years (sooner as age goes on), not below AGE_FLOOR.
##  - Willpower steadies the mind: the chance of a bad spell is x (1.5 - 0.05 x Willpower)
##    (Breaks), so 10 is as before and 16 is seven-tenths of it.
## Kept on `ai` (body: {use (minutes today), days, last}): no save-form change.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Peoples := preload("res://sim/systems/peoples.gd")   # a people's aptitudes, baseline and lifespan

const ATTRS := ["strength", "dexterity", "willpower"]
const SPEED_PER_POINT := 0.03
const USE_HOURS := 3.0
const GROW_DAYS := 25
const CAP := 16
const ATROPHY_DAYS := 40
const AGE_FROM := 50.0
const AGE_YEARS_A_POINT := 6.0
const AGE_FLOOR := 4


## The attribute a skill leans on ("" if none).
static func attribute_of(defs, skill: String) -> String:
	if skill == "" or not defs.has("skills", skill):
		return ""
	return String(defs.get_def("skills", skill).get("attribute", ""))


## How fast `e` works at a skill, from its attribute: 1 at 10.
static func speed(defs, e, skill: String) -> float:
	var apt := Peoples.aptitude(defs, e, skill)   # the peoples: an aptitude for the work
	var a := attribute_of(defs, skill)
	if a == "":
		return apt
	return clampf(1.0 + SPEED_PER_POINT * (float(e.attributes.get(a, 10)) - 10.0), 0.6, 1.4) * apt


## Hours of a skill are hours of its attribute.
static func used(defs, e, skill: String, hours: float) -> void:
	var a := attribute_of(defs, skill)
	if a == "" or e.kind != "person":
		return
	var b: Dictionary = e.ai.get("body", {})
	var use: Dictionary = b.get("use", {})
	use[a] = int(use.get(a, 0)) + roundi(hours * 60.0)   # whole minutes: free-form data must be whole numbers to load back the same (rule 7)
	b["use"] = use
	e.ai["body"] = b


## 0.31+ (playtest: "carrying max inventory around all the time should increase strength...
## find ways that everyday activities apply to stats, similar to hardening"). Once a game
## minute in full detail: walking under a heavy load is Strength's use, picking a way over
## rough ground (woods, thickets, fords, rock) is Dexterity's, and keeping at work or on the
## road while hungry, cold, thirsty or tired is Willpower's. Counted like a skill's hours.
const HEAVY_SHARE := 0.75
const MINUTE := 1.0 / 60.0

static func minute(world, defs, e) -> void:
	if e.kind != "person" or not e.alive or e.ai.has("undead") or e.action == null:
		return
	var t: String = e.action.type
	if not t in ["walk", "work", "build"]:
		return
	var b: Dictionary = e.ai.get("body", {})
	var use: Dictionary = b.get("use", {})
	var add := {}
	if t == "walk":
		var Inventory = Lazy.l("res://sim/systems/inventory.gd")
		var a: Dictionary = Inventory.pack_memo(defs, e)   # 0.72.1 (speed): kept while the pack and the attributes are the same
		var heavy = a.get("heavy")
		if heavy == null:
			var limit: float = Inventory.carry_limit(defs, e)
			heavy = limit > 0.0 and Inventory.weight(defs, e.inventory) >= limit * HEAVY_SHARE
			a["heavy"] = heavy
		if heavy:
			add["strength"] = 1
		if e.pos != null and world.map.move_cost(e.pos) > 1.0:
			add["dexterity"] = 1
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if int(d.get("tier", 1)) <= 1 and not Needs.stage_of(defs, e, id).is_empty():
			add["willpower"] = 1
			break
	if add.is_empty():
		return
	for a in add:
		use[a] = int(use.get(a, 0)) + int(add[a])
	b["use"] = use
	e.ai["body"] = b


## A person's unwounded value of an attribute (Strength lost to wounds comes back by itself).
static func base(e, a: String) -> int:
	return int(e.attributes.get(a, 10)) + (int(e.wounds) if a == "strength" else 0)


## Once a day for everyone alive (live: Sim.step's day; the day step: Chronicle.day).
static func day(world, defs) -> void:
	var today := Clock.day(world.time)
	var year := float(Clock.year_seconds(defs.config.calendar))
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or e.ai.has("trader") or e.ai.has("undead") or not Night.mine(e):
			continue
		var b: Dictionary = e.ai.get("body", {})
		var use: Dictionary = b.get("use", {})
		var w: Array = Needs.worst(defs, e)
		if not w.is_empty() and int(defs.get_def("needs", String(w[0])).get("tier", 1)) <= 1:
			use["willpower"] = int(use.get("willpower", 0)) + int(USE_HOURS * 60.0)   # a hard day steels the mind
		var days: Dictionary = b.get("days", {})
		var last: Dictionary = b.get("last", {})
		for a in ATTRS:
			var settles: int = Peoples.baseline(defs, e, a) - int(e.ai.get("spent", {}).get(a, 0))   # the peoples: 10, or their people's own (a dwarf's Willpower 12); 0.57: less what a spell took for good (Magic._spend_attribute)
			if int(use.get(a, 0)) >= int(USE_HOURS * 60.0):
				last[a] = today
				days[a] = int(days.get(a, 0)) + 1
				if int(days[a]) >= GROW_DAYS:
					days[a] = 0
					if base(e, a) < CAP + settles - 10:
						e.attributes[a] = int(e.attributes.get(a, 10)) + 1
						world.record("grew", [e.id], {"attribute": a, "to": base(e, a)}, e.id == world.pc)
			elif base(e, a) > settles and today - int(last.get(a, today)) >= ATROPHY_DAYS:
				last[a] = today
				e.attributes[a] = int(e.attributes.get(a, 10)) - 1
				world.record("withered", [e.id], {"attribute": a, "to": base(e, a)}, false)
			if not last.has(a):
				last[a] = today
		var age: float = float(world.time - int(e.born)) / year / Peoples.lifespan(defs, e)   # the long-lived decline later
		if age >= AGE_FROM:
			var per_day: float = (1.0 + (age - AGE_FROM) / 10.0) / (AGE_YEARS_A_POINT * float(Clock.year_days(defs.config.calendar)))
			if world.rng.randf() < per_day:
				var a: String = ["strength", "dexterity"][world.rng.randi_range(0, 1)]
				if base(e, a) > AGE_FLOOR:
					e.attributes[a] = int(e.attributes.get(a, 10)) - 1
					world.record("aged", [e.id], {"attribute": a, "to": base(e, a)}, false)
		b["use"] = {}
		b["days"] = days
		b["last"] = last
		e.ai["body"] = b
		Lazy.l("res://sim/systems/elders.gd").day(world, defs, e)   # 0.72: past old age, fewer HP a few years at a time


## The chance of a bad spell, as a share of the usual: steadier with Willpower.
static func break_mult(e) -> float:
	return clampf(1.5 - 0.05 * float(e.attributes.get("willpower", 10)), 0.4, 1.6)
