extends RefCounted
## Who could use a hand (0.50; the player, a century on: "I can't really easily identify people who
## need healing. I wake up in the morning and just sort of wander around"). A reading of the
## world as it stands, nothing raised by other systems: whatever makes someone sick, hurt,
## hungry, cold, out of sorts, short at home or under threat shows here because it is in the
## world, so new hardship (a new sickness, a harsher winter, a raid) is picked up as it comes.
##
## `cases(world, defs, by)` -> the cases `by` knows of, best first: each
##   {k, who (person id, -1 for a household or a place), home (place id), u (urgency 0..1),
##    d (tiles from `by`), can (0..1: how much `by` could do), how (what they'd do), what
##    (the disease, injury, need or want), stage, deadly (0/1), left (hours, when it is read),
##    score}
## ranked by urgency x nearness x whether `by` can help (`score`). `by` null reads the world
## (everything, nobody's view), which is what the asks (systems/asks.gd) start from.
##
## Notice follows the three pillars: bonds (your household, friends, kin and anyone who thinks
## well of you, or whom you think well of, are people you know about), word (news someone told
## you of a sickness, an empty store or a band) and skill: the better your medicine, the more
## you notice (the first signs in anyone you know, the sick of villages within a healer's reach,
## and from MED_RISK those at risk before it shows; from MED_DETAIL how long the window has, from
## MED_GRAVE how bad it is).
##
## `able(world, defs, helper, c)` -> {can, how}: the one test of who could help, used by the
## reading (the player's and anyone's) and by whoever chooses whom to ask.
##
## `top(cases, most)` groups by household (or place) and keeps the few that matter: one line
## with Wren and two housemates, the four or five households that matter most out of sixty.
##
## Nothing here changes the world or fills a cache that decides anything (read only: the stores'
## kept lists are exact). Worked out when asked: the screen asks once a game hour and when the
## sheet opens; the asks once a day.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Needs := preload("res://sim/systems/needs.gd")

const NONE := {}
const KNOW_REGARD := 20.0        # regard either way that means you'd hear how they are
const SIGHT := 20                # tiles: anyone this close in the bubble is seen
const HEALER_REACH := 60         # tiles from you or your home: a healer hears of the sick this far...
const HEALER_REACH_PER := 15     # ...and this much further a level of medicine
const MED_EARLY := 1.0           # medicine: the first signs in anyone you know of
const MED_DETAIL := 2.0          # ...how long until it is too late to treat
const MED_RISK := 3.0            # ...those at risk before it shows (with a sick one, cold and hungry)
const MED_GRAVE := 4.0           # ...how bad: whether it will kill, and how soon
const NEAR_TILES := 80.0         # nearness halves at this distance
const SHORT_FOOD_DAYS := 3.0     # a household with less food than this a head is short
const SHORT_FOOD_COLD := 6.0     # ...in autumn and winter
const SPARE_FOOD_DAYS := 8.0     # a household with this much a head can spare some
const THREAT_NEAR := 25          # tiles from a place's area: a band camped this close, or hostiles
const ABLE := 0.6                # can at or above this is real help (treat, a dose, food to give)
const GROUP_CASES := 3           # cases kept per household in `top`
const DEFAULT_MOST := 5          # households kept in `top`

## What a home has, kept while one look over everyone lasts (a reading; a day's asks): nothing
## changes while it is set except what the asks themselves move, and those are the asks' own.
static var memo = null

const BODY_NEEDS := ["food", "water", "warmth"]
const NEED_KIND := {"food": "hungry", "water": "thirsty", "warmth": "cold"}

## Urgency weights by kind (data would be no better: these are the reading's own sense of
## what comes first, deadliest first).
const U_SICK_LEAST := 0.3
const U_DEADLY := 1.0
const U_HURT := 0.6
const U_SET := 0.25
const U_WOUNDED := 0.5
const U_NEED := 0.5
const U_NEED_DEADLY := 0.95
const U_PECKISH := 0.1   # 1.0 (help_by_need): a need's first stage, with no harm in it yet: peckish, thirsty, a little chilled (not a case on the sheet; Kindness weighs it)
const U_BREAK := 0.45
const U_RISK := 0.15
const U_THREAT := 0.7


# --- the reading ---------------------------------------------------------------------------

## The cases `by` knows of (or all, `by` null), best first. `near_only`: only people in the
## bubble, no households (the map's marks: a few people, so cheap enough every game hour).
static func cases(world, defs, by = null, near_only := false) -> Array:
	var own: bool = memo == null
	if own:
		memo = {}
	var out := _cases(world, defs, by, near_only)
	if own:
		memo = null
	return out


static func _cases(world, defs, by, near_only: bool) -> Array:
	var out := []
	var med: float = medicine(defs, by) if by != null else 100.0
	var by_home: String = Places.home_id(world, by) if by != null else ""
	var at: Vector2i = where(world, by) if by != null else Vector2i(-1, -1)
	var reach: int = HEALER_REACH + int(HEALER_REACH_PER * med) if med >= MED_EARLY else -1
	var heard: Dictionary = _heard(world, by) if by != null else NONE
	var ctx := {"contagious": _contagious(world, defs) if med >= MED_RISK else NONE, "detail": by != null}   # ("inf": when a case asks)
	var dangers: Array = [] if near_only else _dangers(world)
	for e in world.living_people():
		if e.kind != "person" or not e.alive or e.ai.has("undead") or e.ai.has("trader") or e.hostile:
			continue
		if (by != null and e == by) or (near_only and e.tier != 1):
			continue
		var know := 2 if by == null else _knows(world, by, by_home, at, e, heard, reach)
		if know == 0:
			continue
		for c in person_cases(world, defs, e, med, know, ctx):
			_finish(world, defs, by, at, c)
			out.append(c)
	for p in ([] if near_only else world.map.places):
		var pid := String(p.id)
		if not world.place_ids.has(pid):
			continue
		var members := _members(world, pid)
		if members.is_empty():
			continue
		if by != null and pid != by_home and not _knows_place(world, by, at, pid, members, heard):
			continue
		for c in place_cases(world, defs, pid, members, dangers):
			_finish(world, defs, by, at, c)
			out.append(c)
	out.sort_custom(_better)
	return out


## One household's cases (its people's and its own), as the world's view has them, best first.
static func household_cases(world, defs, pid: String, members: Array) -> Array:
	var own: bool = memo == null
	if own:
		memo = {}
	var out := []
	var ctx := {"contagious": NONE, "detail": false}
	for e in members:
		if e.ai.has("undead") or e.ai.has("trader") or e.hostile:
			continue
		for c in person_cases(world, defs, e, 100.0, 2, ctx):
			_finish(world, defs, null, Vector2i(-1, -1), c)
			out.append(c)
	for c in place_cases(world, defs, pid, members, [[], []]):   # (a threat is nobody's to ask about)
		_finish(world, defs, null, Vector2i(-1, -1), c)
		out.append(c)
	out.sort_custom(_better)
	if own:
		memo = null
	return out


static func _better(a: Dictionary, b: Dictionary) -> bool:
	if float(a.score) != float(b.score):
		return float(a.score) > float(b.score)
	return int(a.who) < int(b.who)


static func _finish(world, defs, by, at: Vector2i, c: Dictionary) -> void:
	var pos: Vector2i = _case_pos(world, c)
	c["d"] = _dist(at, pos) if by != null else 0
	if by != null:
		var a := able(world, defs, by, c)
		c["can"] = float(a.can)
		c["how"] = String(a.how)
	else:
		c["can"] = 0.0
		c["how"] = ""
	c["score"] = score(c)
	c["x"] = pos.x
	c["y"] = pos.y


## urgency² x nearness x (a little for anyone, the rest for being able to help): the urgent first
## even from further off, then what is near and what you could do.
static func score(c: Dictionary) -> float:
	var near: float = 1.0 / (1.0 + float(c.get("d", 0)) / NEAR_TILES)
	return float(c.u) * float(c.u) * near * (0.3 + 0.7 * float(c.get("can", 0.0)))   # (urgency squared: who may die comes first)


## The cases one person is: sick, hurt, going short of a body need, out of sorts, at risk.
## `med` is what the reader knows of medicine (100 for the world's own view); `know` 2 = close
## (household, a bond, in sight), 1 = heard of. `ctx` is the reading's: {contagious, inf, detail}
## (how long is left and how bad, only when `detail`: a reader's view). Read only.
static func person_cases(world, defs, e, med := 100.0, know := 2, ctx := {}) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	for c in e.conditions:
		var d: Dictionary = defs.get_def("diseases", String(c.id))
		if d.is_empty():
			continue
		var stages: Array = d.get("stages", [])
		var st: Dictionary = Disease.stage_def(defs, c)
		var eff: Dictionary = st.get("effects", NONE)
		var idx: int = clampi(int(c.stage), 0, maxi(0, stages.size() - 1))
		var kills: bool = float(eff.get("kills_after_days", 0.0)) > 0.0
		var deadly_ahead := false
		for s in stages.slice(idx):
			if float(s.get("effects", NONE).get("kills_after_days", 0.0)) > 0.0:
				deadly_ahead = true
		if bool(c.get("treated", false)) and not kills:
			continue   # seen to: it will pass
		var shows: bool = idx >= 1 or kills or float(eff.get("capacity", 1.0)) <= 0.6
		if not shows and med < MED_EARLY and know < 2:
			continue   # the first signs in someone you only hear of: a healer's eye
		var base: float = float(d.get("treat_within_days", 0.0)) * Clock.DAY
		var window: int = int(base) - (world.time - int(c.since))
		if window <= 0 or bool(ctx.get("detail", false)):
			if not ctx.has("inf"):
				ctx["inf"] = _infirmaries(world, defs)
			if not ctx.inf.is_empty():
				window = int(base * _treat_mult(world, defs, e, ctx.inf)) - (world.time - int(c.since))   # (an infirmary: Disease.treat_mult)
		var u: float = U_DEADLY if kills else U_SICK_LEAST + 0.45 * (1.0 - float(eff.get("capacity", 1.0)))   # how it lays them low
		if deadly_ahead and not kills:
			u += 0.15   # (it can kill, later)
		var row := {"k": "sick", "who": e.id, "home": home, "u": minf(1.0, u), "what": String(c.id), "stage": String(st.get("label", "")),
				"deadly": 1 if kills else 0, "treatable": 1 if (not bool(c.get("treated", false)) and window > 0) else 0}
		if Disease.level_for(d) > 1.0:
			row["med"] = int(Disease.level_for(d))   # 1.7 (healers_go_to): what it takes to treat
		if bool(ctx.get("detail", false)) and med >= MED_DETAIL and window > 0 and not bool(c.get("treated", false)):
			row["left"] = window / Clock.HOUR
		if bool(ctx.get("detail", false)) and med >= MED_GRAVE:
			row["grave"] = 2 if kills else (1 if deadly_ahead else 0)
		out.append(row)
	var fresh: Array = Injuries.treatable(world, defs, e)
	for inj in fresh:
		var hurt_row := {"k": "hurt", "who": e.id, "home": home, "u": U_HURT, "what": String(inj.id), "stage": "", "deadly": 0, "treatable": 1}
		var takes := int(Disease.level_for(defs.get_def("injuries", String(inj.id))))
		if takes > 1:
			hurt_row["med"] = takes
		out.append(hurt_row)
	if fresh.is_empty():
		for inj in Injuries.set_in(world, defs, e):
			out.append({"k": "hurt", "who": e.id, "home": home, "u": U_SET, "what": String(inj.id), "stage": "set", "deadly": 0, "treatable": 0})
			break
	if int(e.hp_max) > 0 and int(e.hp) * 2 < int(e.hp_max):
		out.append({"k": "wounded", "who": e.id, "home": home, "u": U_WOUNDED * (1.0 - float(e.hp) / float(e.hp_max)) + 0.2, "what": "hp", "stage": "", "deadly": 0, "treatable": 1})
	for need in BODY_NEEDS:
		var nd: Dictionary = defs.get_def("needs", need)
		if nd.is_empty():
			continue
		var s: Dictionary = Needs.stage(nd, float(e.needs.get(need, 100.0)))
		var nu := stage_urgency(s)
		if nu < U_NEED:
			continue   # peckish, a little chilled: everyone's ordinary day
		out.append({"k": NEED_KIND[need], "who": e.id, "home": home, "u": nu, "what": need, "stage": String(s.get("label", "")),
				"deadly": 1 if nu >= U_NEED_DEADLY else 0, "treatable": 1})
	if e.in_break:
		out.append({"k": "break", "who": e.id, "home": home, "u": U_BREAK, "what": "", "stage": "", "deadly": 0, "treatable": 1})
	var contagious: Dictionary = ctx.get("contagious", NONE)
	if med >= MED_RISK and e.conditions.is_empty():
		for did in contagious:
			if Disease.immune(e, did):
				continue
			if _in_contact(world, e, String(did), contagious[did]):
				out.append({"k": "risk", "who": e.id, "home": home, "u": U_RISK, "what": String(did), "stage": "", "deadly": 0, "treatable": 0})
				break
	return out


## 1.0 (help_by_need): how badly a body need's stage `s` (Needs.stage) has someone: 0 met, U_PECKISH
## at a first stage with no harm in it, U_NEED once it lays them low (a capacity effect), U_NEED_DEADLY
## when it kills. The reading's cases and the villagers' kindness (Kindness.to_help) use the one scale.
static func stage_urgency(s: Dictionary) -> float:
	if s.is_empty():
		return 0.0
	var seff: Dictionary = s.get("effects", NONE)
	if float(seff.get("kills_after_hours", 0.0)) > 0.0:
		return U_NEED_DEADLY
	if float(seff.get("capacity", 1.0)) < 1.0:
		return U_NEED
	return U_PECKISH


## `stage_urgency` of `e`'s need `need` as it stands.
static func need_urgency(defs, e, need: String) -> float:
	var nd: Dictionary = defs.get_def("needs", need)
	return 0.0 if nd.is_empty() else stage_urgency(Needs.stage(nd, float(e.needs.get(need, 100.0))))


## 1.0 (help_by_need): the worst of `e`'s own cases (sick, hurt, wounded, a body need, a bad spell), 0
## for none: how badly they need a hand, on the reading's scale (a dose given by a housemate weighs it).
static func worst_of(world, defs, e) -> float:
	var u := 0.0
	for c in person_cases(world, defs, e):
		u = maxf(u, float(c.u))
	return u


## A household's (or a place's) cases: short of food (or fuel in the cold), under threat.
static func place_cases(world, defs, pid: String, members: Array, dangers = null) -> Array:
	var out := []
	var area := Places.area(world, pid)
	var per: float = _per_day(defs)
	var food: float = Places.food_at(world, defs, area)
	for m in members:
		food += _food_in(defs, m.inventory)
	var days: float = food / (per * float(members.size()))
	var cold: bool = Clock.season(world.time, defs.config.calendar) in ["autumn", "winter"]
	var short: float = SHORT_FOOD_COLD if cold else SHORT_FOOD_DAYS
	if days < short:
		out.append({"k": "short_food", "who": -1, "home": pid, "u": 0.3 + 0.6 * (1.0 - days / short), "what": "food", "stage": "",
				"deadly": 0, "treatable": 1, "days": roundi(days * 10.0)})
	if cold:
		var Priorities = Lazy.l("res://sim/systems/priorities.gd")
		var burn: float = Priorities.burn_per_day(world, defs, area)
		if burn > 0.0:
			var fuel: float = float(Priorities.fuel_in(defs, Places.stock(world, defs, area)))
			if fuel < burn:
				out.append({"k": "short_fuel", "who": -1, "home": pid, "u": 0.35 + 0.35 * (1.0 - fuel / burn), "what": "fuel", "stage": "",
						"deadly": 0, "treatable": 1, "days": roundi(10.0 * fuel / burn)})
	var threat := _threat(area, dangers if dangers != null else _dangers(world))
	if not threat.is_empty():
		out.append({"k": "threat", "who": -1, "home": pid, "u": U_THREAT, "what": String(threat.what), "stage": "", "deadly": 0, "treatable": 1, "n": int(threat.n),
				"at": [int(threat.x), int(threat.y)]})   # 0.57: where the band (or the foe) is, not the place's middle
	return out


# --- who could help ---------------------------------------------------------------------------

## What `helper` could do for case `c`: {can 0..1, how}. The one test of ability, for the
## reading and for whom to ask. Read only.
static func able(world, defs, helper, c: Dictionary) -> Dictionary:
	if helper == null or not helper.alive or helper.in_break:
		return {"can": 0.0, "how": ""}
	var e = world.entities.get(int(c.get("who", -1)))
	var med := medicine(defs, helper)
	match String(c.k):
		"sick":
			if int(c.get("treatable", 0)) == 1 and can_treat(helper, int(c.get("med", 1))):
				return {"can": 1.0, "how": "treat"}
			var dose := _dose_for(world, defs, helper, e)
			if dose != "":
				return {"can": 0.75, "how": "dose:" + dose}
			if can_treat(helper):
				return {"can": 0.4, "how": "nurse"}
			return {"can": 0.15, "how": "company"}
		"hurt", "wounded":
			if String(c.k) == "hurt" and int(c.get("treatable", 0)) == 1 and can_treat(helper, int(c.get("med", 1))):
				return {"can": 1.0, "how": "treat"}
			var Magic = Lazy.l("res://sim/systems/magic.gd")
			if String(c.k) == "hurt" and int(c.get("treatable", 0)) == 0 and Magic.spell_with(defs, helper, "knit") != "":
				return {"can": 0.8, "how": "knit"}
			if Magic.spell_with(defs, helper, "mend") != "":
				return {"can": 0.9, "how": "mend"}
			var dose := _dose_for(world, defs, helper, e)
			if dose != "":
				return {"can": 0.7, "how": "dose:" + dose}
			return {"can": 0.15, "how": "company"}
		"hungry", "thirsty":
			var prop := "nutrition" if String(c.k) == "hungry" else "hydration"
			if _carried(defs, helper, prop) >= 2 or _home_spare(world, defs, helper, prop):
				return {"can": 1.0, "how": "food" if prop == "nutrition" else "water"}
			return {"can": 0.2, "how": "company"}
		"cold":
			var Magic = Lazy.l("res://sim/systems/magic.gd")
			if Magic.spell_with(defs, helper, "warmth") != "":
				return {"can": 0.9, "how": "glow"}
			if _fuel_carried(defs, helper) > 0:
				return {"can": 0.7, "how": "fuel"}
			return {"can": 0.3, "how": "fire"}
		"break":
			var Magic = Lazy.l("res://sim/systems/magic.gd")
			if Magic.spell_with(defs, helper, "calm") != "":
				return {"can": 0.9, "how": "calm"}
			var dose := _dose_for(world, defs, helper, e)
			if dose != "":
				return {"can": 0.8, "how": "dose:" + dose}
			return {"can": 0.35, "how": "company"}
		"risk":   # 0.91 (the designer: leave out of Need you "people whose only trouble is a cough the player can't help with"): watching isn't help, so it is told among the rest
			return {"can": 0.3 if med >= MED_RISK else 0.1, "how": "watch"}
		"short_food":
			if String(c.home) != Places.home_id(world, helper) and _home_spare(world, defs, helper, "nutrition"):
				return {"can": 1.0, "how": "food"}
			return {"can": 0.15, "how": "gather"}
		"short_fuel":
			if _fuel_carried(defs, helper) >= 4:
				return {"can": 0.8, "how": "fuel"}
			return {"can": 0.3, "how": "gather"}
		"threat":
			var Threat = Lazy.l("res://sim/systems/threat.gd")
			return {"can": clampf(Threat.fighter(world, defs, helper) / 2.5, 0.1, 1.0), "how": "fight"}
	return {"can": 0.0, "how": ""}


## 0.62 (playtest: "Talk > Need > 'people have a cough' yeah ok they don't actually need me
## though. Don't display something in 'Need' unless I can actually do something"): a case its
## reader could really do something about (`can` at ABLE or more). The screen's Need you, its
## count, the morning's line and the map's marks all keep only these.
static func helps(c: Dictionary) -> bool:
	return float(c.get("can", 0.0)) >= ABLE


## The cases of a reading that `helps`, in its order; the rest are counted by `left_unhelped`.
static func helpful(cs: Array) -> Array:
	return cs.filter(func(c): return helps(c))


## How many people (or households, for a household's own trouble) a reading knows of that the
## reader can do nothing for and has nothing else to do for: one each, however many cases.
static func left_unhelped(cs: Array) -> int:
	var helped := {}
	for c in cs:
		if helps(c):
			helped[_whose(c)] = true
	var rest := {}
	for c in cs:
		if not helps(c) and not helped.has(_whose(c)):
			rest[_whose(c)] = true
	return rest.size()


static func _whose(c: Dictionary) -> String:
	return ("p:%d" % int(c.who)) if int(c.get("who", -1)) >= 0 else "h:" + String(c.get("home", ""))


## Whether `e` can treat a sickness or a fresh hurt (Injuries.treat's own rule): medicine 1+.
## Disease._care's household healer is chosen by it too.
## 1.7 (healers_go_to): `level`, what the case takes (a case's `med`), for the serious ones.
static func can_treat(e, level := 1) -> bool:
	return e != null and float(e.skills.get("medicine", 0.0)) >= float(level)


## What someone knows of medicine (0 when untaught).
static func medicine(defs, e) -> float:
	if e == null or not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, "medicine"):
		return 0.0
	return float(e.skills.get("medicine", 0.0))


## The best remedy `helper` has to hand (carried, or in a store at their home) that would do
## something for `e` now, or "".
static func _dose_for(world, defs, helper, e) -> String:
	if e == null:
		return ""
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var home := Places.home_id(world, helper)
	var at_home: Dictionary = _home_remedies(world, defs, home)
	var carried := {}
	for st in helper.inventory:
		if Remedies.is_remedy(defs, String(st.item)):
			carried[String(st.item)] = true
	if carried.is_empty() and at_home.is_empty():
		return ""
	for item in Remedies.ranked(defs):
		if (carried.has(item) or at_home.has(item)) and Remedies.refusal(world, defs, e, item) == "":
			return item
	return ""


## The remedies in the stores at a home: {item: true} (kept for one look while `memo` is set).
static func _home_remedies(world, defs, home: String) -> Dictionary:
	if home == "" or Places.is_group_home(home):
		return NONE
	var key := "rem|" + home
	if memo != null and memo.has(key):
		return memo[key]
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var out := {}
	for s in Places._store_list(world, defs, Places.area(world, home)):
		for st in s.storage:
			if Remedies.is_remedy(defs, String(st.item)):
				out[String(st.item)] = true
	if memo != null:
		memo[key] = out
	return out


# --- grouping ---------------------------------------------------------------------------------

## The cases grouped by household (a household's best first), the `most` households that matter
## most, each with its few cases: [{home, score, cases: [...], more}], and how many were left out
## as the last row's `left_out` (on the list itself: `out[-1].left_out`). Cases without a home
## group by person.
static func top(cs: Array, most := DEFAULT_MOST) -> Array:
	var groups := {}
	var order := []
	for c in cs:
		var key := String(c.home) if String(c.home) != "" else "p:%d" % int(c.who)
		if not groups.has(key):
			groups[key] = {"home": String(c.home), "score": float(c.score), "cases": [], "more": 0, "people": {}}
			order.append(key)
		var g: Dictionary = groups[key]
		# one line per person: their worst (the first, since the list is ranked) stands for them
		var pk := int(c.who)
		if pk >= 0 and g.people.has(pk):
			continue
		if pk >= 0:
			g.people[pk] = true
		if g.cases.size() < GROUP_CASES:
			g.cases.append(c)
		else:
			g.more = int(g.more) + 1
	var out := []
	for key in order:
		if out.size() >= most:
			break
		var g: Dictionary = groups[key]
		g.erase("people")
		out.append(g)
	if not out.is_empty():
		out[-1]["left_out"] = maxi(0, order.size() - out.size())
	return out


## How many households or places in the reading are left out by `top` (0 if none).
static func left_out(groups: Array) -> int:
	return 0 if groups.is_empty() else int(groups[-1].get("left_out", 0))


# --- what the reader knows of ------------------------------------------------------------------

## 2: close (household, a bond, in sight), 1: heard of (regard, word, a healer's reach), 0: not.
static func _knows(world, by, by_home: String, at: Vector2i, e, heard: Dictionary, reach: int) -> int:
	if by_home != "" and Places.home_id(world, e) == by_home:
		return 2
	if e.tier == 1 and by.tier == 1 and e.pos != null and by.pos != null and _dist(by.pos, e.pos) <= SIGHT:
		return 2
	if not Social.bonds_between(world, by.id, e.id).is_empty():
		return 2
	if Social.opinion(world, by.id, e.id) >= KNOW_REGARD or Social.opinion(world, e.id, by.id) >= KNOW_REGARD:
		return 1
	if heard.has(e.id):
		return 1
	if reach >= 0 and _dist(at, where(world, e)) <= reach:
		return 1
	return 0


static func _knows_place(world, by, at: Vector2i, pid: String, members: Array, heard: Dictionary) -> bool:
	if heard.has(pid):
		return true
	var area := Places.area(world, pid)
	if by.pos != null and area.grow(SIGHT).has_point(by.pos):
		return true
	for m in members:
		if Social.opinion(world, m.id, by.id) >= KNOW_REGARD or Social.opinion(world, by.id, m.id) >= KNOW_REGARD \
				or not Social.bonds_between(world, by.id, m.id).is_empty():
			return true
	return false


## What `by` has heard: the people a piece of news is about, and the places with trouble.
static func _heard(world, by) -> Dictionary:
	var out := {}
	var News = Lazy.l("res://sim/systems/news.gd")
	for it in News.carried(world, by):
		var k := String(it.get("k", ""))
		if k in ["fell_ill", "died", "raided"] and int(it.get("a", -1)) >= 0:
			out[int(it.a)] = true
		if k in ["store_empty", "band", "raided", "outbreak", "greedy", "pursuers", "wolves"] and String(it.get("p", "")) != "":
			out[String(it.p)] = true
	return out


# --- small readings -----------------------------------------------------------------------------

## Where someone is for the reading: their tile in the bubble, else the middle of home.
static func where(world, e) -> Vector2i:
	if e.tier == 1 and e.pos != null:
		return e.pos
	var home := Places.home_id(world, e)
	if home != "" and not Places.is_group_home(home):
		return Places.area(world, home).get_center()
	return e.pos if e.pos != null else Vector2i(-1, -1)


static func _case_pos(world, c: Dictionary) -> Vector2i:
	if c.has("at") and int(c.at[0]) >= 0:
		return Vector2i(int(c.at[0]), int(c.at[1]))   # 0.57: a threat is where the trouble is
	var e = world.entities.get(int(c.get("who", -1)))
	if e != null:
		return where(world, e)
	if String(c.home) != "" and not Places.is_group_home(String(c.home)):
		return Places.area(world, String(c.home)).get_center()
	return Vector2i(-1, -1)


static func _dist(a: Vector2i, b: Vector2i) -> int:
	if a.x < 0 or b.x < 0:
		return 999
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _members(world, pid: String) -> Array:
	var out := []
	for o in Places.members(world, pid):
		if o.kind == "person" and o.alive and not o.ai.has("undead") and not o.ai.has("trader"):
			out.append(o)
	return out


static func _per_day(defs) -> float:
	return Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)


static func _food_in(defs, stacks: Array, prop := "nutrition") -> float:
	var per: Dictionary = Places.item_property(defs, prop)
	var n := 0.0
	for st in stacks:
		n += float(per.get(st.item, 0.0)) * int(st.qty)
	return n


static func _carried(defs, e, prop: String) -> int:
	var per: Dictionary = Places.item_property(defs, prop)
	var n := 0
	for st in e.inventory:
		if float(per.get(st.item, 0.0)) > 0.0:
			n += int(st.qty)
	return n


static func _fuel_carried(defs, e) -> int:
	var per: Dictionary = Places.item_property(defs, "fuel")
	var n := 0
	for st in e.inventory:
		if float(per.get(st.item, 0.0)) > 0.0:
			n += int(st.qty)
	return n


## Whether `e`'s home holds more than SPARE_FOOD_DAYS of `prop` a head.

static func _home_spare(world, defs, e, prop: String) -> bool:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return false
	var key := home + "|" + prop
	if memo != null and memo.has(key):
		return memo[key]
	var n: int = maxi(1, _members(world, home).size())
	var yes: bool = Places.food_at(world, defs, Places.area(world, home), prop) >= SPARE_FOOD_DAYS * _per_day(defs) * n
	if memo != null:
		memo[key] = yes
	return yes


## Diseases that spread, and who has them: {id: [sick people]}.
static func _contagious(world, defs) -> Dictionary:
	var out := {}
	for id in defs.ids("diseases"):
		if not bool(defs.get_def("diseases", id).get("contagious", false)):
			continue
		var sick := []
		for o in world.living_people():
			if o.alive and Disease.has(o, id):
				sick.append(o)
		if not sick.is_empty():
			out[id] = sick
	return out


## The buildings that keep a case treatable longer: [[their rect grown by 1, the effect]]
## (Buildings.beside's "treat_window", worked out once a reading rather than per person).
static func _infirmaries(world, defs) -> Array:
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	var out := []
	for s in world.structures:
		var v: float = Buildings.effect(defs, s.type, "treat_window")
		if v > 0.0:
			out.append([Buildings._rect(defs, s).grow(1), v])
	return out


## Disease.treat_mult for `e`, from the reading's infirmaries (the same answer).
static func _treat_mult(world, defs, e, inf: Array) -> float:
	if inf.is_empty():
		return 1.0
	if Lazy.l("res://sim/systems/buildings.gd").abstract(world, e):
		return Disease.treat_mult(world, defs, e)
	var best := 0.0
	for r in inf:
		if (r[0] as Rect2i).has_point(e.pos):
			best = maxf(best, float(r[1]))
	return maxf(1.0, best)


## Where trouble is: [the band camps' corners, the hostiles' tiles], once a reading.
static func _dangers(world) -> Array:
	var camps := []
	var hostile := []
	var mids := []   # 0.57: each camp's middle, where the case points
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.kind == "group":
			if not o.alive:
				continue   # 0.57: a band gone (the player's Greyfell band, all six dead on day 105: "camped near" for a month after)
			var camp: Rect2i = Groups.camp_rect(o)
			if camp.size != Vector2i.ZERO:
				camps.append(camp.position)
				mids.append(camp.get_center())
		elif o.alive and o.hostile and o.pos != null:
			hostile.append(o.pos)
	return [camps, hostile, mids]


## A place's trouble: a band camped near, or hostiles at hand. {what, n, x, y} or {}: x, y the
## nearest of them to the place (0.57, playtest: "Talk > Need says 'a band camped here', but when I
## go to that tile it's the middle of the homestead": the case stood at its place's middle, so
## the heading's "here" and its tiles and way pointed at the hearth, not at the camp).
static func _threat(area: Rect2i, dangers: Array) -> Dictionary:
	var near := area.grow(THREAT_NEAR)
	var close := area.grow(6)
	var mid := area.get_center()
	var bands := 0
	var hostile := 0
	var band_at := Vector2i(-1, -1)
	var foe_at := Vector2i(-1, -1)
	for i in dangers[0].size():
		var p: Vector2i = dangers[0][i]
		if near.has_point(p):
			bands += 1
			var c: Vector2i = dangers[2][i] if dangers.size() > 2 else p
			if band_at.x < 0 or _dist(mid, c) < _dist(mid, band_at):
				band_at = c
	for p in dangers[1]:
		if close.has_point(p):
			hostile += 1
			if foe_at.x < 0 or _dist(mid, p) < _dist(mid, foe_at):
				foe_at = p
	if bands > 0:
		return {"what": "band", "n": bands, "x": band_at.x, "y": band_at.y}
	if hostile > 0:
		return {"what": "hostile", "n": hostile, "x": foe_at.x, "y": foe_at.y}
	return {}


## In contact with a case of `disease_id` among `people` (0.50: Disease's own test went with
## contagion.gd's channels; the reading keeps the plain one): within a few tiles in the bubble,
## else the same home.
const CONTACT_TILES := 2
static func _in_contact(world, e, disease_id: String, people: Array) -> bool:
	var home := Places.home_id(world, e)
	for o in people:
		if o == e or not Disease.has(o, disease_id):
			continue
		if e.tier == 1 and o.tier == 1 and e.pos != null and o.pos != null:
			if maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) <= CONTACT_TILES:
				return true
		elif home != "" and Places.home_id(world, o) == home:
			return true
	return false
