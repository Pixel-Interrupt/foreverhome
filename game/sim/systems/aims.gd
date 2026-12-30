extends RefCounted
## 0.76 Alchemist (the designer: "follow your dreams, omens, that sort of thing. Life-aim tiers.
## Benefits for realising your life-aims beyond just Mood"; "a merchant shouldn't max their purpose
## at 19"). A life aim (data/goals, systems/purpose.gd) is now a step on a **path** of about three
## tiers. The data drives it: a goal's `tier` (1, or absent: a path's start, open to anyone) and
## `next` (what follows; two or more: a fork, the player's choice, a villager's draw by weight).
##
##  - **Rewards** (a goal's `reward`): a `title` (shown on the talk and character sheets; "{skill}"
##    is the aim's skill), `regard` from the people of their village and those bound to them, once,
##    on reaching it (negative for the dark path: people are wary), and `boons` for good, on existing
##    hooks: `learn` (Work.grow_skill), `yield` (Work.yield_of), `pace` (Work.labour_seconds) in the
##    aim's skill (or `skill`, or `all`), `need` (a `modifiers` entry, source "aim:<goal>": a need
##    that falls slower) and `sight` (tiles more seen as the player walks: Explore.sight_at). Worked
##    out from `ai.achieved` (`sync`) into `ai.boons` {learn|yield|pace: {skill or "*": per mille},
##    sight: tiles} whenever one is reached and on load: whole numbers, no format change.
##  - **The universe conspires** (`daily`, once a day from Purpose.day, never in a think): an aim
##    taken up in the last BEGINNER_DAYS days brings beginner's luck (a yield round a little
##    better); afterwards, a day that advanced the aim (its progress, kept on `ai.aim.p` in per
##    mille, is up on yesterday's) rolls tomorrow's luck: lessons and practice in the aim's skill
##    x LUCK_LEARN, a yield round x LUCK_YIELD, or (the player's) offers of help come more readily
##    (Offers.candidates: the bar LUCK_OFFER lower). `ai.luck` {k, sk} lasts until the next day's
##    part, and makes no event (the player's shows on the Character sheet only); a roll is a hash of the seed, the day and the person (no draw on the world's rng).
##  - **Old saves**: the tier-1 ids are the old aims, so an aim held is tier 1 of its path; a goal
##    reached opens its `next` (`continuations`): a villager with none takes it up (Purpose.day),
##    the player sees it first on the Character sheet. Boons come from what they had reached.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")

const NONE := {}
const NO_LIST := []
const BEGINNER_DAYS := 3
const LUCK_YIELD := 1.2       # a yield round, with luck (and beginner's luck)
const LUCK_LEARN := 1.25      # practice and lessons in the aim's skill, with luck
const LUCK_OFFER := 15.0      # with luck, someone this much short of the bar to offer the player help offers anyway
const SOURCE := "aim:"        # a need boon's modifiers source: "aim:<goal>"
const LUCK_KINDS := ["learn", "yield", "offer"]
const ALL := "*"


# --- the paths -----------------------------------------------------------------------------------

static func tier(defs, id: String) -> int:
	return int(defs.get_def("goals", id).get("tier", 1)) if defs.has("goals", id) else 1


static func next_of(defs, id: String) -> Array:
	return defs.get_def("goals", id).get("next", NO_LIST) if defs.has("goals", id) else NO_LIST


static var _prev_defs = null
static var _prev := {}   # goal id -> the goals it follows on from

## The goals `id` follows on from (none for a path's start).
static func before(defs, id: String) -> Array:
	if not is_same(_prev_defs, defs):
		_prev_defs = defs
		_prev = {}
		for g in defs.ids("goals"):
			for n in next_of(defs, g):
				var l: Array = _prev.get(String(n), [])
				l.append(g)
				_prev[String(n)] = l
	return _prev.get(id, NO_LIST)


## 1.5 (step_says_what, purpose_icons): the first step of the road `id` is on. Where roads join, the one
## `e` came by (a step of it reached), else the first; `id` itself for a road's start.
static func road_of(defs, id: String, e = null) -> String:
	var done: Array = done_ids(e) if e != null else NO_LIST
	var at := id
	var seen := {}
	while not seen.has(at):
		seen[at] = true
		var froms: Array = before(defs, at)
		if froms.is_empty():
			break
		var came := froms.filter(func(g): return String(g) in done)
		at = String(came[0] if not came.is_empty() else froms[0])
	return at


## How many tiers the path has, through `id` (the longest run of `next` from its start).
static func tiers_of(defs, id: String) -> int:
	var most := tier(defs, id)
	var front := [id]
	var seen := {}
	while not front.is_empty():
		var g: String = front.pop_back()
		if seen.has(g):
			continue
		seen[g] = true
		most = maxi(most, tier(defs, g))
		front.append_array(next_of(defs, g))
	return most


static func done_ids(e) -> Array:
	return e.ai.get("achieved", NO_LIST).map(func(a): return String(a.get("id", "")))


## Whether `e` could walk this step at all: the almanac is the player's book alone.
static func open_to(world, defs, e, id: String) -> bool:
	if not defs.has("goals", id):
		return false
	return String(defs.get_def("goals", id).kind) != "almanac" or e.id == world.pc


## The steps that follow on the paths `e` has walked: each `next` of a goal they reached, not
## reached itself nor held now, the latest reached first.
static func continuations(world, defs, e) -> Array:
	var done: Array = done_ids(e)
	var now := String(e.ai.get("aim", NONE).get("id", ""))
	var out := []
	var got: Array = e.ai.get("achieved", NO_LIST)
	for i in range(got.size() - 1, -1, -1):
		for n in next_of(defs, String(got[i].get("id", ""))):
			var id := String(n)
			if not id in done and id != now and not id in out and open_to(world, defs, e, id):
				out.append(id)
	return out


## The skill a later step carries from the step before it, as it was reached ("" none).
static func carried_skill(defs, e, id: String) -> String:
	var froms: Array = before(defs, id)
	var got: Array = e.ai.get("achieved", NO_LIST)
	for i in range(got.size() - 1, -1, -1):
		if String(got[i].get("id", "")) in froms and String(got[i].get("skill", "")) != "":
			return String(got[i].skill)
	return ""


## The skill an aim is in: the one it names (a craft's, a theme's), else the goal's `skill`.
static func aim_skill(defs, g: Dictionary) -> String:
	if g.is_empty():
		return ""
	if String(g.get("skill", "")) != "":
		return String(g.skill)
	return String(defs.get_def("goals", String(g.get("id", ""))).get("skill", "")) if defs.has("goals", String(g.get("id", ""))) else ""


## A villager's pick among a fork's open options, by weight, nature and their village's ways.
static func pick(world, defs, e, options: Array) -> String:
	if options.is_empty():
		return ""
	if options.size() == 1:
		return String(options[0])
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var ws := []
	var total := 0.0
	for id in options:
		var w: float = float(defs.get_def("goals", String(id)).weight) * Traits.goal_mult(defs, e, String(id)) * Bent.aim_mult(world, defs, e, String(id))
		ws.append(w)
		total += w
	if total <= 0.0:
		return String(options[0])
	var r := float(mix(world.world_seed, Clock.day(world.time), int(e.id), 761) % 10000) / 10000.0 * total
	for i in options.size():
		r -= float(ws[i])
		if r <= 0.0:
			return String(options[i])
	return String(options[-1])


# --- rewards -------------------------------------------------------------------------------------

static func reward_of(defs, id: String) -> Dictionary:
	return defs.get_def("goals", id).get("reward", NONE) if defs.has("goals", id) else NONE


## A reached goal's title, its skill put in ("Master of smithing").
static func title_words(defs, id: String, skill: String) -> String:
	var t := String(reward_of(defs, id).get("title", ""))
	if t.contains("{skill}"):
		var sk := skill if skill != "" else String(defs.get_def("goals", id).get("skill", ""))
		t = t.replace("{skill}", String(defs.get_def("skills", sk).get("label", sk)).to_lower() if defs.has("skills", sk) else "a craft")
	return t


## The title `e` goes by: that of the highest tier they have reached (the latest of equals); "" none.
static func title(defs, e) -> String:
	var best := ""
	var bt := 0
	for a in e.ai.get("achieved", NO_LIST):
		var id := String(a.get("id", ""))
		var t := tier(defs, id)
		if t >= bt and String(reward_of(defs, id).get("title", "")) != "":
			bt = t
			var sk := String(a.get("skill", ""))
			if sk == "" and String(defs.get_def("goals", id).kind) == "skill_level":
				sk = _best(e)   # (reached before 0.76 kept the skill)
			best = title_words(defs, id, sk)
	return best


## Everyone whose regard a reached aim moves: the people of their village and those bound to them.
static func knowers(world, e) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var out := []
	var seen := {}
	var h: String = Places.home_id(world, e)
	var near: Array = (Places.members(world, h) if h != "" else NO_LIST).duplicate()
	for b in world.bond_index().get(e.id, NO_LIST):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.kind == "person":
			near.append(o)
	for o in near:
		if o == e or seen.has(o.id) or not o.alive or o.kind != "person":
			continue
		seen[o.id] = true
		out.append(o)
	return out


## On reaching `id` (Purpose._reached): their village's regard, and the boons made again.
static func reached(world, defs, e, id: String) -> void:
	var by := float(reward_of(defs, id).get("regard", 0.0))
	if by != 0.0:
		for o in knowers(world, e):
			Social.shift(world, o.id, e.id, by)
	sync(defs, e)


## `ai.boons` and the need boons' `modifiers` entries, from what `e` has reached.
static func sync(defs, e) -> void:
	var tabs := {"learn": {}, "yield": {}, "pace": {}}
	var sight := 0
	var mods := []
	for a in e.ai.get("achieved", NO_LIST):
		var id := String(a.get("id", ""))
		if not defs.has("goals", id):
			continue
		var sk := String(a.get("skill", ""))
		if sk == "":
			sk = String(defs.get_def("goals", id).get("skill", ""))
		if sk == "" and String(defs.get_def("goals", id).kind) == "skill_level":
			sk = _best(e)   # (reached before 0.76 kept the skill: the one they're best at)
		for b in reward_of(defs, id).get("boons", NO_LIST):
			var k := String(b.kind)
			if tabs.has(k):
				var key := ALL if bool(b.get("all", false)) else String(b.get("skill", sk))
				if key == "":
					continue
				var t: Dictionary = tabs[k]
				t[key] = roundi(float(t.get(key, 1000)) * float(b.mult))
			elif k == "need":
				mods.append({"need": String(b.need), "rate_mult": float(b.mult), "source": SOURCE + id})
			elif k == "sight":
				sight += int(b.tiles)
	var boons := {}
	for k in tabs:
		if not (tabs[k] as Dictionary).is_empty():
			boons[k] = tabs[k]
	if sight > 0:
		boons["sight"] = sight
	if boons.is_empty():
		e.ai.erase("boons")
	else:
		e.ai["boons"] = boons
	var have: Array = e.modifiers.filter(func(m): return String(m.get("source", "")).begins_with(SOURCE))
	if JSON.stringify(have) == JSON.stringify(mods):
		return
	for m in have:
		e.modifiers.erase(m)
	e.modifiers.append_array(mods)


static func _best(e) -> String:
	var best := ""
	var lv := -1.0
	var keys: Array = e.skills.keys()
	keys.sort()
	for sk in keys:
		if float(e.skills[sk]) > lv:
			best = sk
			lv = float(e.skills[sk])
	return best


## On load: everyone's boons as the data says now.
static func sync_all(world, defs) -> void:
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and (e.ai.has("achieved") or e.ai.has("boons")):
			sync(defs, e)


# --- the hooks (a dictionary look for most people: nothing reached, no luck) ---------------------

static func _tab(e, kind: String, skill: String) -> float:
	var b = e.ai.get("boons")
	if b == null:
		return 1.0
	var t = b.get(kind)
	if t == null:
		return 1.0
	return float(t.get(skill, 1000)) * float(t.get(ALL, 1000)) / 1000000.0


## Work.grow_skill: learning `skill` (practice and lessons).
static func learn_mult(e, skill: String) -> float:
	var m := _tab(e, "learn", skill)
	var l = e.ai.get("luck")
	if l != null and String(l.get("k", "")) == "learn" and String(l.get("sk", "")) == skill:
		m *= LUCK_LEARN
	return m


## Work.yield_of: a round's yield in `skill`.
static func yield_mult(e, skill: String) -> float:
	var m := _tab(e, "yield", skill)
	if e.ai.has("blessed"):   # 0.81: an answered prayer (systems/gods.gd)
		m *= Lazy.l("res://sim/systems/gods.gd").blessed_mult(e, "yield", skill)
	var l = e.ai.get("luck")
	if l != null and String(l.get("k", "")) == "yield" and (String(l.get("sk", "")) == "" or String(l.get("sk", "")) == skill):
		m *= LUCK_YIELD
	return m


## Work.labour_seconds: the pace of work in `skill`.
static func pace_mult(e, skill: String) -> float:
	if e.ai.has("blessed"):   # 0.81: an answered prayer (systems/gods.gd)
		return _tab(e, "pace", skill) * Lazy.l("res://sim/systems/gods.gd").blessed_mult(e, "pace", skill)
	return _tab(e, "pace", skill)


## Explore.sight_at: tiles more the player sees.
static func sight_bonus(e) -> int:
	var b = e.ai.get("boons")
	return int(b.get("sight", 0)) if b != null else 0


## Offers.candidates: how far the bar to offer the player help comes down today.
static func offer_ease(world) -> float:
	var pc = world.pc_entity()
	if pc == null:
		return 0.0
	var l = pc.ai.get("luck")
	return LUCK_OFFER if l != null and String(l.get("k", "")) == "offer" else 0.0


# --- the day -------------------------------------------------------------------------------------

## Once a day for someone with an aim (Purpose.day; `p` its progress now): tomorrow's luck.
static func daily(world, defs, e, g: Dictionary, p: float) -> void:
	e.ai.erase("luck")
	if g.is_empty():
		return
	var pm := roundi(clampf(p, 0.0, 1.0) * 1000.0)
	var was := int(g.get("p", -1))
	g["p"] = pm
	var sk := aim_skill(defs, g)
	if world.time - int(g.get("since", world.time)) < BEGINNER_DAYS * Clock.DAY:
		e.ai["luck"] = {"k": "yield", "sk": sk, "b": 1}   # beginner's luck
		return
	if was < 0 or pm <= was:
		return
	var k: String = LUCK_KINDS[mix(world.world_seed, Clock.day(world.time), int(e.id), 762) % LUCK_KINDS.size()]
	if k == "offer" and e.id != world.pc:
		k = "learn"
	if k == "learn" and sk == "":
		k = "yield"
	e.ai["luck"] = {"k": k, "sk": sk}   # (no event: the player sees it on the Character sheet, quietly)


## A whole number from a few (no draw on the world's rng: the rolls here leave it alone).
static func mix(a: int, b: int, c: int, d: int) -> int:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 50331653)
	h ^= h >> 13
	h *= 1540483477
	h ^= h >> 15
	return h & 0x7fffffffffffffff
