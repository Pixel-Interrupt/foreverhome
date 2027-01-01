extends RefCounted
## 1.6 (teaching_regard; the designer: "Does teaching people skills and recipes improve your rep with them? If not, should it? Maybe based on
## what the village needs? No rep for teaching forge to forest oaksingers but some for traders etc"): what somebody thinks of
## whoever taught them something they didn't know.
##
## `worth` (0 to MOST, once, the moment it is learned) is
##   what kind of thing it is (KIND: a skill or a spell over a recipe or a plan)
##   x how few at home know it (SCARCE: nobody, one, more)
##   x how much home would use it (`use`: 1, more by how given its people are to the ways it belongs to, up to NEEDED; and NEEDED when
##     they need it now, somebody sick and no healer; half way there for want of a smith),
## and nothing for what is against home's ways (`against`: the forge to people of magic who work no iron, magic to those who
## won't have it), nor for the hollow art. Villagers' lessons to each other by the same measure. Nothing here says who teaches
## or learns: Fellowship and Tutor do.
##
## Driven by: Esteem, the teacher's (what others think of them is most of it). Over-optimised: the third healer of a village
## is worth little to it, so somebody teaching one thing to everybody is soon thanked with a nod.
## Ties and cost: Knowledge, Magic, Fellowship, Tutor, Bent's themes, covenants, and Regard's reasons. Read once a thing learned, and by
## the Talk sheet's rows.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const BENT := "res://sim/systems/bent.gd"
const KNOWLEDGE := "res://sim/systems/knowledge.gd"

const KIND := {"skill": 5.0, "spell": 5.0, "plan": 3.0}
const SCARCE := [1.5, 1.0, 0.5]
const NEEDED := 2.0
const HANDY := 0.5
const MOST := 15.0
const LESSON := 1.0           # and an hour or more at a thing they know, or don't have yet
const HOLDS := 0.5            # a skill belongs to a theme that gives it this much weight
const NONE := {}


## What `student` would think of whoever taught them `key` ("skill:x", "spell:x", or "plan:<knowledge key>").
static func worth(world, defs, student, key: String) -> float:
	var kind := key.get_slice(":", 0)
	if not KIND.has(kind) or student == null:
		return 0.0
	var what := key.substr(kind.length() + 1)
	if kind == "spell" and Lazy.l("res://sim/systems/tutor.gd")._is_dark(defs, what):
		return 0.0
	var home := Places.home_id(world, student)
	var lived: bool = home != "" and world.place_ids.has(home) and not Places.is_group_home(home)
	if lived and against(world, defs, home, kind, what):
		return 0.0
	var knew := 0
	if home != "":
		for o in Places.members(world, home):
			if o != student and o.kind == "person" and o.alive and _knows(world, defs, o, kind, what):
				knew += 1
	return minf(MOST, float(KIND[kind]) * float(SCARCE[mini(knew, SCARCE.size() - 1)]) * (use(world, defs, home, kind, what) if lived else 1.0))


static func _knows(world, defs, o, kind: String, what: String) -> bool:
	match kind:
		"skill":
			return float(o.skills.get(what, 0.0)) >= 1.0
		"spell":
			return what in o.spells
	return Lazy.l(KNOWLEDGE).knows(world, defs, o, what)


## The skill a thing is done by: itself, a spell's, or a recipe's or plan's own ("" for none).
static func skill_of(defs, kind: String, what: String) -> String:
	match kind:
		"skill":
			return what
		"spell":
			return "magic"
	var K = Lazy.l(KNOWLEDGE)
	var key: String = K.normal(what)
	var set_of := "structures" if key.begins_with(K.STRUCTURE) else "processes"
	return String(defs.get_def(set_of, K.id_of(key)).get("skill", "")) if defs.has(set_of, K.id_of(key)) else ""


## The themes a thing belongs to: those that hold its skill (HOLDS), or whose building it is.
static func _themes(defs, kind: String, what: String) -> Array:
	var sk := skill_of(defs, kind, what)
	var built := ""
	if kind == "plan":
		var K = Lazy.l(KNOWLEDGE)
		built = K.id_of(K.normal(what)) if String(K.normal(what)).begins_with(K.STRUCTURE) else ""
	var out := []
	for t in defs.config.get("themes", NONE).get("list", []):
		if built != "" and built in t.get("buildings", []) or built == "" and sk != "" and float(t.get("skills", NONE).get(sk, 0.0)) >= HOLDS:
			out.append(String(t.id))
	return out


## Whether `pid` wants nothing of it: a building against its ways, a covenant it breaks, or a skill whose every theme is one
## its people are set against (as Bent weighs a building).
static func against(world, defs, pid: String, kind: String, what: String) -> bool:
	var Bent = Lazy.l(BENT)
	var sk := skill_of(defs, kind, what)
	var c: Dictionary = Bent.cfg(defs)
	if sk == "magic" and not c.is_empty() and Bent.hostility(world, defs, pid) >= float(c.hostile.no_spells_from):
		return true
	if sk == "smithing" and Lazy.l("res://sim/systems/covenant.gd").of(world, pid) == "no_iron":
		return true
	var K = Lazy.l(KNOWLEDGE)
	if kind == "plan" and String(K.normal(what)).begins_with(K.STRUCTURE):
		return Bent.against(world, defs, pid, K.id_of(K.normal(what)))
	var of := _themes(defs, kind, what)
	return not of.is_empty() and of.all(func(th): return Bent.theme_against(world, defs, pid, th))


static func use(world, defs, pid: String, kind: String, what: String) -> float:
	var sk := skill_of(defs, kind, what)
	var most := 0.0
	if kind == "skill":
		var why := String(Lazy.l("res://sim/systems/fellowship.gd").village_needs(world, defs, pid).get(sk, ""))
		if why == "sick":
			return NEEDED
		most = HANDY if why != "" else 0.0   # (no smith: handy to anybody, and more to miners)
	for th in _themes(defs, kind, what):
		most = maxf(most, Lazy.l(BENT).strength(world, defs, pid, th))
	return 1.0 + (NEEDED - 1.0) * clampf(most, 0.0, 1.0)


## `student` has just learned `key` from `teacher_id` (Knowledge, Magic, and the lessons, before their event is recorded): what it is worth, given,
## and put in the event's data (`w`) for Regard to say.
static func learned(world, defs, student, teacher_id: int, key: String, data: Dictionary) -> void:
	if teacher_id < 0 or student == null or student.id == teacher_id or student.id == world.pc:
		return
	var v := roundf(worth(world, defs, student, key))
	if v <= 0.0:
		return
	data["w"] = int(v)
	Social.shift(world, student.id, teacher_id, v)
