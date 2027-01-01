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
	var ids: Array = _drawn(defs)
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
	# 1.3 (solitary_trait): a trait with `draw_every` is left out of the two drawn above (so nobody
	# else's change), and takes the second's place for one in `draw_every`, by its own hash of the id
	# (never beside its opposite). Only those whose traits are drawn from now on: drawn ones are kept.
	for t in list(defs):
		var every := int(t.get("draw_every", 0))
		var tid := String(t.id)
		if every <= 0 or tid == first or String(t.get("opposite", "")) == first or String(def_of(defs, first).get("opposite", "")) == tid:
			continue
		if (absi(int(e.id) * 2246822519 + 3266489917 + tid.hash()) / 131) % every == 0:
			out[1] = tid
			break
	e.ai["traits"] = out
	return out


## The traits drawn by the id's hash (all but those with `draw_every`), in the data's order.
static var _drawn_defs = null
static var _drawn_cache := []

static func _drawn(defs) -> Array:
	if _drawn_defs != defs:
		_drawn_cache = []
		for t in list(defs):
			if int(t.get("draw_every", 0)) <= 0:
				_drawn_cache.append(String(t.id))
		_drawn_defs = defs
	return _drawn_cache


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

	if e.id == world.pc or not e.alive or e.pos == null or not e.ai.has("aim"):
		return null
	var after: Array = Lazy.l("res://sim/systems/wishes.gd").spells_wanted(defs, e)   # 1.6 (second_craft): the spells of a goal of several
	if after.is_empty() and (String(e.ai.aim.get("id", "")) != "magic" or not e.spells.is_empty()):
		return null   # (Purpose.goal_of is ai.aim; Magic.known is the spells, sorted)
	if e.ai.has(ERRAND):   # 1.3.2: on the way already
		var on = errand(world, defs, e)
		if on != null:
			return on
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
			if not e.spells.has(sp) and (after.is_empty() or sp in after) and String(defs.get_def("spells", sp).get("kind", "")) != "art":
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
	return best if best != null and _by_dusk(world, defs, e, best_d) else null


# 1.3.2 (seek_teacher_arrives; the designer: "Ottrek might be bugged... sat there on "off to learn a spell" and
# didn't seem to be doing anything"): nobody ever got there. The teacher stood on a middle tile of a hut, where no
# tile beside them is free, so no walk began; and away from the player each hour starts again at home. Now it is an
# errand, as a paid lesson's (Surplus): `ai.seek_magic` {t: the teacher, until}, kept to until they arrive (or the
# day is out), to the door of whatever the teacher is in.
# Driven by: the purpose need (a spell for an aim). Over-optimised: the walk is a day's work not done at home.

const ERRAND := "seek_magic"
const ERRAND_SCORE := 0.5      # the AI goal's pull once they have set out (as a friend on their way to call)
const LEG := 40                # tiles walked at a time while the teacher is further than that

## Whether a walk of `d` tiles would be over by dark (the road is longer than the crow's way).
static func _by_dusk(world, defs, e, d: float) -> bool:
	var Clock = Lazy.l("res://sim/core/clock.gd")
	var hours: int = ceili(d * 1.3 / maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e))))
	for h in range(1, hours + 1):
		if Clock.daylight(world.time + h * 3600, defs.config.calendar) <= 0.0:
			return false
	return true


static func set_out(world, e, teacher) -> void:
	if not e.ai.has(ERRAND):
		e.ai[ERRAND] = {"t": int(teacher.id), "until": world.time + 86400}


## The teacher they are on their way to, or null (dead, gone, or the day out: the errand is over).
static func errand(world, _defs, e):
	var s: Dictionary = e.ai.get(ERRAND, NONE)
	if s.is_empty():
		return null
	var t = world.entities.get(int(s.get("t", -1)))
	if t != null and t.alive and t.pos != null and world.time < int(s.get("until", 0)):
		return t
	give_up(world, e)
	return null


## No way there, or not in time: not tried again for SEEK_EVERY days.
static func give_up(world, e) -> void:
	e.ai.erase(ERRAND)
	e.ai["sought_at"] = world.time


## Where to stand to talk with `t`: beside them, else at the walls of the building they are deep inside of.
static func door(world, defs, t, from: Vector2i) -> Vector2i:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var spot: Vector2i = Places.by_person(world, defs, t.pos, from)   # 1.6 (come_inside)
	var s = world.structure_at(t.pos) if spot.x < 0 else null
	return Places.beside(world, defs, s, from) if s != null else spot


## Whether `e` is near enough to talk: beside `t`, or against the building `t` is deep inside of.
static func at_door(world, defs, e, t) -> bool:
	if (t.pos - e.pos).length() <= 1.5:
		return true
	var s = world.structure_at(t.pos)
	return s != null and Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos) \
			and Lazy.l("res://sim/systems/places.gd").free_beside(world, Rect2i(t.pos, Vector2i.ONE), e.pos).x < 0


## A step of the way there with the player near (AI): a leg at a time while it is far. False: no way.
static func walk_there(world, defs, e, t) -> bool:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var to := door(world, defs, t, e.pos)
	if to.x >= 0 and maxi(absi(to.x - e.pos.x), absi(to.y - e.pos.y)) > LEG:
		to = Lazy.l("res://sim/systems/raids.gd")._toward(world, e.pos, to, LEG, defs)
	if to.x < 0:
		return false
	var kept: bool = AI.kept_from(world, defs, to)   # (in for the night or a storm: they shelter, the errand stands)
	return AI._walk(world, defs, e, to) or kept


## The hourly tier's (Tiers.step_needs, before the hour's anchor at home): an hour of the way, and the talk
## once there. True when the hour went on it.
static func hour_away(world, defs, e) -> bool:
	if e.in_break or Lazy.l("res://sim/core/clock.gd").daylight(world.time, defs.config.calendar) <= 0.0 or not Lazy.l("res://sim/systems/breaks.gd").survival_met(defs, e):
		return false
	var t = errand(world, defs, e)
	if t == null:
		return false
	var to := door(world, defs, t, e.pos)
	if to.x < 0:
		give_up(world, e)
		return false
	e.pos = Lazy.l("res://sim/systems/raids.gd")._toward(world, e.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	if at_door(world, defs, e, t):
		Lazy.l("res://sim/systems/social.gd").chatted(world, defs, e.id, t.id)
		visited(world, defs, e, t)
	return true


## A visit made: they talked (Social.chatted, which warms both); the next in SEEK_EVERY days.
static func visited(world, defs, e, teacher) -> void:
	e.ai.erase(ERRAND)
	e.ai["sought_at"] = world.time
	world.record("sought_teacher", [e.id, teacher.id], {})

