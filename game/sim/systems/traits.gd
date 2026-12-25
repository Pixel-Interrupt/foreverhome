extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Personality (0.41; playtest: "Some villagers should be pinging maud to learn firebolt or
## ward. all depends on their personality. Do they have personalities?"). Everyone has two
## lasting traits from the config's list (`traits`: bold, steady, caring, curious, ambitious,
## timid; never both of a pair of opposites), kept in `ai.traits`:
##  - map folk have theirs from map.json (`traits`), given to older worlds once on load;
##  - anyone else gets two drawn from their id (a hash, not world.rng: the same person is the
##    same person in every replay, and nothing else's dice change), the first time asked.
## What they do with them:
##  - how they fight (Stances: the bold go in hard, the caring stand by their own, the timid
##    run from what they can't win);
##  - what they live for (Purpose: each trait weights the life aims, `goals` in the config:
##    the curious and the ambitious want a spell);
##  - which spell they'd learn first (Fellowship lessons: the bold a bolt, the caring a ward or
##    a mending);
##  - seeking a teacher (AI `seek_teacher`): someone whose aim is a spell goes to find a caster
##    and talks with them until they're friends; the lessons follow by friendship as ever.

const NONE := {}
const Lazy := preload("res://sim/core/lazy.gd")   # 0.49


static func list(defs) -> Array:
	return defs.config.get("traits", [])


static func def_of(defs, id: String) -> Dictionary:
	for t in list(defs):
		if String(t.id) == id:
			return t
	return NONE


## The two traits someone has (assigned on first asking for those without). 0.54.2: the player's
## are earned from play (systems/nature.gd: `ai.trait_marks` marks them), none to two, and never
## drawn; someone who was the player keeps what they earned and has the rest drawn.
static func of(defs, e) -> Array:
	var have: Array = e.ai.get("traits", [])
	if have.size() >= 2 or list(defs).is_empty() or e.ai.has("trait_marks"):
		return have
	var ids: Array = list(defs).map(func(t): return String(t.id))
	var h: int = absi(int(e.id) * 2654435761 + 40503)
	var first: String = ids[h % ids.size()]
	var opp := String(def_of(defs, first).get("opposite", ""))
	if have.size() == 1:   # (0.54.2: one earned as the player; the second drawn as anyone's, never its opposite)
		first = String(have[0])
		opp = String(def_of(defs, first).get("opposite", ""))
	var rest: Array = ids.filter(func(x): return x != first and x != opp and String(def_of(defs, x).get("opposite", "")) != first)
	if have.size() != 1:
		rest = ids.filter(func(x): return x != first and x != opp)   # (as it always was: the same two for everyone drawn before)
	var second: String = rest[(h / 7) % rest.size()]
	var out := [first, second]
	e.ai["traits"] = out
	return out


static func has(defs, e, trait_id: String) -> bool:
	return trait_id in of(defs, e)


## How much each trait wants a life aim: the product of their `goals` multipliers.
static func goal_mult(defs, e, goal_id: String) -> float:
	var m := 1.0
	for t in of(defs, e):
		m *= float(def_of(defs, t).get("goals", NONE).get(goal_id, 1.0))
	return m


## "bold and caring" (or "" for someone with none: a player yet to earn theirs).
static func words(defs, e) -> String:
	return Words.and_list(of(defs, e).map(func(t): return String(def_of(defs, t).get("label", t)).to_lower()))


## The map's traits for its folk, once, in older worlds (from Magic.populate_map).
static func give_map(defs, e, mp: Dictionary) -> void:
	if mp.get("traits", []).is_empty() or e.ai.get("traits_from_map", false):
		return
	var ok := true
	for t in mp.traits:
		ok = ok and not def_of(defs, String(t)).is_empty()
	if ok:
		e.ai["traits"] = mp.traits.duplicate()
	e.ai["traits_from_map"] = true


# --- seeking a teacher ----------------------------------------------------------------------

const SEEK_EVERY := 2   # days between visits to the teacher they're winning over


## Someone whose aim is a spell and who has no one to learn from yet: the caster they'd go to
## (the nearest who knows a spell they don't, never the dark art alone, not the player), or
## null. Once they're friends who trust each other enough, Fellowship's lessons take over.
static func teacher_to_seek(world, defs, e):
	# 0.49 (speed: asked on every think of someone with a spell for an aim; the phone's log had it
	# at 13 ms a call away): the scripts through Lazy (load() is ~40 µs a call), and whether a
	# caster could teach them read from the caster's own spells (Magic.teachable sorted a copy).

	if e.id == world.pc or not e.alive or e.pos == null or String(e.ai.get("aim", NONE).get("id", "")) != "magic" or not e.spells.is_empty():
		return null   # (Purpose.goal_of is ai.aim; Magic.known is the spells, sorted)
	if world.time - int(e.ai.get("sought_at", -SEEK_EVERY * 86400)) < SEEK_EVERY * 86400:
		return null
	var Social = Lazy.l("res://sim/systems/social.gd")
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	var best = null
	var best_d := INF
	for c in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = c.id
		if c == e or id == world.pc or c.kind != "person" or not c.alive or c.pos == null or c.in_break or c.ai.has("undead"):
			continue
		var can := false
		for sp in c.spells:   # (any the student lacks that isn't the dark art: Magic.teachable's, unsorted)
			if not e.spells.has(sp) and String(defs.get_def("spells", sp).get("kind", "")) != "art":
				can = true
				break
		if not can:
			continue
		if not Social.bonds_between(world, e.id, c.id, "friend").is_empty() and Social.opinion(world, e.id, c.id) >= Fellowship.SPELL_TRUST:
			return null   # a friend they trust who can teach: the lessons will come
		var dd: float = (Vector2(c.pos) - Vector2(e.pos)).length()
		if dd < best_d:
			best = c
			best_d = dd
	return best


## A visit made: they talked (Social.chatted, which warms both); the next in SEEK_EVERY days.
static func visited(world, defs, e, teacher) -> void:
	e.ai["sought_at"] = world.time
	world.record("sought_teacher", [e.id, teacher.id], {})

