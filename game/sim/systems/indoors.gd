extends RefCounted
## 1.6 (indoors_together; the designer, 2026-12-29: "if everyone is going to sit inside they may as well be
## chatting or sharing skills"): people with nothing to do who sit in the same building talk, or the one who
## knows more teaches the other.
##
##  - **Who** (`_pair`): somebody idle or keeping warm, and somebody else idle or keeping warm in the same
##    building, neither thinking ill of the other. Never the player's character, who chooses for themselves.
##  - **A lesson first** (`_lesson`): what Fellowship.lesson_for says one has to teach that the other wants, when
##    they live together or the teacher thinks well enough of them; one a day for each of them this way, half
##    an hour long, by the rules of any lesson (Fellowship.give).
##  - **Else a chat**, as any chat (Social.chatted), until they've talked enough with each other for the day.
##  - In sight (`sit`, from AI's idling and its warming by the fire) and by the hour (`hour`, Tiers). In the
##    day step and the skipped years an evening's lessons and talk are Fellowship's and Needs' already.
##
## Driven by: Belonging, which talk lately feeds, and each one's own leanings, which say what they want to learn.
## Over-optimised: a village that sits indoors all day is good company and wise, and has a cold hearth and an
## empty store: it is only what idle hours are worth, never picked over work.
## Ties and cost: Fellowship's lessons, Social's chats and their wearing thin, Places.indoors_at; a look at the
## people near when somebody idles under a roof. State: `ai.sat` the day they last taught or learned so; the
## chat's action carries `teach` (what) and `by` (whose lesson it is).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const FELLOW := "res://sim/systems/fellowship.gd"
const SAT := "sat"
const SITTING := ["", "idle", "warm", "company"]

static var off := false   # tools: the before


## Somebody idle under a roof in sight: a lesson or a chat begun with somebody idle beside them. Whether one was.
static func sit(world, defs, e) -> bool:
	if off or e.id == world.pc or e.tier != 1 or e.action != null or e.pos == null:
		return false
	var got := _pair(world, defs, e)
	if got.is_empty():
		return false
	var o = got.with
	var until: int = world.time + int(defs.config.person.chat_minutes) * 60
	e.action = {"type": "chat", "with": o.id, "since": world.time, "until": until, "lead": true}
	o.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
	if got.has("teach"):
		for x in [e, o]:
			x.action["teach"] = got.teach.duplicate()
			x.action["by"] = int(got.by)
			x.ai[SAT] = Clock.day(world.time)
	return true


## The same by the hour, out of sight (Tiers.step_do): done at once.
static func hour(world, defs, e) -> void:
	if off or e.id == world.pc or e.tier != 2 or e.pos == null or e.t2.get("chatted_at", -1) == world.time:
		return
	var got := _pair(world, defs, e)
	if got.is_empty():
		return
	var o = got.with
	e.t2["chatted_at"] = world.time
	o.t2["chatted_at"] = world.time
	if got.has("teach"):
		e.ai[SAT] = Clock.day(world.time)
		o.ai[SAT] = Clock.day(world.time)
		_give(world, defs, got.teach, int(got.by), e, o)
	Social.chatted(world, defs, e.id, o.id)


## The half hour is up (Sim._chat_tick, whoever began it): what was taught.
static func over(world, defs, e) -> void:
	var o = world.entities.get(int(e.action.with))
	if o != null and o.alive and e.action.has("teach"):
		_give(world, defs, e.action.teach, int(e.action.by), e, o, float(e.action.get("hours", 0)))


## `hours`: how long it was (a paid lesson, systems/surplus.gd); 0, the half hour of a chat.
static func _give(world, defs, what: Dictionary, by: int, e, o, hours := 0.0) -> void:
	var t = e if e.id == by else o
	Lazy.l(FELLOW).give(world, defs, t, o if t == e else e, what, hours if hours > 0.0 else float(defs.config.person.chat_minutes) / 60.0)


## {with, teach?, by?}: who `e` sits with now, and the lesson between them; {} for nobody.
static func _pair(world, defs, e) -> Dictionary:
	var roof = Places.indoors_at(world, defs, e.pos)
	if roof == null or not _sits(e):
		return {}
	var chat = null
	for o in world.living_people():
		if o == e or o.id == world.pc or o.tier != e.tier or o.pos == null or o.action != null or not _sits(o) \
				or absi(o.pos.x - e.pos.x) > 6 or absi(o.pos.y - e.pos.y) > 6 or not is_same(Places.indoors_at(world, defs, o.pos), roof):
			continue
		if o.tier == 2 and o.t2.get("chatted_at", -1) == world.time:
			continue
		if Social.opinion(world, e.id, o.id) < 0.0 or Social.opinion(world, o.id, e.id) < 0.0:
			continue
		for p in [[e, o], [o, e]]:
			var what := _lesson(world, defs, p[0], p[1])
			if not what.is_empty():
				return {"with": o, "teach": what, "by": p[0].id}
		if chat == null and not Social.tired_of(world, e, o) and not Social.tired_of(world, o, e):
			chat = o
	return {"with": chat} if chat != null else {}


static func _sits(e) -> bool:
	return e.kind == "person" and e.alive and not e.in_break and not e.hostile and e.combat.is_empty() and not e.ai.has("undead") \
			and not e.ai.has("commit") and String(e.ai.get("goal", "")) in SITTING


static func _lesson(world, defs, t, s) -> Dictionary:
	var today := Clock.day(world.time)
	var F = Lazy.l(FELLOW)
	if int(t.ai.get(SAT, -1)) == today or int(s.ai.get(SAT, -1)) == today or not F.of_an_age_to_learn(world, defs, t) or not F.of_an_age_to_learn(world, defs, s):
		return {}
	var home := Places.home_id(world, t)
	if Social.opinion(world, t.id, s.id) < F.TEACH_TRUST and (home == "" or home != Places.home_id(world, s)):
		return {}
	return F.lesson_for(world, defs, t, s)
