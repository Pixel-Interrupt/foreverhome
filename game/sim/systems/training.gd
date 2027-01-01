extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.52: training buildings (playtest: "buildings that help train combat... do all of that";
## "make sure the buildings aren't buildable without examining or teaching or plans").
##
## How fighting skills grow, before and after. A blow struck in a fight is a sixth of an hour of
## practice of the method's skill (`Combat.PRACTICE_HOURS`: melee, ranged or magic, through
## `Work.grow_skill`, the same path a craft's hours take), so a fight teaches fast and costs
## blood; a lesson in melee or ranged is three times doing (`Sim.lesson`). Nothing else grew
## them. The two buildings here add the safe road between: practice at a craft's rate.
##
##  - **The training yard** (station `training_yard`) and **the archery butts** (station
##    `archery_butts`), data in `data/structures/training.json`, both `build.plan`-gated
##    (systems/plans.gd): taught, studied beside one standing, read from a written plan,
##    found in a ruin (the fallen watchtower, the hunters' lodge), bought from a far trader,
##    and known to Orrin (the yard) and Corbin (the butts) on the map.
##  - **Drilling** (processes with a `drill` block, `data/processes/training.json`): an hour
##    beside the building grows the process's skill by the hour, as any work does
##    (`Work._complete`), and the attribute it leans on (`Body.used`); no outputs, no blood,
##    no injury. It costs the needs its `costs` name (rest and water: hard work), and is
##    refused while one of them is already at a stage that saps strength (`refusal`), so
##    nobody drills themselves into collapse. The butts want a ranged weapon in hand (`weapon`).
##    It is not the household's work (no `Share` credit).
##  - **Lessons at the yard**: a lesson in a skill the building `serves` (melee at the yard,
##    ranged at the butts) counts its `lessons` effect over (x1.5), for a student standing by
##    it (`Sim.lesson`) or, between villagers (`Fellowship.give`), with one at their home. A
##    teacher beside a student who drills counts as teaching by doing too (`Sim._teach_tick`).
##  - **Villagers** (needs and intents): someone whose life's aim is a fighting skill drills
##    when there is nothing more pressing (`AI_SCORE`, as an aim's gathering), a guard of a
##    place keeping a watch more keenly (`GUARD_SCORE`), and someone who only leans that way a
##    spare hour (`FOCUS_SCORE`). By day, at a building of their own home's, in every tier:
##    AI goal `drill` (`act`), the hourly tier (`Tiers`, `spot`), the day step and tier 3
##    (`Chronicle._practise` at the full rate with one at home: `home_rate`).
##    0.53 (playtest: guards "drill harder while the village keeps a watch"): everyone on the watch's
##    rota (every fighter of the place but the player: Trouble.hour takes them in turn) drills
##    by day above the household's lesser chores and the lazy's idling, below every want, and the
##    day step and tier 3 give a guard's spare hours to drilling first. The watch is by night, so
##    the stores are never left for it.
##  - **The yard musters the defence** (0.53, `muster_mult`; playtest: "a training yard helps
##    defence"): in a clash decided by the numbers (Trouble.night_strength), each defender counts
##    x(1 + the building's `muster` effect) when a building at home serves the way they fight
##    (the yard melee, the butts ranged: `clash_method`, their best weapon's): so the help grows
##    with the share of defenders it drilled, never a switch, and a yard does nothing for archers.
##  - **Wanting one** (`want`, from `Buildings.want`): a place raided, or a band come against it,
##    in the last `TROUBLED_DAYS` (`ai.raided_at` on its place entity, stamped by `note_raided`
##    from `Trouble.clash` and `Raids._robbed`), a watch kept, or foes about, wants a yard; a
##    member set on mastering melee or ranged wants the building for it. Only a type someone
##    of the household knows the plan of (`Buildings.want`'s `pick`).
## State: `ai.raided_at` (a whole number) on a place entity. No format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clock := preload("res://sim/core/clock.gd")

const AI_SCORE := 0.2          # an aim at a fighting skill: as pursue_aim's gathering
const GUARD_SCORE := 0.28      # one on a place's watch rota while it keeps a watch (0.53: was 0.23, the top few only)
const FOCUS_SCORE := 0.12      # a spare hour at a fighting skill they lean to (AI.FOCUS_SCORE)
const TROUBLED_DAYS := 120     # a raid this recent leaves the place wanting a yard
const FIGHTING := ["melee", "ranged"]
const NONE := {}


# --- the data --------------------------------------------------------------------------------

static var _drills_defs = null
static var _drills := {}       # skill -> [process ids], listed order


## The drilling processes for a skill, in the data's order (fixed by the data).
static func drills_for(defs, skill: String) -> Array:
	if _drills_defs != defs:
		_drills = {}
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.has("drill"):
				var sk := String(d.get("skill", ""))
				if not _drills.has(sk):
					_drills[sk] = []
				_drills[sk].append(pid)
		_drills_defs = defs
	return _drills.get(skill, [])


static func is_drill(defs, pid: String) -> bool:
	return defs.get_def("processes", pid).has("drill")


## The station a drill wants ("" none).
static func station_of(defs, pid: String) -> String:
	return String(defs.get_def("processes", pid).get("requires", NONE).get("station", ""))


## Whether a structure kind is a station some drill wants.
static func drill_types(defs) -> Array:
	var out := []
	for id in defs.listed("structures"):
		var tags: Array = defs.get_def("structures", id).get("station_tags", [])
		for sk in FIGHTING:
			for pid in drills_for(defs, sk):
				if station_of(defs, pid) in tags and not id in out:
					out.append(id)
	return out


# --- drilling ---------------------------------------------------------------------------------

## "" if `e` may drill at `d` (a process definition) now, else why not (Work.check asks).
static func refusal(world, defs, e, d: Dictionary) -> String:
	var dr: Dictionary = d.get("drill", NONE)
	var kind := String(dr.get("weapon", ""))
	if kind != "" and Needs.carried_weapon(defs, e, kind).is_empty():
		return "Needs a %s weapon in hand: a bow or a sling." % kind if kind == "ranged" else "Needs a %s weapon in hand." % kind
	for c in dr.get("costs", []):
		var nd: Dictionary = defs.get_def("needs", String(c.need))
		var st: Dictionary = Needs.stage(nd, float(e.needs.get(String(c.need), 100.0)))
		if float(st.get("effects", NONE).get("capacity", 1.0)) < 1.0:
			return "Too %s to drill: see to that first." % String(st.get("label", "worn")).to_lower()
	return ""


## A round done (Work._complete): what it costs. The skill grows as any work's does.
static func drilled(world, defs, e, d: Dictionary) -> void:
	Lazy.l("res://sim/systems/undertakings.gd").drilled(world, e, float(d.labour_minutes))   # 1.6 (trade_projects): a season of drill, counted
	for c in d.get("drill", NONE).get("costs", []):
		var need := String(c.need)
		var nd: Dictionary = defs.get_def("needs", need)
		var before: float = float(e.needs.get(need, 100.0))
		var level := clampf(before - float(c.drain), 0.0, 100.0)
		e.needs[need] = level
		var was := Needs.stage(nd, before)
		var now := Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, e, need, was, now, nd)


## The drill building for `pid` at `e`'s home, or null (the first in the world's order).
static func station_at_home(world, defs, e, pid: String):
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return null
	var tag := station_of(defs, pid)
	for s in Places.in_area(world, home):
		if tag in defs.get_def("structures", s.type).get("station_tags", []):
			return s
	return null


## The fighting skill a villager would drill, and how keenly: [skill, score], or [] for none.
## An aim of melee or ranged; else a guard of a place keeping a watch (their better method);
## else a leaning (`ai.focus`).
static func _why(world, defs, e) -> Array:
	var g: Dictionary = e.ai.get("aim", NONE)
	if not g.is_empty() and String(g.get("skill", "")) in FIGHTING and defs.has("goals", String(g.get("id", ""))) \
			and String(defs.get_def("goals", String(g.id)).kind) in ["skill_level", "skill"]:
		return [String(g.skill), AI_SCORE]
	if guard(world, defs, e):
		return ["ranged" if Lazy.l("res://sim/systems/arms.gd").ranged_minded(e) else "melee", GUARD_SCORE]
	var f := String(e.ai.get("focus", ""))
	if f in FIGHTING:
		return [f, FOCUS_SCORE]
	return []


## Whether `e` is one of their place's guards: it keeps a watch, and they are on its rota (0.53:
## every fighter of the place but the player: Trouble.hour takes watch_count of them a night, in
## turn, so every one of them stands it).
static func guard(world, defs, e) -> bool:
	if e.id == world.pc:
		return false
	var place := Places.home_id(world, e)
	if place == "" or not Lazy.l("res://sim/systems/trouble.gd").keeps_watch(world, place):
		return false
	return Lazy.l("res://sim/systems/threat.gd").fighter(world, defs, e) > 0.0


## The AI's option to drill (`AI.choose`, by day, not the player): {name "drill", process,
## structure, score} or {}.
static func option(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break:
		return NONE
	var why := _why(world, defs, e)
	if why.is_empty():
		return NONE
	var skills: Array = [String(why[0])]
	if float(why[1]) == GUARD_SCORE:   # a guard drills at whichever the home has
		for sk in FIGHTING:
			if not sk in skills:
				skills.append(sk)
	for sk in skills:
		for pid in drills_for(defs, sk):
			var s = station_at_home(world, defs, e, pid)
			if s != null and refusal(world, defs, e, defs.get_def("processes", pid)) == "":
				return {"name": "drill", "process": pid, "structure": int(s.id), "score": float(why[1])}
	return NONE


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## The bubble's arm (AI.act): to the building, then a round.
static func act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var s = _structure(world, int(goal.get("structure", -1)))
	var pid := String(goal.get("process", ""))
	if s == null or pid == "":
		AI._idle(world, defs, e)
		return
	if not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		var spot := Places.beside(world, defs, s, e.pos)
		if spot.x >= 0:
			AI._walk(world, defs, e, spot)
		return
	AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})


## The hourly tier's spot to drill from (beside the building), or (-1, -1).
static func spot(world, defs, e, goal: Dictionary) -> Vector2i:
	var s = _structure(world, int(goal.get("structure", -1)))
	if s == null or e.pos == null:
		return Vector2i(-1, -1)
	return Places.beside(world, defs, s, e.pos)


## 0.53: a guard's skill to drill (their better way of fighting), or "" for one who isn't.
static func guard_skill(world, defs, e) -> String:
	if not guard(world, defs, e):
		return ""
	return "ranged" if Lazy.l("res://sim/systems/arms.gd").ranged_minded(e) else "melee"


## The day step and tier 3 (`Chronicle._practise`): how fast a fighting skill is honed at
## home against doing it: 1 with a drill building at home they could use (a ranged weapon for
## the butts), else 0 (the honing rate stands).
static func home_rate(world, defs, e, skill: String) -> float:
	for pid in drills_for(defs, skill):
		if station_at_home(world, defs, e, pid) == null:
			continue
		var kind := String(defs.get_def("processes", pid).drill.get("weapon", ""))
		if kind == "" or not Needs.carried_weapon(defs, e, kind).is_empty():
			return 1.0
	return 0.0


# --- lessons -----------------------------------------------------------------------------------

## How much more a lesson in `skill` counts for `student` (Sim.lesson; Fellowship.give with
## `at_home`): the best `lessons` effect of a building serving that skill beside them (at
## their home, away from the player or between villagers), else 1.
static func lesson_mult(world, defs, student, skill: String, at_home := false) -> float:
	if not skill in _lesson_skills(defs):
		return 1.0   # (no building helps lessons in it: a lesson ticks every 5 s, so not a scan of the map each)
	var B = Lazy.l("res://sim/systems/buildings.gd")
	if at_home:
		var best := 1.0
		for s in B.at_home(world, defs, Places.home_area(world, student), "lessons"):
			if B.serves(defs, s.type, skill):
				best = maxf(best, B.effect(defs, s.type, "lessons"))
		return best
	return maxf(1.0, B.beside(world, defs, student, "lessons", skill))


static var _lessons_defs = null
static var _lessons_for := []


## The skills some building's `lessons` effect serves (fixed by the data).
static func _lesson_skills(defs) -> Array:
	if _lessons_defs != defs:
		_lessons_for = []
		for id in defs.listed("structures"):
			var d: Dictionary = defs.get_def("structures", id)
			if float(d.get("effects", NONE).get("lessons", 0.0)) > 0.0:
				for sk in d.get("serves", []):
					if not sk in _lessons_for:
						_lessons_for.append(sk)
		_lessons_defs = defs
	return _lessons_for


# --- 0.53: the yard musters the defence --------------------------------------------------------

## The way `e` fights in a clash decided by the numbers, as Threat.fighter counts them: "ranged"
## when a ranged weapon carried hits harder than any melee one (or bare hands), "magic" when a
## bolt does, else "melee".
static func clash_method(defs, e) -> String:
	var best := 2.5   # (bare hands, a d4: Threat.UNARMED)
	var how := "melee"
	var w: Dictionary = Needs.carried_weapon(defs, e, "melee")
	if not w.is_empty() and w.has("weapon"):
		best = maxf(best, _avg(String(w.weapon.damage)))
	var r: Dictionary = Needs.carried_weapon(defs, e, "ranged")
	if not r.is_empty() and r.has("weapon") and _avg(String(r.weapon.damage)) > best:
		best = _avg(String(r.weapon.damage))
		how = "ranged"
	var bolt: Dictionary = Lazy.l("res://sim/systems/magic.gd").best_bolt(defs, e)
	if not bolt.is_empty() and _avg(String(bolt.effect.get("damage", "1d4"))) > best:
		how = "magic"
	return how


static func _avg(dice: String) -> float:
	return Lazy.l("res://sim/systems/threat.gd")._avg(dice)


## The best `muster` effect at `place` for each fighting skill a building there serves:
## {skill: effect}, {} with none (Trouble.night_strength, once a clash).
static func musters(world, defs, place: String) -> Dictionary:
	var out := {}
	var B = Lazy.l("res://sim/systems/buildings.gd")
	for s in B.at_home(world, defs, Places.area(world, place), "muster"):
		for sk in FIGHTING:
			if B.serves(defs, s.type, sk):
				out[sk] = maxf(float(out.get(sk, 0.0)), B.effect(defs, s.type, "muster"))
	return out


## What one defender counts for over their worth, by the buildings at home (`musters`).
static func muster_mult(defs, m: Dictionary, e) -> float:
	if m.is_empty():
		return 1.0
	return 1.0 + float(m.get(clash_method(defs, e), 0.0))


# --- wanting one -------------------------------------------------------------------------------

## A raid on a place, or a band come against it (Trouble.clash, Raids._robbed).
static func note_raided(world, place: String) -> void:
	var pe = Lazy.l("res://sim/systems/trouble.gd").place_entity(world, place)
	if pe != null:
		pe.ai["raided_at"] = world.time


## Raided lately, a watch kept, or foes about.
static func troubled(world, place: String) -> bool:
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var pe = Trouble.place_entity(world, place)
	if pe == null:
		return false
	if pe.ai.has("raided_at") and world.time - int(pe.ai.raided_at) <= TROUBLED_DAYS * Clock.DAY:
		return true
	if Trouble.keeps_watch(world, place):
		return true
	return not pe.ai.get("story", NONE).get("foes", []).is_empty()


## The drill buildings a household wants, most wanted first (Buildings.want picks the first
## whose plan one of them knows and that isn't at home): the yard when troubled, and the
## building for a fighting skill one of them is set on mastering.
static func wanted(world, defs, place: String, home: Rect2i, people: Array) -> Array:
	var have := {}
	for s in Places.in_area(world, home):
		for t in defs.get_def("structures", s.type).get("station_tags", []):
			have[t] = true
	var out := []
	var add := func(skill: String) -> void:
		for pid in drills_for(defs, skill):
			var tag := station_of(defs, pid)
			if have.has(tag):
				return
			for id in defs.listed("structures"):
				if tag in defs.get_def("structures", id).get("station_tags", []) and not id in out:
					out.append(id)
					return
	if troubled(world, place):
		add.call("melee")
	for o in people:
		var g: Dictionary = o.ai.get("aim", NONE)
		if String(g.get("skill", "")) in FIGHTING and defs.has("goals", String(g.get("id", ""))) \
				and String(defs.get_def("goals", String(g.id)).kind) in ["skill_level", "skill"]:
			add.call(String(g.skill))
	return out


# --- words -------------------------------------------------------------------------------------

## What a drill building is for, a line ("" for any other): Buildings.purpose.
static func purpose(defs, type: String) -> String:
	var d: Dictionary = defs.get_def("structures", type)
	var tags: Array = d.get("station_tags", [])
	var bits := PackedStringArray()
	for sk in FIGHTING:
		for pid in drills_for(defs, sk):
			if not station_of(defs, pid) in tags:
				continue
			var pd: Dictionary = defs.get_def("processes", pid)
			var kind := String(pd.drill.get("weapon", ""))
			bits.append("%s beside it (Do): %s practice an hour at a time, as fast as a craft and safe, but tiring%s" % [
					String(pd.label), String(defs.get_def("skills", sk).label).to_lower(),
					" (a bow or a sling in hand)" if kind == "ranged" else ""])
	var m := float(d.get("effects", NONE).get("lessons", 0.0))
	if m > 1.0:
		var sk := PackedStringArray()
		for s in d.get("serves", []):
			sk.append(String(defs.get_def("skills", s).label).to_lower())
		bits.append("a lesson in %s taken here counts %s" % [Words.or_list(sk), "half as much again" if absf(m - 1.5) < 0.01 else "x%.1f" % m])
	return "; ".join(bits)
