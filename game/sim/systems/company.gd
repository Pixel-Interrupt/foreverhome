extends RefCounted
## 1.6 (home_is_people, true_hermits, seek_company, feast_for_company; docs/BELONGING_160_PLAN.md): home is
## the people in it, and what the lonely do about it.
##
## **What a home gives** (`home_gives`, `housemates_give`; Needs.belonging_target). An empty house gives
## little (`per_home`), and each other person living there as much again, up to three (`per_housemate`,
## `housemates_most`). A band on the road, or any group that gives belonging, gives `per_place_bond` as it
## did: its people are together by nature. The solitary, whose trait has a `home` in its `belonging` block,
## have that much from a home of their own and nothing from who else is in it.
##
## **What the lonely do.** They talk to whoever is about, as they did (AI `company`), and when there is
## nobody, or nobody with anything left to say today:
##  - they **call** on somebody they think well of in another village (`_call`): there and back within the
##    day, an afternoon's talk, and both the warmer for it. A friend of the player's calls on the player
##    (Kindness `calling`);
##  - they **ask** a friend to come and live with them (`_ask_in`), with a bed and food for one more. Whoever
##    is asked weighs it as any move, with the pull of who asks (`would_come`); an ask that would be
##    refused isn't made, for friends know each other's minds that well;
##  - they **move** to be with people they like (`draw`, a term of Moving's own weighing), the more so the
##    lonelier they are, and not at all when they aren't;
##  - and where a whole home is short of company, whoever decides for it calls the **feast** there is
##    (`calls_feast`), when the food the season asks for is still in store after it.
## Calls and asking are rows of Longing.SOURCES, so whatever gives most for the time wins, and in the
## Lonely stage they come at the heed `company` has there (`lonely_option`, `first`).
##
## **A life's goal** of friends, a partner, or a family lends them weight (`wanted`): whoever could be the
## friend or the partner wanted is called on first, at home or away, with a present of food; the hours count as
## work at what they live for (`_goal_company`, for Purpose); and the lonely among them move sooner for it.
##
## Nothing is rolled for here. The player's character is never moved by it, and can do all of it by hand.
##
## Driven by: Belonging, and Purpose for those who live for a friend, a partner, or a family.
## Over-optimised: time courting is time not working; a feast eats the winter's food; a village loses its
## people to a livelier one; and a full house is a house to feed.
## Ties and cost: Longing's look (one an hour a person, and only when Belonging or such a goal is what
## pulls), Moving and Welcome, Social's chats, Kindness's calls and presents, Comfort's feast, and the
## teacher's errand (Traits) for the walk. State on `ai`, whole numbers and words: `seeing` {t: who, src: the
## source it answers, until, g: the present carried}, and `seen_day`, the day of the last call.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")

const LONGING := "res://sim/systems/longing.gd"
const TRAITS := "res://sim/systems/traits.gd"
const KINDNESS := "res://sim/systems/kindness.gd"
const MOVING := "res://sim/systems/moving.gd"
const FELLOWSHIP := "res://sim/systems/fellowship.gd"
const COMFORT := "res://sim/systems/comfort.gd"

const NEED := "belonging"
const GOAL := "see_friend"      # the AI goal, and...
const ERRAND := "seeing"        # ...the errand they keep to once they have set out
const SEEN := "seen_day"
const SCORE := 0.5              # the pull of an errand begun (as a friend on their way to call)
const REST_DAYS := 3            # between calls
const LIKED := 10.0             # regard from which somebody is worth the walk, or the move
const WALK_MOST := 5.0          # hours each way
const ROAD := 1.3               # a road is this much longer than the crow's way
const STAY_HOURS := 2.0
const NEAR_HOURS := 1.0         # a talk at home, for a goal's sake
const OWN_HOURS := 6.0          # the day step: the hours a day of their own, past the working day, that a call may take
const GOAL_WEIGHT := 1.5        # who a life's goal wants, against anybody else
const PULL_ASKED := 0.3         # Moving: being asked, by somebody they think the world of
const DRAW := 0.3               # Moving: three people they like, to the loneliest (as much as a move needs)
const DRAW_FROM := 50.0         # ...nothing at this much Belonging and over (a home of four, and nothing else)...
const DRAW_ALL := 10.0          # ...and all of it at this little (Isolated)
const FEAST_AT := 50.0          # a home whose people have less Belonging than this, taken together, wants a feast
const EMPTY := {}

static var off := false   # for the tools alone: 1.5's numbers, and none of what is here
static var part := ""    # (and to tell its parts apart: "table", the numbers and nothing done; "no_goals", no seeing people for a life goal)


# --- what a home gives ---------------------------------------------------------------------------

const OFF_HOUSEMATE := 4.0   # (1.5's `per_housemate`, for `off`)


## A home of their own, whoever else is in it.
static func home_gives(defs, e, c: Dictionary) -> float:
	if off or not c.has("per_home"):
		return float(c.per_place_bond)
	var tb: Dictionary = Lazy.l("res://sim/systems/hardening.gd").trait_block(defs, e)
	return float(tb.home) if tb.has("home") else float(c.per_home)


## `n` others living there with them.
static func housemates_give(defs, e, c: Dictionary, n: int) -> float:
	var most := float(mini(n, int(c.get("housemates_most", 3))))
	if off:
		return OFF_HOUSEMATE * most
	return 0.0 if keeps_alone(defs, e) else float(c.get("per_housemate", 0.0)) * most


## Whether a home of their own is company enough for `e` (the solitary).
static func keeps_alone(defs, e) -> bool:
	return not off and Lazy.l("res://sim/systems/hardening.gd").trait_block(defs, e).has("home")


# --- who there is to see -------------------------------------------------------------------------

## Whoever `e` could go and see now: [{o, hours, near, wanted}], those at home only for a goal's sake.
## Worked out once a look (`c`, Longing._look).
static func _folk(world, defs, e, c: Dictionary) -> Array:
	if c.has("folk"):
		return c.folk
	var out := []
	c["folk"] = out
	if off or part == "table" or not c.light:
		return out
	var away: bool = Clock.day(world.time) - int(e.ai.get(SEEN, -REST_DAYS)) >= REST_DAYS
	var kind := _goal_kind(world, defs, e)
	if not away and kind == "":
		return out
	var tph := float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e))
	var mid := Vector2((c.home as Rect2i).get_center())
	var ops: Dictionary = world.opinions
	for o in world.living_people():
		if o == e or o.kind != "person" or not o.alive or o.pos == null or o.in_break or o.ai.has("undead") or o.ai.has("trader"):
			continue
		var op := float(ops.get(Vector2i(e.id, o.id), 0.0))
		if op < 0.0:
			continue
		var there := Places.home_id(world, o)
		if there == c.hid:
			if kind != "" and o.id != world.pc and not Social.tired_of(world, e, o) and wanted(world, defs, e, o, kind):
				out.append({"o": o, "op": op, "near": true, "wanted": true, "walk": 0.0, "hours": NEAR_HOURS})
			continue
		if not away or (op < LIKED and Social.bonds_between(world, e.id, o.id).is_empty()) or there == "" or Places.is_group_home(there) or not world.place_ids.has(there):
			continue
		if o.id == world.pc:
			if world.skipping or e.tier > 2 or not Lazy.l(KINDNESS).may_call(world, e, o):
				continue
		elif _out(world, o):
			continue
		var d := mid.distance_to(Vector2(Places.area(world, there).get_center()))
		var walk: float = d * ROAD / maxf(1.0, tph)
		if walk > WALK_MOST or (not world.skipping and e.tier < 3 and not Lazy.l(TRAITS)._by_dusk(world, defs, e, d)):
			continue
		if Lazy.l("res://sim/systems/repute.gd").shunned_at(world, defs, e, there, Places.members(world, there)):
			continue
		out.append({"o": o, "op": op, "near": false, "wanted": kind != "" and wanted(world, defs, e, o, kind), "walk": walk, "hours": 2.0 * walk + STAY_HOURS})
	if c.has("most"):   # (the day step: a call may take the evening too)
		out = out.filter(func(r): return float(r.hours) <= float(c.most) + OWN_HOURS)
		c["folk"] = out
	return out


## Whether somebody is away from home on business of their own.
static func _out(world, o) -> bool:
	for k in Lazy.l("res://sim/systems/tier3.gd").HELD_BY:
		if o.ai.has(k):
			return true
	return o.ai.has(ERRAND) and int(o.ai[ERRAND].until) > world.time


## What of a friend, a partner, or a family `e` lives for and hasn't yet: "friend", "partner", or "".
static func _goal_kind(world, defs, e) -> String:
	var g: Dictionary = e.ai.get("aim", EMPTY)
	if off or part != "" or g.is_empty() or not defs.has("goals", String(g.get("id", ""))):
		return ""
	var d: Dictionary = defs.get_def("goals", String(g.id))
	var kind := String(d.kind)
	if not kind in ["bond", "child"] or float(Lazy.l("res://sim/systems/purpose.gd").progress(world, defs, e, g)) >= 1.0:
		return ""
	if kind == "bond" and String(d.bond) == "friend":
		return "friend"
	return "partner"


## Whether `o` could be the friend or the partner `e` lives for: by Fellowship's own rules for the bond, or
## the partner they have, who lives elsewhere.
static func wanted(world, defs, e, o, kind: String) -> bool:
	var F = Lazy.l(FELLOWSHIP)
	if kind == "friend":
		return Social.bonds_between(world, e.id, o.id, "friend").is_empty() and F.friends_of(world, e) < F.MAX_FRIENDS and F.friends_of(world, o) < F.MAX_FRIENDS
	if not Social.bonds_between(world, e.id, o.id, "partner").is_empty():
		return Places.home_id(world, o) != Places.home_id(world, e)
	return F.partner_of(world, e) == null and F.partner_of(world, o) == null and F.of_an_age(world, defs, e, o) \
			and Social.bonds_between(world, e.id, o.id, "parent").is_empty()


# --- the ways (rows of Longing.SOURCES) ----------------------------------------------------------

## Belonging: a call on somebody they think well of who lives elsewhere.
static func _call(world, defs, e, c: Dictionary) -> Dictionary:
	return _best_call(world, defs, e, c, false)


## Belonging: ...and to ask them home, where they would come.
static func _ask_in(world, defs, e, c: Dictionary) -> Dictionary:
	return _best_call(world, defs, e, c, true) if _room(world, defs, e, c.hid) else EMPTY


static func _best_call(world, defs, e, c: Dictionary, to_ask: bool) -> Dictionary:
	var ch: Dictionary = defs.get_def("needs", NEED).change
	var best: Dictionary = EMPTY
	var br := 0.0
	for r in _folk(world, defs, e, c):
		if r.near:
			continue
		var gives := talk_gives(world, defs, e, r.o, ch)
		if to_ask:
			var n := _brings(world, defs, e, r.o, c.hid)
			if n == 0:
				continue
			gives += float(ch.per_housemate) * float(n)
		var rate: float = gives * (GOAL_WEIGHT if r.wanted else 1.0) / float(r.hours)
		if rate > br:
			br = rate
			best = {"goal": GOAL, "t": int(r.o.id), "gives": gives * (GOAL_WEIGHT if r.wanted else 1.0), "hours": float(r.hours), "skill": ""}
	return best


## Purpose: an hour with whoever their life's goal wants, at home or a walk away: those warmest to them first.
static func _goal_company(world, defs, e, c: Dictionary) -> Dictionary:
	var best: Dictionary = EMPTY
	var bw := -1.0
	for r in _folk(world, defs, e, c):
		if not r.wanted:
			continue
		var w: float = 100.0 + float(r.op) + Social.opinion(world, r.o.id, e.id) - 10.0 * float(r.walk)
		if w > bw:
			bw = w
			best = {"goal": GOAL, "t": int(r.o.id), "gives": Lazy.l(LONGING)._per_hour(defs, "purpose") * float(r.hours), "hours": float(r.hours), "skill": ""}
	return best


## What an afternoon with `o` is good for: the talk (Needs.together_parts' own sum), and its share of the
## road to somebody they care for.
static func talk_gives(world, defs, e, o, ch: Dictionary) -> float:
	var t0: float = Social.talk_lately(world, e)
	var add := 0.0
	for n in range(Social.chats_between(world, e, o), Social.CHAT_TIRED):
		add += Social.chat_weight_of(n)
	var half := maxf(0.1, float(ch.get("chat_half", 2.0)))
	var out: float = float(ch.get("per_chat", 0.0)) * ((t0 + add) / (t0 + add + half) - t0 / (t0 + half))
	var short: float = float(ch.opinion_at_least) - Social.opinion(world, e.id, o.id)
	if short > 0.0:
		var warmer: float = Lazy.l(KINDNESS).CALL_WARMTH + Social.chat_gain(world, defs, e, o, add)
		out += float(ch.per_bond) * minf(1.0, warmer / short)
	return out


## Room at home for one more: a bed, food for them with home's own fed first, and somebody missed.
static func _room(world, defs, e, hid: String) -> bool:
	var ch: Dictionary = defs.get_def("needs", NEED).change
	return not keeps_alone(defs, e) and Needs.housemates(world, e) < int(ch.housemates_most) \
			and Places.free_beds(world, defs, Places.area(world, hid)) >= 1 and float(Lazy.l(LONGING).fed(world, defs, hid)) >= 1.0


## How many of those `e` misses would come if `o` were asked (a partner of theirs comes too): 0 if they wouldn't.
static func _brings(world, defs, e, o, hid: String) -> int:
	if o.id == world.pc or not would_come(world, defs, e, o, hid):
		return 0
	var mates: Array = Lazy.l(MOVING).partners_in(world, o, Places.home_id(world, o))
	return mini(1 + mates.size(), int(defs.get_def("needs", NEED).change.housemates_most) - Needs.housemates(world, e))


## Whether `o`, asked by `e`, would come and live at `hid`: as they weigh any move (Moving.gain_at), with the
## pull of who asks.
static func would_come(world, defs, e, o, hid: String) -> bool:
	var M = Lazy.l(MOVING)
	if not M._settled(world, o) or world.time - int(o.ai.get("moved_at", -M.SETTLE_DAYS * Clock.DAY)) < M.SETTLE_DAYS * Clock.DAY:
		return false
	return M.gain_at(world, defs, o, hid) + PULL_ASKED * clampf(Social.opinion(world, o.id, e.id) / 100.0, 0.0, 1.0) >= M.BETTER_BY


# --- moving to be with people --------------------------------------------------------------------

## How far loneliness moves `e`, 0 to 1: nothing for anybody well off for company, and for the solitary.
static func misses(world, defs, e) -> float:
	if off or part == "table" or keeps_alone(defs, e):
		return 0.0
	var m := clampf((DRAW_FROM - float(e.needs.get(NEED, 100.0))) / (DRAW_FROM - DRAW_ALL), 0.0, 1.0)
	return m if m <= 0.0 or _goal_kind(world, defs, e) == "" else minf(1.0, m * GOAL_WEIGHT)


## Moving's term for a place with `people` in it, to somebody who `missing` people so much: the ones they like,
## up to three.
static func draw(world, e, people: Array, missing: float) -> float:
	if missing <= 0.0:
		return 0.0
	var n := 0
	for o in people:
		if o != e and o.alive and Social.opinion(world, e.id, o.id) >= LIKED:
			n += 1
			if n >= 3:
				break
	return DRAW * missing * float(n) / 3.0


## Moving: `e` went for the company; the report's note of it.
static func moved_for(world, e) -> void:
	_tally(world, e, NEED, "move_for_company", 1.0)


# --- the feast -----------------------------------------------------------------------------------

## Whether `people`, one home's, are short of company taken together.
static func low_home(people: Array) -> bool:
	if off or people.is_empty():
		return false
	var sum := 0.0
	for p in people:
		sum += float(p.needs.get(NEED, 100.0))
	return sum / float(people.size()) < FEAST_AT


## Whether `e` calls a feast at home now for the company of it: whoever decides for the home (the loneliest
## of them where that is the player), by Comfort's own bar, and with what the season asks for left after it.
static func calls_feast(world, defs, e, hid: String) -> bool:
	if off or part == "table" or world.skipping and not low_home(Places.members(world, hid)):
		return false
	var memo: Dictionary = Lazy.l(LONGING)._home_hour(world, hid)
	if not memo.has("feast"):
		memo["feast"] = _feast_caller(world, defs, hid)
	return int(memo.feast) == e.id


static func _feast_caller(world, defs, hid: String) -> int:
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var people: Array = P.members(world, hid)
	if not low_home(people) or not Lazy.l(COMFORT).could_hold(world, defs, hid, people):
		return -1
	var l: Dictionary = P.larder(world, defs, hid)
	if float(l.have) - float(Lazy.l(COMFORT).FEAST_PER_HEAD) * people.size() < float(l.want):
		return -1
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, hid)
	if head != null and head.id != world.pc and not head.in_break:
		return head.id
	var best = null
	for p in people:
		if p.id != world.pc and not p.in_break and (best == null or float(p.needs.get(NEED, 100.0)) < float(best.needs.get(NEED, 100.0))):
			best = p
	return best.id if best != null else -1


## The day step's note that `host` held one for the company of it.
static func feasted_for(world, host) -> void:
	_tally(world, host, NEED, "feast_for_company", 1.0)


# --- the live tiers ------------------------------------------------------------------------------

static func _lonely(defs, e) -> bool:
	return not Needs.stage_of(defs, e, NEED).is_empty()


static var _ways := {}   # "world|person" -> [hour, the way]


## A save lets go of the hour's workings (Longing.forget).
static func forget(world) -> void:
	var me := "%d|" % world.get_instance_id()
	for k in _ways.keys():
		if String(k).begins_with(me):
			_ways.erase(k)


## In the Lonely stage, with nobody at home to talk to (AI `company` set aside): a call, or asking somebody
## home, at the heed company has there.
static func lonely_option(world, defs, e, score: float) -> Dictionary:
	if off or part == "table" or e.ai.has(ERRAND) or not Lazy.l(LONGING).free_to(world, defs, e):
		return EMPTY
	var key := "%d|%d" % [world.get_instance_id(), e.id]
	var hour: int = world.time / Clock.HOUR
	var got = _ways.get(key)
	if got == null or int(got[0]) != hour:
		if _ways.size() > 256:
			_ways.clear()
		got = [hour, _best_way(world, defs, e, {"light": Clock.daylight(world.time, defs.config.calendar) > 0.0})]
		_ways[key] = got
	if got[1].is_empty():
		return EMPTY
	var o: Dictionary = got[1].duplicate()
	o["name"] = GOAL
	o.erase("goal")
	o["score"] = score
	return o


## The better of the two ways to see somebody from elsewhere, as Longing.pick has it.
static func _best_way(world, defs, e, c: Dictionary) -> Dictionary:
	c["home"] = Places.home_area(world, e)
	c["hid"] = Places.home_id(world, e)
	var best: Dictionary = EMPTY
	for id in ["ask_in", "call"]:
		var way: Dictionary = _ask_in(world, defs, e, c) if id == "ask_in" else _call(world, defs, e, c)
		if not way.is_empty() and (best.is_empty() or float(way.gives) / float(way.hours) > float(best.gives) / float(best.hours)):
			best = way
			best["src"] = id
			best["need"] = NEED
	return best


## The errand under way, by day: the think's option.
static func option(world, _defs, e) -> Dictionary:
	var o = errand(world, e)
	if o == null:
		return EMPTY
	var s: Dictionary = e.ai[ERRAND]
	return {"name": GOAL, "t": int(o.id), "src": String(s.src), "need": _need_of(String(s.src)), "score": SCORE}


static func _need_of(src: String) -> String:
	return "purpose" if src == "goal_company" else NEED


## Who they are on their way to see, or null (dead, or the day out: the errand is over).
static func errand(world, e):
	var s: Dictionary = e.ai.get(ERRAND, EMPTY)
	if s.is_empty():
		return null
	var o = world.entities.get(int(s.t))
	if o != null and o.alive and o.pos != null and world.time < int(s.until) and not off:
		return o
	give_up(world, e)
	return null


static func give_up(world, e) -> void:
	e.ai.erase(ERRAND)
	e.ai[SEEN] = Clock.day(world.time)


static func _set_out(world, defs, e, goal: Dictionary) -> void:
	if e.ai.has(ERRAND):
		return
	e.ai[ERRAND] = {"t": int(goal.t), "src": String(goal.src), "until": world.time + Clock.DAY}
	var o = world.entities.get(int(goal.t))
	if o != null and _brings_present(world, defs, e, o):
		e.ai[ERRAND]["g"] = Lazy.l(KINDNESS).pack(world, defs, e)


## A present goes with those whose goal it is, to somebody who lives elsewhere.
static func _brings_present(world, defs, e, o) -> bool:
	var kind := _goal_kind(world, defs, e)
	return kind != "" and Places.home_id(world, o) != Places.home_id(world, e) and wanted(world, defs, e, o, kind)


## In the bubble, a think at a time: the way there, then talk till they have had enough of it.
static func act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if int(goal.t) == world.pc:
		Lazy.l(KINDNESS).call_on(world, e)   # (theirs from here on: AI `calling`)
		e.ai[SEEN] = Clock.day(world.time)
		return
	_set_out(world, defs, e, goal)
	var o = errand(world, e)
	var T = Lazy.l(TRAITS)
	if o == null:
		AI._idle(world, defs, e)
	elif T.at_door(world, defs, e, o):
		if Social.tired_of(world, e, o) or o.tier != 1:
			_talk(world, defs, e, o)
			_over(world, defs, e, o)
		elif o.action == null or o.action.type in ["walk", "work"]:
			var until: int = world.time + int(defs.config.person.chat_minutes) * 60
			e.action = {"type": "chat", "with": o.id, "since": world.time, "until": until, "lead": true}
			o.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
		else:
			AI._idle(world, defs, e)
	elif not T.walk_there(world, defs, e, o):
		give_up(world, e)
		AI._idle(world, defs, e)


## The hourly tier's: they set out...
static func act_away(world, defs, e, goal: Dictionary) -> void:
	if int(goal.t) == world.pc:
		Lazy.l(KINDNESS).call_on(world, e)
		e.ai[SEEN] = Clock.day(world.time)
		return
	_set_out(world, defs, e, goal)
	hour_away(world, defs, e)


## ...and an hour of the way at a time (Tiers.step_needs), with the talk at the end of it.
static func hour_away(world, defs, e) -> bool:
	if e.in_break or Clock.daylight(world.time, defs.config.calendar) <= 0.0 or not Lazy.l("res://sim/systems/breaks.gd").survival_met(defs, e):
		return false
	var o = errand(world, e)
	if o == null:
		return false
	var T = Lazy.l(TRAITS)
	var to: Vector2i = T.door(world, defs, o, e.pos)
	if to.x < 0:
		give_up(world, e)
		return false
	e.pos = Lazy.l("res://sim/systems/raids.gd")._toward(world, e.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	if T.at_door(world, defs, e, o):
		_talk(world, defs, e, o)
		_over(world, defs, e, o)
	return true


static func _talk(world, defs, e, o) -> void:
	for n in range(Social.chats_between(world, e, o), Social.CHAT_TIRED):
		Social.chatted(world, defs, e.id, o.id)


## The talk done: a call warms both, the present is handed over, and whoever would come is asked home.
static func _over(world, defs, e, o) -> void:
	var s: Dictionary = e.ai.get(ERRAND, EMPTY)
	e.ai.erase(ERRAND)
	_seen(world, defs, e, o, String(s.get("src", "")), String(s.get("g", "")))


static func _seen(world, defs, e, o, src: String, present: String) -> void:
	var hid := Places.home_id(world, e)
	var kind := _goal_kind(world, defs, e)
	var for_goal: bool = kind != "" and wanted(world, defs, e, o, kind)
	var away: bool = Places.home_id(world, o) != hid
	if for_goal:   # (time at what they live for)
		var st: Dictionary = Lazy.l(LONGING)._state(e)
		st["p"] = int(st.get("p", 0)) + roundi((_hours_to(world, defs, e, o) if away else NEAR_HOURS) * 100.0)
	if not away:
		return
	e.ai[SEEN] = Clock.day(world.time)
	var K = Lazy.l(KINDNESS)
	Social.shift(world, e.id, o.id, K.CALL_WARMTH)
	Social.shift(world, o.id, e.id, K.CALL_WARMTH)
	var given := {}
	if present != "":
		K._hand(e, o, present, K.PRESENT_QTY, given)
		if not given.is_empty():
			Social.shift(world, o.id, e.id, K.CALL_WARMTH)
	world.record("went_to_see", [e.id, o.id], {"brought": given} if not given.is_empty() else {})
	if (src == "ask_in" or for_goal) and hid != "" and _room(world, defs, e, hid) and _brings(world, defs, e, o, hid) > 0 \
			and Lazy.l("res://sim/systems/welcome.gd").may_move(world, defs, o, hid, "asked"):
		Lazy.l(MOVING).go(world, defs, o, hid, "asked", e.id)


## The hours of a call: there, back, and the stay.
static func _hours_to(world, defs, e, o) -> float:
	var d := Vector2(Places.home_area(world, e).get_center()).distance_to(Vector2(Places.home_area(world, o).get_center()))
	return 2.0 * d * ROAD / maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e))) + STAY_HOURS


# --- the day step and tier 3 ---------------------------------------------------------------------

## A row's day (Longing's `day`): the whole call at once, out of what is left of the working day and then of
## their own hours. The working hours used.
static func _see_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var e = d.e
	var o = world.entities.get(int(way.t))
	if o == null or not o.alive or o.id == world.pc or float(way.hours) > hours + OWN_HOURS:
		return 0.0
	var g: String = Lazy.l(KINDNESS).pack(world, defs, e) if _brings_present(world, defs, e, o) else ""
	_talk(world, defs, e, o)
	_seen(world, defs, e, o, String(way.src), g)
	return minf(hours, float(way.hours))


## The Lonely, before the crafts they would turn to (Chronicle's member day): the evening's talk with
## somebody at home, and then a call. The working hours used.
static func first(world, defs, d, hours: float) -> float:
	var e = d.e
	if off or part == "table" or not _lonely(defs, e) or not Lazy.l(LONGING).moved(world, defs, e):
		return 0.0
	var talked := false
	for o in Places.members(world, Places.home_id(world, e)):
		if o == e or o.kind != "person" or not o.alive or o.id == world.pc or o.in_break or _out(world, o) or Social.opinion(world, e.id, o.id) < 0.0:
			continue
		talked = true
		if not Social.tired_of(world, e, o):   # (else the other came to them first today, and they have had their talk)
			_talk(world, defs, e, o)
			break
	if talked:
		_tally(world, e, NEED, "company", NEAR_HOURS)
	if not Lazy.l(LONGING).stocked(world, defs, Places.home_id(world, e)):
		return 0.0
	var way := _best_way(world, defs, e, {"light": true, "most": hours})
	if way.is_empty():
		return 0.0
	var used := _see_day(world, defs, d, way, hours)
	_tally(world, e, NEED, String(way.src), float(way.hours))
	return used


static func _tally(world, e, need: String, src: String, hours: float) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if AI.why_on and hours > 0.0:
		AI.far_served(world, e, "own:%s:%s" % [need, src], hours)
