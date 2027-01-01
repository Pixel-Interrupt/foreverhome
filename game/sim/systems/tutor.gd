extends RefCounted
## 0.82 Magic Expansion: offering to teach (the designer, 2026-12-06: "upskill my village"). Until now
## the player only asked to be taught (Requests `teach`, `teach_spell`, ...) and villagers taught each
## other through Fellowship's lessons. Now the player offers, from a folded group on the Talk sheet
## (`options`), only what they can teach and the other lacks, never "already knows":
##   - a skill they don't have at all (a taught one not unlocked; any other below level 1);
##   - magic itself (the taught skill), listed first;
##   - a plan: a building or a craft (Knowledge keys);
##   - a spell they could take on now (Magic.can_learn: magic known, its tree, its level);
##   - dark magic: the dark art (and Raise thrall to someone who knows the art).
## An offer is taken by regard and honour as every request is: an honour roll on what they think of
## the player (Social.honour_chance); a spell's lasting price only on the word of someone they trust
## (Fellowship.SPELL_TRUST, as villagers take spells); magic and spells never where the village wants
## none of it (Bent.teaches_spells). Turned down, they're not asked the same again for OFFER_REST.
## Dark magic: never by a follower of the Quiet (its taboo) or in a village against magic; otherwise
## only from someone they think very well of (Dark.TEACH_OPINION), and even then by half the honour
## roll. A refusal drops their regard through the floor (DARK_SPURN) and is remembered
## (`ai.spurned_dark`: they won't hear of it again; event `spurned_dark`, in the history).
## Taken, the offer is a lesson with the player as teacher: the player's action `tutor` {student,
## skill, c} with `c` the same promise dict a teacher's commit holds ({kind teach, for, skill,
## spell|plan, left}), run through Sim.lesson (the same hours, the same unlocking, the same learn
## price paid by the student) while the student stands with them (their `chat` with the player) and
## time runs. It ends when the hours are in, the thing is known, or either walks off; a "taught" event.
## Cost: nothing a tick unless the player is teaching; the Talk sheet's list once a sheet.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")

const OFFER_REST := Clock.DAY        # a refused offer of the same thing isn't heard again for this long
const DARK_SPURN := 60.0             # what a refused offer of dark magic costs in their regard
const DARK_TAKE := 0.5               # dark magic: the honour roll, x this
const SKILL_HOURS := 4.0             # a skill's lesson (as a lesson asked for: Requests.PROMISE_HOURS)
const KNOWLEDGE := "res://sim/systems/knowledge.gd"
const FELLOWSHIP := "res://sim/systems/fellowship.gd"
const BENT := "res://sim/systems/bent.gd"
const GODS := "res://sim/systems/gods.gd"
const NONE := {}


## What `pc` could offer to teach `target`: [[key, label, why, kind], ...] in order (magic, skills,
## spells, plans, dark magic). `why` is "" or why not now (asleep, said no today, regard short).
## `kind`: "skill", "magic", "spell", "plan", "dark".
static func options(world, defs, pc, target) -> Array:
	var out := []
	if target == null or target == pc or target.kind != "person" or not target.alive or target.ai.has("undead"):
		return out
	var free: String = Lazy.l("res://sim/systems/requests.gd")._availability(pc, target)
	if free == "" and pc.action != null and String(pc.action.type) == "tutor":
		free = "You are teaching %s now." % ("them" if int(pc.action.get("student", -1)) == target.id else String(world.entities[int(pc.action.student)].name))
	var skills := []
	for sk in defs.listed("skills"):
		var d: Dictionary = defs.get_def("skills", sk)
		var mine := float(pc.skills.get(sk, 0.0))
		if mine < 1.0 or not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
			continue
		var label := String(d.label).to_lower()
		var floor_why := level_why(defs, pc, sk)   # 0.86: level TEACH_LEVEL to teach a skill at all
		if _lacks_skill(defs, target, sk):
			# 0.86: a skill unlocked by hours taught says how far along they are (as asking to be taught does)
			var words := teach_words(defs, sk, String(target.name))   # 0.92.1: "Teach Brida the craft of magic"
			if bool(d.get("taught_gated", false)):
				words += " (%d of %d hours)" % [int(floor(float(target.learning.get(sk, 0.0)))), int(d.get("teaching_hours_to_unlock", 0))]
			var why: String = floor_why if floor_why != "" else _why(world, defs, pc, target, "skill:" + sk, free)
			if sk == Magic.SKILL:
				out.append(["skill:" + sk, words, why, "magic"])
			else:
				skills.append(["skill:" + sk, words, why, "skill"])
		elif mine > float(target.skills.get(sk, 0.0)):
			# 0.86: a skill they have: a lesson that raises it, while the teacher is the better at it
			skills.append([IMPROVE + sk, improve_words(defs, sk, String(target.name)), floor_why if floor_why != "" else _why(world, defs, pc, target, IMPROVE + sk, free), "improve"])
	out.append_array(skills)
	var dark := []
	var spells_later := []   # 0.91: spells the student could be taught once they know magic, shown greyed
	for sp in Magic.known(pc):
		var sd: Dictionary = defs.get_def("spells", sp)
		if Magic.knows(target, sp):
			continue
		if Magic.can_learn(defs, target, sp) != "":
			if not target.skills.has(Magic.SKILL) and not _is_dark(defs, sp) and _spell_ok_but_magic(defs, target, sp):
				spells_later.append(["spell:" + sp, "Teach %s" % String(sd.label).to_lower(), "Once they know magic.", "spell"])
			continue
		if _is_dark(defs, sp):
			if sd.get("requires_art", false) and Dark.art_of(defs, target) == "":
				continue
			dark.append(["spell:" + sp, "Offer to teach %s" % ("the hollow art" if Dark.is_art(defs, sp) else String(sd.label).to_lower()), _why(world, defs, pc, target, "spell:" + sp, free), "dark"])
			continue
		out.append(["spell:" + sp, "Offer to teach %s (%s)" % [String(sd.label).to_lower(), Magic.learn_words(defs, sp, true)], _why(world, defs, pc, target, "spell:" + sp, free), "spell"])
	out.append_array(spells_later)
	var Knowledge = Lazy.l(KNOWLEDGE)
	for k in Knowledge.teachable(defs, pc, target):
		var key := String(k)
		var label := ("Offer to show how %s is built" % Knowledge.thing_words(defs, key)) if key.begins_with(Knowledge.STRUCTURE) else ("Offer to show how to make %s" % Knowledge.thing_words(defs, key))
		out.append(["plan:" + key, label, _why(world, defs, pc, target, "plan:" + key, free), "plan"])
	out.append_array(dark)
	return out


## 0.91 (the designer: "Teach rows: 'Teach how to use magic' when they don't know the skill, 'Improve
## their skill with magic' when they do. ALL skills"). 0.92.1 (the designer: "a teach verb per skill"):
## each skill its own words, with the student's name, to teach it ([0]) and to improve it ([1]); short
## enough for a button. A skill not listed: "Teach <name> <skill>" / "Improve <name>'s <skill>".
const TEACH_AS := {
		"magic": ["Teach %s the craft of magic", "Deepen %s's craft of magic"],
		"medicine": ["Show %s how to tend the sick", "Sharpen %s's healing hands"],
		"smithing": ["Show %s the forge's work", "Hone %s's work at the forge"],
		"foraging": ["Show %s what's good to gather", "Sharpen %s's eye for forage"],
		"cooking": ["Teach %s to cook", "Hone %s's cooking"],
		"construction": ["Show %s how to build", "Hone %s's building"],
		"crafting": ["Teach %s a craft of the hands", "Hone %s's handiwork"],
		"hunting": ["Take %s out hunting", "Hone %s's hunting"],
		"melee": ["Train %s with a blade", "Spar with %s"],
		"ranged": ["Train %s with a bow", "Shoot at marks with %s"],
		"social": ["Teach %s to talk people round", "Polish %s's way with words"],
		"farming": ["Show %s the fields", "Work the fields with %s"],
		"animal_handling": ["Show %s how to handle beasts", "Hone %s's way with beasts"],
		"calligraphy": ["Teach %s to write", "Steady %s's hand at writing"],
		"oaksinging": ["Teach %s to sing the oak", "Deepen %s's oaksong"],
}

static func _skill_word(defs, sk: String) -> String:
	return String(defs.get_def("skills", sk).get("label", sk)).to_lower()


## The words to teach skill `sk` to `who` (their name; "them" when there is none).
static func teach_words(defs, sk: String, who := "them") -> String:
	if TEACH_AS.has(sk):
		return String(TEACH_AS[sk][0]) % who
	return "Teach %s %s" % [who, _skill_word(defs, sk)]

const HOLLOW_WARNING := "You can never unlearn it. Every god holds it taboo: no god will have you, and whatever god you follow now leaves you."


## The words to improve `who`'s skill `sk` (a lesson that raises it).
static func improve_words(defs, sk: String, who := "them") -> String:
	if TEACH_AS.has(sk):
		return String(TEACH_AS[sk][1]) % who
	return "Improve %s's %s" % [who, _skill_word(defs, sk)]


## 0.91: whether `sp` is refused `student` only for want of magic (Magic.can_learn's first rule): no
## spells it builds on missing, no level of magic beyond knowing it.
static func _spell_ok_but_magic(defs, student, sp: String) -> bool:
	return Magic.unmet(defs, student, sp).is_empty() and Magic.min_magic(defs, sp) <= 1


## 0.86 (the designer): the player teaches a skill, or improves one, from TEACH_LEVEL in it (whole
## levels, as the Skills card shows them): "" if they may, else why not. Spells and plans keep their
## own rules; villagers' lessons (Fellowship, Requests) are as they were.
const TEACH_LEVEL := 20
const IMPROVE := "improve:"   # an offer to raise a skill the student has: "improve:<skill>"

static func level_why(defs, pc, sk: String) -> String:
	if int(floor(float(pc.skills.get(sk, 0.0)))) >= TEACH_LEVEL:
		return ""
	return "You need level %d in %s to teach it." % [TEACH_LEVEL, String(defs.get_def("skills", sk).get("label", sk)).to_lower()]


## Whether `target` hasn't the skill at all: a taught one not unlocked, any other under level 1.
static func _lacks_skill(defs, target, sk: String) -> bool:
	if bool(defs.get_def("skills", sk).get("taught_gated", false)):
		return not target.skills.has(sk)
	return float(target.skills.get(sk, 0.0)) < 1.0


static func _is_dark(defs, spell: String) -> bool:
	return Dark.is_art(defs, spell) or bool(defs.get_def("spells", spell).get("requires_art", false))


## Why the offer can't be made now ("" if it can: then it's down to their answer).
static func _why(world, defs, pc, target, key: String, free: String) -> String:
	if free != "":
		return free
	if world.time - int(target.ai.get("offered", NONE).get(key, -OFFER_REST)) < OFFER_REST:
		return "%s said no to that today. Offer again another day." % target.name
	if key.begins_with("spell:") and _is_dark(defs, key.substr(6)):
		if target.ai.has("spurned_dark"):
			return "%s wants nothing of the hollow arts, and remembers you offered." % target.name
		return ""   # (they may refuse: the row says what that costs)
	if key.begins_with("spell:"):
		var regard := Social.opinion(world, target.id, pc.id)
		var trust: float = Lazy.l(FELLOWSHIP).SPELL_TRUST
		if regard < trust:
			return "%s would take on a spell's lasting price only from someone they trust (regard %d, needs %d)." % [target.name, roundi(regard), int(trust)]
	return ""


## The `offer_teach` command: "" when it was answered (agreed or not: a reply event), else why not.
static func offer(world, defs, pc, target, key: String) -> String:
	if target == null or target.kind != "person" or target == pc:
		return "Offer to teach whom?"
	if pc.pos == null or target.pos == null or (target.pos - pc.pos).length() > 1.5:
		return "Go up to %s first." % target.name
	var row: Array = []
	for o in options(world, defs, pc, target):
		if String(o[0]) == key:
			row = o
	if row.is_empty():
		return "You can't teach %s that." % target.name
	if String(row[2]) != "":
		return String(row[2])
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	var kind := String(row[3])
	var regard := Social.opinion(world, target.id, pc.id)
	var spell := key.substr(6) if key.begins_with("spell:") else ""
	if kind == "dark":
		var no := ""
		if Lazy.l(GODS).of(target) == "quiet":
			no = "the Quiet forbids it"
		elif not Lazy.l(BENT).teaches_spells(world, defs, target):
			no = "their village wants nothing of magic"
		elif regard < Dark.TEACH_OPINION or world.rng.randf() >= Social.honour_chance(world, target.id, pc.id) * DARK_TAKE:
			no = "they want nothing of it"
		if no != "":
			Social.shift(world, target.id, pc.id, -DARK_SPURN)
			for b in Social.bonds_between(world, target.id, pc.id):
				Social.check_breaks(world, defs, b)
			target.ai["spurned_dark"] = 1
			world.record("spurned_dark", [target.id, pc.id], {"spell": spell, "why": no}, true)
			return Requests._reply(world, target, pc, "declined", "%s recoils: %s, and %s will not forget you asked." % [target.name, no, target.name])
	elif (kind == "magic" or kind == "spell" or key == IMPROVE + Magic.SKILL) and not Lazy.l(BENT).teaches_spells(world, defs, target):
		_refused(world, target, key)
		return Requests._reply(world, target, pc, "declined", "%s: \"Not here. We want nothing of magic.\"" % target.name)
	elif world.rng.randf() >= Social.honour_chance(world, target.id, pc.id):
		_refused(world, target, key)
		return Requests._reply(world, target, pc, "declined", "%s thanks you, but not now." % target.name)
	_begin(world, defs, pc, target, key)
	if key.begins_with(IMPROVE):
		return Requests._reply(world, target, pc, "agreed", "%s will work at %s with you: stay close and talk." % [target.name, what_words(defs, key)])
	return Requests._reply(world, target, pc, "agreed", "%s will learn %s from you: stay close and talk." % [target.name, what_words(defs, key)])


static func _refused(world, target, key: String) -> void:
	var o: Dictionary = target.ai.get("offered", {})
	o[key] = world.time
	target.ai["offered"] = o


## "magic", "firebolt", "how a stone house is built", "how to make charcoal".
static func what_words(defs, key: String) -> String:
	var rest := key.substr(key.find(":") + 1)
	if key.begins_with("skill:") or key.begins_with(IMPROVE):
		return String(defs.get_def("skills", rest).get("label", rest)).to_lower()
	if key.begins_with("spell:"):
		return "the hollow art" if Dark.is_art(defs, rest) else String(defs.get_def("spells", rest).get("label", rest)).to_lower()
	var Knowledge = Lazy.l(KNOWLEDGE)
	return ("how %s is built" if rest.begins_with(Knowledge.STRUCTURE) else "how to make %s") % Knowledge.thing_words(defs, rest)


## 0.86 (playtest: teaching a building plan "the button says 4 h, the timer says 8, and it takes 4"):
## the hours a lesson of `key` takes, the truth of it: a spell's or a plan's (or recipe's) lesson hours
## less what `student` has had of it already (null: all of them); a skill's, SKILL_HOURS. The row's
## chip, the timer and the lesson's own end all read it.
static func lesson_hours(world, defs, student, key: String) -> float:
	var rest := key.substr(key.find(":") + 1)
	if key.begins_with("spell:"):
		return maxf(0.25, Magic.LESSON_HOURS * (1.0 - (Magic.lesson_progress(student, rest) if student != null else 0.0)))
	if key.begins_with("plan:"):
		var K = Lazy.l(KNOWLEDGE)
		return maxf(0.25, K.LESSON_HOURS * (1.0 - (K.lesson_progress(student, rest) if student != null else 0.0)))
	# 0.91 (the designer: "after teaching Briony magic there were no buttons to teach her spells": the
	# lesson was SKILL_HOURS and magic wants 30, so she was taught 4 of them and didn't know it): a gated
	# skill they haven't got is taught to the end, the hours it still wants (their leaning counted)
	if key.begins_with("skill:") and student != null and defs.has("skills", rest) and bool(defs.get_def("skills", rest).get("taught_gated", false)) \
			and not student.skills.has(rest):
		var want := float(defs.get_def("skills", rest).get("teaching_hours_to_unlock", SKILL_HOURS)) - float(student.learning.get(rest, 0.0))
		return maxf(0.25, want / maxf(0.1, Lazy.l("res://sim/systems/leanings.gd").mult(student, rest)))
	return SKILL_HOURS


## The lesson begins: the player's `tutor` action holding the promise (Sim.lesson reads it), the student
## standing with them (a chat with the player, for as long).
static func _begin(world, defs, pc, target, key: String) -> void:
	var rest := key.substr(key.find(":") + 1)
	var c := {"kind": "teach", "for": target.id, "since": world.time}
	var hours := lesson_hours(world, defs, target, key) if key.begins_with("skill:") else SKILL_HOURS   # 0.91: a gated skill to the end
	var sk := rest
	if key.begins_with("spell:"):
		c["spell"] = rest
		sk = Magic.SKILL
		hours = lesson_hours(world, defs, target, key)   # 0.86: the lesson's own hours (was the promise's, longer than it takes)
	elif key.begins_with("plan:"):
		var Knowledge = Lazy.l(KNOWLEDGE)
		c["plan"] = rest
		hours = lesson_hours(world, defs, target, key)   # 0.86: the lesson's own hours (it was 8, the lesson 4)
		if rest.begins_with(Knowledge.STRUCTURE):
			sk = String(defs.get_def("structures", Knowledge.id_of(rest)).get("build", {}).get("skill", "construction"))
		else:
			var rsk := String(defs.get_def("processes", Knowledge.id_of(rest)).get("skill", "crafting"))
			sk = rsk if rsk != "" else "crafting"
	c["skill"] = sk
	c["left"] = int(hours * Clock.HOUR)
	c["until"] = world.time + int(c.left)
	pc.action = {"type": "tutor", "student": target.id, "skill": sk, "key": key, "c": c, "since": world.time}
	target.action = {"type": "chat", "with": pc.id, "since": world.time, "until": int(c.until), "lead": false}
	target.ai["next_think"] = int(c.until)


## A tick of the player's teaching (Sim's actions): the lesson's hours while the student is beside them
## and awake; over when the hours are in, the thing is known, or either has gone.
static func tick(world, defs, e, tick_s: int) -> void:
	var a: Dictionary = e.action
	var c: Dictionary = a.get("c", NONE)
	var student = world.entities.get(int(a.get("student", -1)))
	if c.is_empty() or student == null or not student.alive or int(c.get("left", 0)) <= 0 or student.pos == null or e.pos == null \
			or (student.pos - e.pos).length() > 1.5 or student.action == null or String(student.action.type) != "chat" \
			or (world.time % 600 == 0 and not Lazy.l("res://sim/systems/breaks.gd").survival_met(defs, student)):   # (a need that saps them sends them off)
		end(world, e, "")
		return
	c["left"] = int(c.left) - tick_s
	c["until"] = world.time + maxi(0, int(c.left))
	var Sim = Lazy.l("res://sim/sim.gd")
	Sim.lesson(world, defs, e, student, c, float(tick_s) / Clock.HOUR * (Sim.LESSON_BY_DOING if Sim.chatting_counts(String(a.get("skill", ""))) else 1.0))   # 1.1: the student's chat is a Social lesson's practice

	if e.action == null or not lacks(world, defs, student, String(a.get("key", "")), e) or int(c.left) <= 0:
		end(world, e, String(a.get("key", "")), a)


## Whether `student` still lacks what `key` teaches.
## 0.86: an improving lesson (`IMPROVE`) goes on while the student is below `teacher` in it (its hours).
static func lacks(world, defs, student, key: String, teacher = null) -> bool:
	var rest := key.substr(key.find(":") + 1)
	if key.begins_with(IMPROVE):
		return teacher == null or float(student.skills.get(rest, 0.0)) < float(teacher.skills.get(rest, 0.0))
	if key.begins_with("skill:"):
		return bool(defs.get_def("skills", rest).get("taught_gated", false)) and not student.skills.has(rest) \
				or (not bool(defs.get_def("skills", rest).get("taught_gated", false)) and float(student.skills.get(rest, 0.0)) < 1.0)
	if key.begins_with("spell:"):
		return not Magic.knows(student, rest)
	return not Lazy.l(KNOWLEDGE).knows(world, defs, student, rest)


## The lesson ends: the player free, the student back to their own day; a "taught" event for the hours given.
static func end(world, e, key: String, a := {}) -> void:
	if a.is_empty() and e.action != null and String(e.action.type) == "tutor":
		a = e.action
	var student = world.entities.get(int(a.get("student", -1)))
	if e.action != null and String(e.action.type) == "tutor":
		e.action = null
	if student != null and student.action != null and String(student.action.type) == "chat" and int(student.action.get("with", -1)) == e.id:
		student.action = null
		student.ai["next_think"] = 0
	if student == null or a.is_empty():
		return
	key = String(a.get("key", key))
	var data := {"hours": snappedf(maxf(0.0, float(world.time - int(a.get("since", world.time))) / Clock.HOUR), 0.1), "offered": 1}
	var rest := key.substr(key.find(":") + 1)
	if key.begins_with("spell:"):
		data["spell"] = rest
	elif key.begins_with("plan:"):
		data["key"] = rest
	else:
		data["skill"] = rest
	if float(data.hours) > 0.0:
		world.record("taught", [e.id, student.id], data, e.id == world.pc)
		Social.shift(world, student.id, e.id, Lazy.l("res://sim/systems/gratitude.gd").LESSON)   # 1.6: a lesson given is a kindness, the player's too
