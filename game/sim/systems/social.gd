extends RefCounted
## Opinions and bonds (design 4.6). An opinion is how A feels about B (-100..100), stored
## only for pairs that have met. Bonds are typed links from the data; obligations are
## honoured with a chance set by the obligor's opinion of the other side, and a broken one
## shifts opinions (the bond type's on_broken_obligation) and can end the bond.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")


## A group's opinion of anyone is its leader's, and an opinion of a group is of its leader
## (slice 6, design 4.6): either side that is a group entity reads as its leader.
static func opinion(world, a: int, b: int) -> float:
	var v = world.opinions.get(Vector2i(a, b))
	if v != null:
		return v
	var pa := as_person(world, a)
	var pb := as_person(world, b)
	if pa != a or pb != b:
		return world.opinions.get(Vector2i(pa, pb), 0.0)
	return 0.0


static func shift(world, a: int, b: int, by: float) -> void:
	a = as_person(world, a)
	b = as_person(world, b)
	if a == b or a < 0 or b < 0:
		return
	world.opinions[Vector2i(a, b)] = clampf(opinion(world, a, b) + by, -100.0, 100.0)


## An entity id as the person whose opinions count for it: a group's leader (-1 while it has
## none), anyone else themselves.
static func as_person(world, id: int) -> int:
	var e = world.entities.get(id)
	if e != null and e.kind == "group":
		return int(e.ai.get("leader", -1))
	return id


## Opinions fade toward neutral without contact (design: leaders can't keep everyone
## loyal). Called once a day.
##
## 0.24 (the census: friends who began at 50 were at 0 by day 180, visits and all, and so
## were housemates): a regard doesn't fade below a floor while the tie that earned it
## stands. A friend's doesn't fall below FRIEND_FLOOR by neglect, nor a housemate's below
## HOME_FLOOR. It can still be driven lower by what is done (a theft, a broken promise),
## and below the floor it stays where it was put: it neither fades nor mends by itself.
## Ill will still fades toward nothing.
const FRIEND_FLOOR := 30.0
const HOME_FLOOR := 15.0

static func drift(world, defs) -> void:
	var d: float = defs.config.person.opinion_drift_per_day
	var friends := {}   # Vector2i(a, b), both ways
	var home := {}      # person id -> the place entity (or group) they belong to
	for b in world.bonds:
		if b.type == "friend":
			friends[Vector2i(b.a, b.b)] = true
			friends[Vector2i(b.b, b.a)] = true
		else:
			var o = world.entities.get(b.b)
			if o != null and (o.kind == "place" or o.kind == "group") and not home.has(b.a):
				home[b.a] = b.b
	var ops: Dictionary = world.opinions
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts: the regard a part's own people hold (each key on its own)
	var ks: Array
	var vs: Array
	if Night.part == "":
		ks = ops.keys()
		vs = ops.values()   # 0.46 (speed): side by side, not looked up again a key
	else:
		ks = []
		var key_of: Dictionary = Night._key_of
		var hold: Dictionary = Night.holders(world)
		for h in hold:
			if String(key_of.get(h, Night.left_with(world, h))) == Night.part:
				ks.append_array(hold[h])
		vs = ks.map(func(k): return ops[k])
	# 0.54 (systems/bent.gd): left alone, a regard comes to rest not at nothing but at how well
	# each fits the other's village (Bent.rest_of: those who share a view warm a little, a hater
	# of magic and a caster's village cool); no bents yet, 0 as before.
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var viewed: bool = not Bent.cfg(defs).is_empty()
	var fits := {}
	for i in ks.size():
		var k: Vector2i = ks[i]
		var v: float = vs[i]
		var rest: float = Bent.rest_of(world, defs, k.x, k.y, home, fits) if viewed else 0.0
		if v <= 0.0 or v <= rest:
			ops[k] = move_toward(v, rest, d)
			continue
		var floor_at := rest if rest > 0.0 else 0.0
		if friends.has(k):
			floor_at = FRIEND_FLOOR
		else:
			var hx = home.get(k.x)
			if hx != null and hx == home.get(k.y):
				floor_at = HOME_FLOOR
		if v > floor_at:
			ops[k] = move_toward(v, floor_at, d)


## Rumour (0.24): one piece of word a day reaches the player, whoever brings it (the census
## counted 104 in 240 days in one run). The stamp is on the homestead's entity (`ai` is
## saved as it is). Whoever would tell asks `rumour_free` first and calls `rumour_told`.
static func rumour_free(world) -> bool:
	var home = world.entities.get(world.homestead)
	return home == null or world.time - int(home.ai.get("rumour_at", -Clock.DAY)) >= Clock.DAY


static func rumour_told(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai["rumour_at"] = world.time


## The bonds between two entities (either way round), optionally of one type.
static func bonds_between(world, a: int, b: int, type := "") -> Array:
	var out := []
	for x in world.bond_index().get(a, []):
		if (type == "" or x.type == type) and ((x.a == a and x.b == b) or (x.a == b and x.b == a)):
			out.append(x)
	return out


static func bonds_of(world, e_id: int, type := "") -> Array:
	var out := []
	for x in world.bond_index().get(e_id, []):
		if type == "" or x.type == type:
			if not (x.a == e_id and x.b == e_id and out.has(x)):
				out.append(x)
	return out


static func other(bond: Dictionary, e_id: int) -> int:
	return bond.b if bond.a == e_id else bond.a


## `quiet` (groups, slice 6): no bond_formed event; the caller records what happened in its own words.
static func form(world, type: String, a: int, b: int, state := {}, quiet := false) -> Dictionary:
	if type == "home" and world.entities.has(a) and world.entities[a].ai.has("homemap"):
		world.entities[a].ai.erase("homemap")   # 0.83.3: a home made on this map is home (Atlas.away_home: it sent Brida's Leave band to the old one)
	var bond := {"id": world.new_id(), "type": type, "a": a, "b": b, "since": world.time, "state": state}
	world.bonds.append(bond)
	world.touch_bonds()
	world._home_cache = {}
	if not quiet:
		world.record("bond_formed", [a, b], {"type": type}, type != "home")
	return bond


static func end(world, bond: Dictionary, why: String) -> void:
	world.bonds.erase(bond)
	world.touch_bonds()
	world._home_cache = {}
	world.record("bond_ended", [bond.a, bond.b], {"type": bond.type, "why": why}, true)


## The chance someone honours an obligation to another: their opinion of them, from about
## a coin flip at 0 to near-certain at 90, rarely at -50 (design 4.6 worked example).
static func honour_chance(world, obligor: int, other_id: int) -> float:
	return clampf(0.5 + (opinion(world, obligor, other_id) + _dressed(world, other_id)) / 200.0, 0.05, 0.97)


## 1.5 (fine_clothes_social): the regard someone's clothes are heard as (systems/finery.gd).
static func _dressed(world, id: int) -> float:
	var o = world.entities.get(id)
	return float(Lazy.l("res://sim/systems/finery.gd").regard(world._defs, o)) if o != null else 0.0


## Rolls whether an obligation is honoured; a failure shifts opinions and is remembered.
## `toward` (groups, slice 6): the person the obligation is owed to when the bond's other
## side is a group (a member attacked, the leader a member fights for); else the bond's other side.
static func honour(world, defs, bond: Dictionary, obligor: int, action: String, toward := -1) -> bool:
	var other_id := other(bond, obligor) if toward < 0 else toward
	if world.rng.randf() < honour_chance(world, obligor, other_id):
		return true
	broke(world, defs, bond, obligor, action, toward)
	return false


## A broken obligation: the wronged side and the one who failed think less of each other
## (bond type's on_broken_obligation); the bond may end (its breaks_when).
static func broke(world, defs, bond: Dictionary, obligor: int, action: String, toward := -1) -> void:
	var other_id := other(bond, obligor) if toward < 0 else toward
	var eff: Dictionary = defs.get_def("bonds", bond.type).get("on_broken_obligation", {})
	shift(world, other_id, obligor, eff.get("wronged_opinion", -10.0))
	shift(world, obligor, other_id, eff.get("obligor_opinion", 0.0))
	var broken: Array = bond.state.get("broken", [])
	broken.append(world.time)
	bond.state["broken"] = broken
	# 0.31 (design 4.6: "possibly reputation with nearby observers"; the data's
	# witness_opinion was read by nothing): whoever saw it thinks less of the one who broke
	# their word. Seen: anyone within WITNESS_REACH of them in full detail; away from the
	# player, the people they live with.
	var seen := witnesses(world, obligor, other_id)
	var by := float(eff.get("witness_opinion", 0.0))
	if by != 0.0:
		for w in seen:
			shift(world, w.id, obligor, by)
	world.record("obligation_broken", [obligor, other_id], {"type": bond.type, "action": action, "seen": seen.size()}, true)
	Lazy.l("res://sim/systems/covenant.gd").act(world, defs, world.entities.get(obligor), "word")   # 0.84: a covenant of a word kept
	check_breaks(world, defs, bond)


const WITNESS_REACH := 6

## Who saw `who` let `wronged` down: people near them (in the bubble) or of their home (away).
static func witnesses(world, who: int, wronged: int) -> Array:
	var e = world.entities.get(who)
	var out := []
	if e == null or e.pos == null:
		return out
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	for id in world.entity_ids():
		if id == who or id == wronged:
			continue
		var o = world.entities[id]
		if o.kind != "person" or not o.alive or o.pos == null:
			continue
		var near: bool = e.tier == 1 and o.tier == 1 and absi(o.pos.x - e.pos.x) <= WITNESS_REACH and absi(o.pos.y - e.pos.y) <= WITNESS_REACH
		var housemate: bool = e.tier >= 2 and home != "" and Places.home_id(world, o) == home   # (0.49: or far, in tier 3)
		if near or housemate:
			out.append(o)
	return out


## Ends a bond whose breaks_when conditions are met.
static func check_breaks(world, defs, bond: Dictionary) -> void:
	for c in defs.get_def("bonds", bond.type).get("breaks_when", []):
		match c.condition:
			"opinion_below":
				var ab := opinion(world, bond.a, bond.b)
				var ba := opinion(world, bond.b, bond.a)
				var hit: bool = (ab < c.value or ba < c.value) if c.of == "either" else (ab < c.value and ba < c.value)
				if hit:
					end(world, bond, "opinion")
					return
			"obligation_broken_count":
				var since: int = world.time - int(c.within_days * Clock.DAY)
				var n: int = bond.state.get("broken", []).filter(func(t): return t >= since).size()
				if n >= c.at_least:
					end(world, bond, "broken obligations")
					return


## A chat: both warm to each other, and feel a little better.
## 0.99 (chat_wears; the designer: "the day's first chat with someone counts in full; each further
## chat with the same person that day counts half the last; by the fourth, X is getting a bit tired
## of talking to you, and chatting with them does nothing until tomorrow. Everyone alike"): the
## warmth, the good-talk moodlet, the Social practice, and the news and names passed (News.chatted,
## Repute.chatted) are all x `chat_weight` (1, 1/2, 1/4); the fourth and after do nothing at all,
## not even the record. Counted on both (`ai.chw` {d: day, "<id>": chats}, whole numbers, reset by
## the day), so a villager pair wears the same as the player with anyone.
static func chatted(world, defs, a: int, b: int) -> void:
	var ea = world.entities.get(a)
	var eb = world.entities.get(b)
	if ea == null or eb == null:
		return
	var n := chats_between(world, ea, eb)
	if n >= CHAT_TIRED:
		return
	var w: float = chat_weight_of(n)
	_count_chat(world, ea, b)
	_count_chat(world, eb, a)
	_talked(world, ea, w)   # 1.0 (belonging_lonely): talk lately feeds belonging (Needs.together_parts)
	_talked(world, eb, w)
	var by: float = defs.config.person.chat_opinion
	if Lazy.l("res://sim/systems/peoples.gd").kin(defs, ea, eb):
		by += Lazy.l("res://sim/systems/peoples.gd").KIN_CHAT   # the peoples: two of one people among humans are kin among strangers
	by *= Lazy.l("res://sim/systems/bent.gd").chat_mult(world, defs, ea, eb)   # 0.54: those who see things alike warm faster
	by *= w
	var Finery = Lazy.l("res://sim/systems/finery.gd")   # 1.5: warmer, sooner, to the finely dressed
	shift(world, a, b, by * float(Finery.chat_mult(defs, eb)))
	shift(world, b, a, by * float(Finery.chat_mult(defs, ea)))
	for e in [ea, eb]:
		add_moodlet(world, e, maxf(4.0 * w, _moodlet_value(e, "a good talk")), 6.0, "a good talk")   # (a lesser talk never lowers a better one's lift)
		practised(defs, e, CHAT_PRACTICE * w)
	world.record("chatted", [a, b], {"n": n + 1} if n > 0 else {})
	Lazy.l("res://sim/systems/settling.gd").meeting(world, a, b)   # 0.56: partners who live apart have seen each other
	Lazy.l("res://sim/systems/repute.gd").met(world, a, b)   # 0.59: they know each other now, not only by hearsay
	Lazy.l("res://sim/systems/news.gd").chatted(world, defs, ea, eb, w)   # 0.38: news passes in a chat


## 1.6 (regard_why, kindness_ideas): what a chat with `other` that counts for `w` does to `e`'s regard of
## them: chatted's own sum, asked without the chat (tools/check_small160.gd holds the two the same).
static func chat_gain(world, defs, e, other, w: float) -> float:
	var Peoples = Lazy.l("res://sim/systems/peoples.gd")
	var by: float = defs.config.person.chat_opinion
	if Peoples.kin(defs, e, other):
		by += Peoples.KIN_CHAT
	return by * float(Lazy.l("res://sim/systems/bent.gd").chat_mult(world, defs, e, other)) * w * float(Lazy.l("res://sim/systems/finery.gd").chat_mult(defs, other))


## 1.0 (belonging_lonely): talk lately, for belonging (Needs.together_parts): `ai.tk` [day, hundredths],
## each chat adding what it counted for (chat_weight_of), the sum halving every TALK_HALF_DAYS. Whole
## numbers; a person who never talks has none.
const TALK_KEY := "tk"
const TALK_HALF_DAYS := 2.0

static func _talked(world, e, w: float) -> void:
	if e.kind != "person":
		return
	e.ai[TALK_KEY] = [Clock.day(world.time), roundi(talk_lately(world, e) * 100.0 + w * 100.0)]


## The chats `e` has had lately, each as it counted, halving every TALK_HALF_DAYS (0 for none).
static func talk_lately(world, e) -> float:
	var tk = e.ai.get(TALK_KEY)
	if not tk is Array or tk.size() < 2:
		return 0.0
	var ago: int = Clock.day(world.time) - int(tk[0])
	return float(tk[1]) / 100.0 * (1.0 if ago <= 0 else pow(0.5, float(ago) / TALK_HALF_DAYS))


## 0.99 (chat_wears): chats with one person in a day before the next does nothing.
const CHAT_TIRED := 3
const CHAT_KEY := "chw"

## How many times `e` has chatted with `other_id` today.
static func chats_today(world, e, other_id: int) -> int:
	var d = e.ai.get(CHAT_KEY) if e != null else null
	if not d is Dictionary or int(d.get("d", -1)) != Clock.day(world.time):
		return 0
	return int(d.get(str(other_id), 0))


## Today's chats between two people (the more either has counted).
static func chats_between(world, a, b) -> int:
	if a == null or b == null:
		return 0
	return maxi(chats_today(world, a, b.id), chats_today(world, b, a.id))


## What the next chat counts for after `n` today: 1, then half the last; nothing from CHAT_TIRED.
static func chat_weight_of(n: int) -> float:
	return 0.0 if n >= CHAT_TIRED else pow(0.5, n)


## Whether `a` and `b` have talked enough for today (the next chat would do nothing).
static func tired_of(world, a, b) -> bool:
	return chats_between(world, a, b) >= CHAT_TIRED


## "Hale is getting a bit tired of talking to you." ("" while a chat still counts).
static func tired_words(world, pc, other) -> String:
	if not tired_of(world, pc, other):
		return ""
	return "%s is getting a bit tired of talking to you." % other.name


static func _count_chat(world, e, other_id: int) -> void:
	var day := Clock.day(world.time)
	var d = e.ai.get(CHAT_KEY)
	if not d is Dictionary or int(d.get("d", -1)) != day:
		d = {"d": day}
	d[str(other_id)] = int(d.get(str(other_id), 0)) + 1
	e.ai[CHAT_KEY] = d


static func _moodlet_value(e, why: String) -> float:
	for m in e.moodlets:
		if m.why == why:
			return float(m.value)
	return 0.0


## 1.3 (social_information; the designer: "Make ask what's new more effective with higher social level
## and less effective with lower... at the moment social is a pretty boring skill"): how good someone is
## at finding things out, 0 to 1, from their effective Social level (Work.effective_level): nothing at
## Social 0, rising evenly to all of it at KNACK_FULL. One reading for everyone, player or villager:
## what a stranger tells when asked what's new and how soon someone opens up fully (News.ask), what a
## chat draws out (News.chatted), how often someone by you mentions something (News._mention), hearing
## of a teacher and being taken on (Seek.acquainted_at, Seek.teach_at, Requests.teach_chance), and
## seeing through a tall tale (Tales.sees_through). Cost: two dictionary reads, and a pow only past
## the soft cap.
const KNACK_FULL := 25.0   # effective Social at which finding things out is as good as it gets (about level 26: past the soft cap, so it keeps rising there, slowly)

static func knack(defs, e) -> float:
	if e == null or defs == null:
		return 0.0
	var lv := float(e.skills.get("social", 0.0))
	if lv <= 0.0:
		return 0.0
	return clampf(Lazy.l("res://sim/systems/work.gd").effective_level(defs, lv) / KNACK_FULL, 0.0, 1.0)


## 0.29: dealing with people is how the Social skill grows (it used to grow only by being
## taught, so nothing could ask for it): a chat, a favour, a gift. `hours` as for any skill.
const CHAT_PRACTICE := 2.0
const KINDNESS_PRACTICE := 2.0
static func practised(defs, e, hours: float) -> void:
	if defs.has("skills", "social"):
		Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, "social", hours)


static func add_moodlet(world, e, value: float, hours: float, why: String) -> void:
	e.moodlets = e.moodlets.filter(func(m): return m.why != why)
	# (0.54) A whole value is kept as an int, as a load brings it back (Entity._whole): a 10.0 for
	# an aim reached (more aims are reached now) made a saved world load other than it was.
	var v = int(value) if value == floorf(value) and absf(value) < 9.0e15 else value
	e.moodlets.append({"value": v, "until": world.time + int(hours * Clock.HOUR), "why": why})
