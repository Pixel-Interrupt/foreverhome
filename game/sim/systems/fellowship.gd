extends RefCounted
## Villagers' own social lives (0.31; the design's "same rules for everyone", 4.6/4.7, and
## 4.2.2: spells "pass person to person through bonds, and can die out").
##
## Until now only the player asked anyone for anything: no friendship, partnership or
## lesson ever formed between two villagers after the map's own. Once a day, live and in
## the day step, this does for them what the player does with Requests:
##  - Friends: two people who each think FRIEND_AT of the other may become friends
##    (FRIEND_CHANCE a day), up to MAX_FRIENDS each. Friendship then ends by the bond's own
##    data (opinion below 0), as the player's do.
##  - Partners: friends who each think PARTNER_AT of the other, both free and of an age to
##    have children, may become partners (PARTNER_CHANCE a day). Children come of
##    partners (`births`), raised away and coming home grown as before (design 4.11). The
##    player can ask a friend (Requests `partner`); the player's children are theirs too.
##  - Lessons: someone who knows a skill (or a spell) better than a friend, partner or
##    housemate who thinks well of them may give them an evening's lesson (TEACH_CHANCE a
##    day; one a day per teacher) by the same rules as a lesson given to the player: a
##    gated skill counts hours towards being unlocked, a spell's hours count towards
##    knowing it (and the student pays its learn cost: magic needs balance, so a villager
##    takes on a spell only from someone they trust, and at most MAX_SPELLS of them), an
##    ordinary skill grows. So what Maud knows can outlive her, or die with her.
## Not the player's character (the player asks for themselves), not a trader passing through.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Magic := preload("res://sim/systems/magic.gd")

const FRIEND_AT := 35.0
const FRIEND_CHANCE := 0.15
const MAX_FRIENDS := 5
const PARTNER_AT := 65.0
const PARTNER_CHANCE := 0.05
const TEACH_CHANCE := 0.25
const LESSON_HOURS := 2.0        # an evening's lesson
const TEACH_TRUST := 15.0        # what the teacher must think of the student (a housemate, at the floor of regard, is enough)
const WISHES := "res://sim/systems/wishes.gd"   # 1.6: the lessons a life's goal asks for
const SPELL_TRUST := 50.0        # what a student must think of a teacher to take on a spell's price
const MAX_SPELLS := 2            # a villager won't carry more than this many learn costs


static func _settled(world, e) -> bool:
	return e.kind == "person" and e.alive and e.id != world.pc and not e.in_break \
			and not e.ai.has("trader") and not e.ai.has("wandering") and not e.ai.has("undead")


## The whole day: friendships, partnerships, then lessons.
## 0.32+ (the century skip's speed): while the years are skipped, the friendships and
## lessons are weighed every SKIP_EVERY days with the chances scaled to match, the same in
## expectation. Live, every day.
const SKIP_EVERY := 3
static var _scale := 1.0

static func day(world, defs) -> void:
	if Features.off.has("fellowship"):
		return
	_scale = 1.0
	if world.skipping:
		var Clock_ = Clock
		if Clock_.day(world.time) % SKIP_EVERY != 0:
			provide(world, defs)   # (the hungry are fed every day)
			return
		_scale = float(SKIP_EVERY)
	var people := []
	for id in world.entity_ids():
		var e = world.entities[id]
		if _settled(world, e):
			people.append(e)
	var Night = Lazy.l("res://sim/systems/night.gd")
	if Night.part != "":
		_part_day(world, defs, people, Night)
		return
	_hearth(world, defs, people)
	_friendships(world, defs, people)
	# 0.46 (learning): who knows what at each home, once for the day's lessons and focus (the
	# player counts toward their household's knowing, though they choose their own lessons).
	var Leanings = Lazy.l("res://sim/systems/leanings.gd")
	var pc = world.pc_entity()
	var cen: Dictionary = Leanings.census(world, defs, people + ([pc] if pc != null and pc.alive and not pc in people else []))
	_lessons(world, defs, people, cen)
	Leanings.day(world, defs, people, cen)
	provide(world, defs)


## 0.55: one part of the night (systems/night.gd): the hearths of its homes, the friendships
## each of its people weighs with someone later in the list, the lessons its people give (to
## anyone of their circle), its people's focus. The census is of the homes those lessons reach
## (each home whole, as the day's census has it). Feeding the hungry (`provide`) has its own minute.
static func _part_day(world, defs, people: Array, Night) -> void:
	var mine := {}
	var mine_people := []
	for e in people:
		if Night.mine(e):
			mine[e.id] = true
			mine_people.append(e)
	var pc = world.pc_entity()
	var with_pc: Array = people + ([pc] if pc != null and pc.alive and not pc in people else [])
	var Sim = Lazy.l("res://sim/sim.gd")
	var t := Time.get_ticks_usec() if Sim.profiling else 0
	_hearth(world, defs, mine_people)
	if mine_people.is_empty():
		return
	_friendships(world, defs, people, mine)
	if Sim.profiling: t = Sim._lap("night fellowship: friendships", t)
	var homes := {}
	for e in mine_people:
		homes[Places.home_id(world, e)] = true
	var Leanings = Lazy.l("res://sim/systems/leanings.gd")
	var cen: Dictionary = Leanings.census(world, defs, _of_homes(world, with_pc, homes))
	cen["@people"] = with_pc   # (_lessons adds the row of a student's home elsewhere when a lesson reaches it)
	if Sim.profiling: t = Sim._lap("night fellowship: census", t)
	_lessons(world, defs, people, cen, mine)
	if Sim.profiling: t = Sim._lap("night fellowship: lessons", t)
	Leanings.day(world, defs, mine_people, cen)
	if Sim.profiling: t = Sim._lap("night fellowship: leanings", t)


## 0.41: the spells someone would learn first, by their traits: the bold a combat spell, the
## caring a ward or a mending; otherwise as listed.
## 0.42: what each nature reaches for first, by the spell's effect ("bolt" is every combat
## spell): the bold and the ambitious a bolt; the caring what shields and heals (and calms);
## the timid what keeps harm off; the steady the household's arts (the field, the store, the
## hearth); the curious light and far sight. A person's first trait leads, then their second.
const NATURE_SPELLS := {
	"bold": ["bolt"], "ambitious": ["bolt"],
	"caring": ["ward", "mend", "knit", "calm"],
	"timid": ["calm", "ward"],
	"steady": ["quicken", "keep", "warmth"],
	"curious": ["sight", "light"],
}


static func _by_nature(defs, e, spells: Array) -> Array:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var out := []
	for sp in Lazy.l(WISHES).spells_wanted(defs, e):   # 1.6 (second_craft): their life's goal's before any
		if sp in spells:
			out.append(sp)
	for t in Traits.of(defs, e):
		var wants: Array = NATURE_SPELLS.get(String(t), [])
		for sp in spells:
			var d: Dictionary = defs.get_def("spells", sp)
			var fx := "bolt" if String(d.get("kind", "")) == "combat" else String(d.get("effect", {}).get("type", ""))
			if fx in wants and not out.has(sp):
				out.append(sp)
	for sp in spells:
		if not out.has(sp):
			out.append(sp)
	return out


## 0.40 (playtest: "Housemates should be able to partner up. I don't mind if that takes months or
## years"). In their world the four living with the player held each other at 0: nothing built
## regard between housemates, so nobody under one roof could become friends, let alone
## partners. Now a shared hearth does, a little every day, both ways: HEARTH_WARMTH x the
## pair's own affinity (a stable 0.5..1.5 from their ids: some get on, some never quite do),
## up to HEARTH_CAP, never for someone who dislikes the other. Against the daily drift (0.5)
## a pair that gets on is friends in about a year and partners in another; an average pair
## takes about twice that; a poor match stays acquaintances.
const HEARTH_WARMTH := 1.0
const HEARTH_CAP := 80.0


static func _hearth(world, defs, people: Array) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var by_home := {}
	for e in people:
		var h: String = Places.home_id(world, e)
		if h == "" or Places.is_group_home(h):
			continue
		if not by_home.has(h):
			by_home[h] = []
		by_home[h].append(e)
	var pc = world.pc_entity()
	if pc != null and pc.alive:   # the player shares the hearth too (parity)
		var ph: String = Places.home_id(world, pc)
		if by_home.has(ph) and not pc in by_home[ph]:
			by_home[ph].append(pc)
	# 0.46 (speed): everyone here is a person, so Social.opinion/shift come down to the
	# opinions table itself (as_person only stands a group's leader in for the group).
	var ops: Dictionary = world.opinions
	for h in by_home:
		var mem: Array = by_home[h]
		for i in mem.size():
			for j in range(i + 1, mem.size()):
				var a: int = mem[i].id
				var b: int = mem[j].id
				var warmth := HEARTH_WARMTH * affinity(a, b) * _scale
				for k in [Vector2i(a, b), Vector2i(b, a)]:
					var v: float = ops.get(k, 0.0)
					if v >= 0.0 and v < HEARTH_CAP:
						ops[k] = clampf(v + minf(warmth, HEARTH_CAP - v), -100.0, 100.0)


## How well two people get on, 0.5..1.5, the same both ways and for ever (a hash of their ids:
## no draw from world.rng, so nothing else's dice change).
static func affinity(a: int, b: int) -> float:
	var lo := mini(a, b)
	var hi := maxi(a, b)
	var h: int = (lo * 73856093) ^ (hi * 19349663)
	return 0.5 + float(absi(h) % 1001) / 1000.0


## 0.31 (the design review: `provide_food` was an obligation in the bond data that nothing
## did). Once a day, whoever holds a bond's provide_food obligation (an employer to an
## employee, a parent to a child) sees to the other when they are hungry and the provider
## has food to spare: honoured by regard like every obligation, else broken (and seen).
static func provide(world, defs) -> void:
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	for b in world.bonds.duplicate():
		for i in _providers(defs, String(b.type)):
			var giver = world.entities.get(int(b.a) if i == 0 else int(b.b))
			var taker = world.entities.get(int(b.b) if i == 0 else int(b.a))
			if giver == null or taker == null or not giver.alive or not taker.alive or giver.id == world.pc:
				continue
			if taker.kind != "person" or float(taker.needs.get("food", 100.0)) >= 40.0:
				continue
			if Requests._spare_food(world, defs, giver).is_empty():
				continue   # nothing to spare: not a broken word, just hard times
			if Social.honour(world, defs, b, giver.id, "provide_food", taker.id):
				var gave: Dictionary = Requests._give_food(world, defs, giver, taker)
				if not gave.is_empty():
					world.record("provided", [giver.id, taker.id], {"type": b.type, "items": gave}, false)
			# (Social.honour has already counted a refusal as a broken word.)


## 0.46 (speed): which sides of a bond type hold a provide_food obligation (role indices, in
## the data's order; none for a symmetric type). Fixed by the data: provide() asked every bond
## every day.
static var _providers_defs = null
static var _providers_cache := {}

static func _providers(defs, type: String) -> Array:
	if _providers_defs != defs:
		_providers_cache = {}
		_providers_defs = defs
	var got = _providers_cache.get(type)
	if got != null:
		return got
	var out := []
	var d: Dictionary = defs.get_def("bonds", type)
	if not d.is_empty() and not d.get("symmetric", false):
		var roles: Array = d.roles.keys()
		for i in roles.size():
			var obs: Array = d.roles[roles[i]].get("obligations", [])
			if obs.any(func(o): return String(o.action) == "provide_food"):
				out.append(i)
	_providers_cache[type] = out
	return out


static func friends_of(world, e) -> int:
	return Social.bonds_of(world, e.id, "friend").size()


static func partner_of(world, e):
	if not defs_has_partner(world):
		return null
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive:
			return o
	return null


## 0.85: every living partner of `e`, in bond order (partner_of is the first of them).
static func partners_of(world, e) -> Array:
	var out := []
	if not defs_has_partner(world):
		return out
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive:
			out.append(o)
	return out


## 0.85 (more than one partner; the designer: "very rare, by personality; the player is free; no
## jealousy"): how many partners `e` has, the living and any gone home beyond the map.
static func partner_count(world, e) -> int:
	var n := 0
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and (o.alive or Lazy.l("res://sim/systems/settling.gd").abroad(o)):
			n += 1
	return n


## 0.85: an open heart: someone whose nature holds every trait of `partners.more_traits`
## (curious and caring: never both of a pair of opposites, so about one in ten). The player
## always is.
static func open_hearted(world, defs, e) -> bool:
	if e.id == world.pc:
		return true
	var want: Array = defs.config.get("partners", {}).get("more_traits", [])
	if want.is_empty():
		return false
	# (a read: someone whose traits haven't been asked yet keeps none written, so the saved world
	# is the same as before for anyone this only looks at)
	var had: bool = e.ai.has("traits")
	var have: Array = Lazy.l("res://sim/systems/traits.gd").of(defs, e)
	if not had:
		e.ai.erase("traits")
	for t in want:
		if not String(t) in have:
			return false
	return true


## 0.85: may `e` take a partner now? Anyone with none; else an open heart with fewer than
## `partners.more_most` (the player: no bar), and no one else at their village already living
## with more than one (one such household a village at most, often none). No jealousy: those they
## already have think no less of them.
static func may_take_another(world, defs, e) -> bool:
	var n := partner_count(world, e)
	if n == 0:
		return true
	if e.id == world.pc:
		return true
	if not open_hearted(world, defs, e) or n >= int(defs.config.get("partners", {}).get("more_most", 1)):
		return false
	var home := Places.home_id(world, e)
	if home == "":
		return true
	for o in Places.members(world, home):
		if o != e and o.kind == "person" and o.alive and o.id != world.pc and partner_count(world, o) > 1:
			return false
	return true


static func defs_has_partner(world) -> bool:
	return world._defs != null and world._defs.has("bonds", "partner")


static func _age(world, defs, e) -> float:
	return float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))


## Can these two have children together, age-wise (the chronicle's parent ages)? 0.38: any two
## adults within the span (playtest: "anyone 18-65 can have kids"); there is no age gap rule.
static func of_an_age(world, defs, a, b) -> bool:
	var span: Array = defs.config.chronicle.parent_age_years
	var aa := _age(world, defs, a)
	var ab := _age(world, defs, b)
	return aa >= float(span[0]) and aa <= float(span[1]) and ab >= float(span[0]) and ab <= float(span[1])


static func _friendships(world, defs, people: Array, mine = null) -> void:
	world._defs = defs
	var has_friend: bool = defs.has("bonds", "friend")
	var has_partner: bool = defs.has("bonds", "partner")
	# 0.46 (speed: every pair of the living, every third day of a skip): the opinions read
	# straight from the table (all persons: Social.opinion's group rule doesn't arise), who are
	# friends from one pass over the bonds, and each one's friend count and whether they have a
	# partner worked out once and kept up to date as bonds form here. The same answers.
	var ops: Dictionary = world.opinions
	var friend_pairs := {}
	for bd in world.bonds:
		if bd.type == "friend":
			friend_pairs[Vector2i(bd.a, bd.b)] = true
			friend_pairs[Vector2i(bd.b, bd.a)] = true
	var n_friends := {}   # id -> friends_of
	var partnered := {}   # id -> partner_of != null
	# 0.55 (speed for a bigger world: every pair of the living was ~n²/2 lookups, 27,000 pairs
	# at 234 people): a pair is weighed only when both think FRIEND_AT or more of the other, and
	# an opinion never met is 0, so only the pairs the opinions table holds both ways can pass.
	# Those are found from the table in one pass (`_warm_pairs`) and taken in the very order of
	# the scan of every pair (i, then j above i, by place in `people`): the same draws, the same
	# bonds. Nothing below changes an opinion.
	var warm := _warm_pairs(ops, people) if mine == null else _warm_pairs_of(world, ops, people, mine)
	for i in warm.size():
		var later: PackedInt32Array = warm[i]
		if later.is_empty():
			continue
		var a = people[i]
		if mine != null and not mine.has(a.id):
			continue   # 0.55: (the night's parts: a pair is weighed in the part of the earlier of the two)
		for j in later:
			var b = people[j]
			var ab: float = ops.get(Vector2i(a.id, b.id), 0.0)
			var ba: float = ops.get(Vector2i(b.id, a.id), 0.0)
			if minf(ab, ba) < FRIEND_AT:
				continue
			if not friend_pairs.has(Vector2i(a.id, b.id)):
				if not has_friend or _count_friends(world, a, n_friends) >= MAX_FRIENDS or _count_friends(world, b, n_friends) >= MAX_FRIENDS:
					continue
				if world.rng.randf() < minf(0.95, FRIEND_CHANCE * _scale):
					Social.form(world, "friend", a.id, b.id)
					friend_pairs[Vector2i(a.id, b.id)] = true
					friend_pairs[Vector2i(b.id, a.id)] = true
					n_friends[a.id] = int(n_friends[a.id]) + 1
					n_friends[b.id] = int(n_friends[b.id]) + 1
				continue
			if has_partner and minf(ab, ba) >= PARTNER_AT and _free_to_partner(world, defs, a, partnered) and _free_to_partner(world, defs, b, partnered) \
					and of_an_age(world, defs, a, b) and world.rng.randf() < minf(0.95, PARTNER_CHANCE * _scale):
				Social.form(world, "partner", a.id, b.id)
				partnered[a.id] = true
				partnered[b.id] = true


## 0.55: for each place i in `people`, the places j > i (ascending) of those who and whom
## both hold the other at FRIEND_AT or more in `ops`: every pair the scan of all pairs would
## get past its first test, and no other.
static func _warm_pairs(ops: Dictionary, people: Array) -> Array:
	var index := {}
	for i in people.size():
		index[int(people[i].id)] = i
	var out := []
	out.resize(people.size())
	for i in people.size():
		out[i] = PackedInt32Array()
	var keys: Array = ops.keys()
	var values: Array = ops.values()
	for n in keys.size():
		if float(values[n]) < FRIEND_AT:
			continue
		var k: Vector2i = keys[n]
		var ia = index.get(k.x)
		var ib = index.get(k.y)
		if ia == null or ib == null or int(ia) >= int(ib):
			continue   # (each pair once: from the earlier of the two)
		if float(ops.get(Vector2i(k.y, k.x), 0.0)) < FRIEND_AT:
			continue
		out[ia].append(int(ib))
	for i in out.size():
		if out[i].size() > 1:
			out[i].sort()
	return out


## 0.55: `_warm_pairs` for the night's part `mine` (the pairs whose earlier is one of them),
## read from what each of them holds (Night.holders), not every opinion in the world.
static func _warm_pairs_of(world, ops: Dictionary, people: Array, mine: Dictionary) -> Array:
	var index := {}
	for i in people.size():
		index[int(people[i].id)] = i
	var out := []
	out.resize(people.size())
	for i in people.size():
		out[i] = PackedInt32Array()
	var hold: Dictionary = Lazy.l("res://sim/systems/night.gd").holders(world)
	for id in mine:
		var ia = index.get(id)
		if ia == null:
			continue
		for k in hold.get(id, []):
			if float(ops[k]) < FRIEND_AT:
				continue
			var ib = index.get(k.y)
			if ib == null or int(ia) >= int(ib):
				continue
			if float(ops.get(Vector2i(k.y, k.x), 0.0)) < FRIEND_AT:
				continue
			out[ia].append(int(ib))
	for i in out.size():
		if out[i].size() > 1:
			out[i].sort()
	return out


static func _count_friends(world, e, memo: Dictionary) -> int:
	if not memo.has(e.id):
		memo[e.id] = friends_of(world, e)
	return memo[e.id]


static func _has_partner(world, e, memo: Dictionary) -> bool:
	if not memo.has(e.id):
		memo[e.id] = partner_of(world, e) != null or Lazy.l("res://sim/systems/settling.gd").partner_away(world, e) != null   # 0.56: one gone home beyond the map is still theirs
	return memo[e.id]


## 0.85: free to become partners here: no partner (the memo, as ever), or an open heart who may
## take another (`may_take_another`; asked only of the already partnered, so rarely).
static func _free_to_partner(world, defs, e, memo: Dictionary) -> bool:
	if not _has_partner(world, e, memo):
		return true
	return open_hearted(world, defs, e) and may_take_another(world, defs, e)


## Who `e` might give a lesson to: friends, a partner, people of their home.
static func _circle(world, e, people: Array, groups := {}) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	var near := {}   # 0.42 (speed): their friends and partner, once, not a bond lookup a pair
	for b in Social.bonds_of(world, e.id):
		if b.type == "friend" or b.type == "partner":
			near[Social.other(b, e.id)] = true
	if groups.is_empty():
		groups = _groups(world, people)
	# 0.46 (speed): only those who could be close (of their home, or a friend or partner), by
	# their place in `people`, so the circle comes out in the same order as a scan of everyone.
	var at: Array = groups.by_home.get(home, []).duplicate() if home != "" else []
	for id in near:
		var i = groups.index.get(id)
		if i != null and not at.has(i):
			at.append(i)
	at.sort()
	var ops: Dictionary = world.opinions   # (all persons: Social.opinion is the table's entry)
	for i in at:
		var o = people[i]
		if o == e:
			continue
		if float(ops.get(Vector2i(e.id, o.id), 0.0)) >= TEACH_TRUST:
			out.append(o)
	return out


## 0.46 (speed): {"index": id -> place in `people`, "by_home": home id -> [places, in order]},
## once for a day's lessons (a lesson moves nobody).
static func _groups(world, people: Array) -> Dictionary:
	var index := {}
	var by_home := {}
	for i in people.size():
		var o = people[i]
		index[o.id] = i
		var h: String = Places.home_id(world, o)
		if not by_home.has(h):
			by_home[h] = []
		by_home[h].append(i)
	return {"index": index, "by_home": by_home}


## What `teacher` could teach `student` now: {"skill"} or {"plan"} or {"spell"} or {}.
## A gated skill the student hasn't, then a plan, then a spell (if the student would take it
## on), then an ordinary skill where the teacher is well ahead.
## 0.46 (learning, systems/leanings.gd): a villager is taught by what they want (their nature x
## how few at home know it): of the gated skills the teacher has, only one they'd take up (the
## most wanted), and of the ordinary ones, drawn by want x how far ahead the teacher is
## (`roll`, a draw from world.rng the caller makes; without one, the most wanted). `cen` is the
## day's census (Leanings.census), else worked out for the student's home.
const GAP_FULL := 10.0   # a teacher this far ahead or more counts as far ahead
const RECIPE_SHARE := 0.5   # 0.68: of a lesson's draws, the share that passes on a recipe the teacher knows

static func lesson_for(world, defs, teacher, student, roll := -1.0, cen := {}) -> Dictionary:
	var skills := _skills(defs)   # [id, taught_gated], listed order
	var Leanings = Lazy.l("res://sim/systems/leanings.gd")
	var leaning: bool = student.id != world.pc
	if leaning and cen.is_empty():
		cen = Leanings.census_of(world, defs, student)
	var best_g := ""
	var best_gv := 0.0
	for row in skills:
		var sk: String = row[0]
		if row[1] and float(teacher.skills.get(sk, -1.0)) >= 1.0 and not student.skills.has(sk):
			if not leaning:
				return {"skill": sk}
			var needed: float = need_mult(world, defs, student, sk)   # 0.99 (asked_to_teach): what their village needs
			if not student.learning.has(sk) and needed <= 1.0 and not Leanings.takes_up(world, defs, student, sk, cen):
				continue   # (one begun is seen through; one their village needs is taken up)
			var gv: float = Leanings.want(world, defs, student, sk, cen) * needed
			if gv > best_gv:
				best_g = sk
				best_gv = gv
	if best_g != "":
		return {"skill": best_g}
	# 0.37: building plans pass on as skills do; 0.68: and recipes (systems/knowledge.gd): `plan` is
	# a knowledge key. A building's plan first, as before; a recipe (those of the skills the student
	# has most of first) RECIPE_SHARE of the time, so skills are still taught while recipes are
	# there to pass on (`roll` rescaled for the rest; with no roll, a recipe first)
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var keys: Array = Knowledge.teachable(defs, teacher, student)
	for t in keys:
		if String(t).begins_with(Knowledge.STRUCTURE):
			return {"plan": t}
	if not keys.is_empty():
		if roll < RECIPE_SHARE:
			return {"plan": keys[0]}
		roll = (roll - RECIPE_SHARE) / (1.0 - RECIPE_SHARE)
	if student.skills.has(Magic.SKILL) and Social.opinion(world, student.id, teacher.id) >= SPELL_TRUST \
			and Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, student) and Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, teacher) \
			and Magic.known(student).size() < MAX_SPELLS:
		for sp in _by_nature(defs, student, Magic.teachable(defs, teacher, student)):   # 0.41: the bold a bolt first, the caring a ward or a mending
			if Magic.can_learn(defs, student, sp) != "":
				continue
			var Dark = Lazy.l("res://sim/systems/dark.gd")
			if Dark.is_art(defs, sp) and not Lazy.l("res://sim/systems/hollow.gd").teaches_art(world, defs, teacher, student):
				continue  # the hollow art is never passed on quietly (0.86: but among friends come round to it, it is)
			return {"spell": sp}
	var best := ""
	var best_gap := 2.0
	var opts := []
	var total := 0.0
	for row in skills:
		var sk: String = row[0]
		if row[1] and not student.skills.has(sk):
			continue
		var gap: float = float(teacher.skills.get(sk, 0.0)) - float(student.skills.get(sk, 0.0))
		if float(teacher.skills.get(sk, 0.0)) < 3.0 or gap <= 2.0:
			continue
		if leaning and not Leanings.open_to(student, sk):
			continue   # 0.46: they know enough things well; they deepen those
		if not leaning:
			if gap > best_gap:
				best = sk
				best_gap = gap
			continue
		var v: float = Leanings.want(world, defs, student, sk, cen) * minf(gap, GAP_FULL) / GAP_FULL * need_mult(world, defs, student, sk)   # (0.99: x their village's need)
		opts.append([sk, v])
		total += v
	if leaning and not opts.is_empty():
		if roll < 0.0:
			var top: Array = opts[0]
			for o in opts:
				if float(o[1]) > float(top[1]):
					top = o
			return {"skill": String(top[0])}
		var r := roll * total
		for o in opts:
			r -= float(o[1])
			if r <= 0.0:
				return {"skill": String(o[0])}
		return {"skill": String(opts[-1][0])}
	return {"skill": best} if best != "" else {}


## 0.46 (speed): [skill id, taught_gated] in listed order: fixed by the data.
static var _skills_defs = null
static var _skills_cache := []

static func _skills(defs) -> Array:
	if _skills_defs != defs:
		_skills_cache = []
		for sk in defs.listed("skills"):
			if not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(String(sk)):
				continue   # 1.6: a gathering skill grows by doing alone
			_skills_cache.append([String(sk), bool(defs.get_def("skills", sk).get("taught_gated", false))])
		_skills_defs = defs
	return _skills_cache


## 0.55: the settled (and the player) of the given homes, in order: those a census row counts.
static func _of_homes(world, with_pc: Array, homes: Dictionary) -> Array:
	var out := []
	for o in with_pc:
		if homes.has(Places.home_id(world, o)):
			out.append(o)
	return out


static func _lessons(world, defs, people: Array, cen := {}, mine = null) -> void:
	var groups := _groups(world, people)   # 0.46 (speed): a lesson moves nobody
	var taught := {}   # 0.99: who gave a lesson today (one a day a teacher, asked or not)
	var all_people: Array = cen.get("@people", [])
	if mine != null:
		cen.erase("@people")
	for t in people:
		if mine != null and not mine.has(t.id):
			continue   # 0.55: (the night's parts: a teacher's lessons in their own part)
		var kindly: bool = Lazy.l(WISHES).wants_love(defs, t)   # 1.6 (long_to_be_loved): oftener, and first whoever thinks least of them
		if world.rng.randf() >= minf(0.95, TEACH_CHANCE * _scale * _lore_mult(world, defs, t, people, groups) * (Lazy.l(WISHES).KIND_TEACHES if kindly else 1.0)):
			continue
		var circle := _circle(world, t, people, groups)
		if circle.is_empty():
			continue
		var s = circle[world.rng.randi_range(0, circle.size() - 1)]
		if kindly:
			for o in circle:
				if Social.opinion(world, o.id, t.id) < Social.opinion(world, s.id, t.id):
					s = o
		if mine != null:   # 0.55: (a student of another home: that home's census row, as the day's census has it)
			var sh := Places.home_id(world, s)
			if sh != "" and not cen.has(sh):
				cen.merge(Lazy.l("res://sim/systems/leanings.gd").census(world, defs, _of_homes(world, all_people, {sh: true})))
		var what := lesson_for(world, defs, t, s, world.rng.randf(), cen)
		if what.is_empty():
			continue
		give(world, defs, t, s, what, LESSON_HOURS)
		taught[t.id] = true
	_asked_lessons(world, defs, people, groups, cen, mine, taught)   # 0.99 (asked_to_teach): and those asked for
	# 1.1 (no_sleep_lessons; the designer, 2026-12-23, on a housemate learning Oaksinging from the
	# sleeping player: "...osmosis while I'm asleep is a bit weird"): the
	# player gives no lesson here. 0.96's evening lore (`_pc_lore`: a skill the player brought home
	# from a seeking band, taught to a housemate unasked at any level) is gone. The player teaches
	# only by offering (Tutor) or being asked (Offers, Requests), at Tutor.TEACH_LEVEL like any
	# skill; a villager's brought skill is still lore (`_lore_mult`).
	# Ties and cost: Tutor's offers and Fellowship.asks_pc carry the player's teaching; a call and a
	# roll less a night.


## 0.37 (the household's priorities: "spreading my magic knowledge"): someone of LORE_AGE or
## more who alone of their home knows a spell or a building's plan teaches LORE_MULT as often.
const LORE_AGE := 50.0
const LORE_MULT := 2.0

static func _lore_mult(world, defs, t, people: Array, groups := {}) -> float:
	if not t.ai.get("brought", NO_BROUGHT).is_empty() and not brought_alone(world, t).is_empty():
		return LORE_MULT   # 0.96: a skill brought home by a seeking band (systems/seek.gd), alone of home knowing it: at any age
	if _age(world, defs, t) < LORE_AGE:
		return 1.0
	var home := Places.home_id(world, t)
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")   # 0.68: recipes too
	var mine: Array = Magic.known(t) + Knowledge.known(defs, t)
	if mine.is_empty():
		return 1.0
	if groups.is_empty():
		groups = _groups(world, people)
	for i in groups.by_home.get(home, []):   # (0.46: those of their home, in order)
		var o = people[i]
		if o == t:
			continue
		mine = mine.filter(func(k): return not (k in o.spells or (k.contains(":") and Knowledge.knows(world, defs, o, k))))
	return LORE_MULT if not mine.is_empty() else 1.0


const NO_BROUGHT := []


## 0.96: the skills `t` brought home from a seeking band (`ai.brought`) that nobody else of their home
## knows yet, in the order brought.
static func brought_alone(world, t) -> Array:
	var out := []
	var home := Places.home_id(world, t)
	if home == "" or Places.is_group_home(home):
		return out
	var folk: Array = Places.members(world, home)
	for sk in t.ai.get("brought", NO_BROUGHT):
		if not folk.any(func(o): return o != t and float(o.skills.get(String(sk), 0.0)) >= 1.0):
			out.append(String(sk))
	return out


static func of_an_age_to_learn(world, defs, o) -> bool:
	return Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, o)


## A lesson of `hours`, by the same rules as Sim.lesson.
static func give(world, defs, teacher, student, what: Dictionary, hours: float) -> void:
	if what.has("plan"):   # 0.37; 0.68: a knowledge key (a building's plan or a recipe; a bare id is a building)
		var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
		var key: String = Knowledge.normal(String(what.plan))
		Knowledge.lesson_tick(world, defs, teacher, student, key, hours)
		world.record("taught", [teacher.id, student.id], {"key": key, "hours": hours})
		Social.shift(world, student.id, teacher.id, 1.0)
		return
	if what.has("spell"):
		var sp := String(what.spell)
		var key := "spell:" + sp
		student.learning[key] = float(student.learning.get(key, 0.0)) + hours
		if float(student.learning[key]) >= Magic.LESSON_HOURS:
			Magic.learn(world, defs, student, sp, teacher.id)
		world.record("taught", [teacher.id, student.id], {"spell": sp, "hours": hours})
		Social.shift(world, student.id, teacher.id, 1.0)
		return
	var sk := String(what.skill)
	var d: Dictionary = defs.get_def("skills", sk)
	if bool(d.get("taught_gated", false)) and not student.skills.has(sk):
		# 0.46: a lesson far outside their leanings is slower to stick (Leanings.mult)
		student.learning[sk] = float(student.learning.get(sk, 0.0)) + hours * Lazy.l("res://sim/systems/leanings.gd").mult(student, sk)
		if float(student.learning[sk]) >= float(d.teaching_hours_to_unlock):
			student.skills[sk] = 1.0
			student.learning.erase(sk)
			var won := {"skill": sk}
			Lazy.l("res://sim/systems/gratitude.gd").learned(world, defs, student, teacher.id, "skill:" + sk, won)   # 1.6 (teaching_regard)
			world.record("learned", [student.id, teacher.id], won, true)
	else:
		Work.grow_skill(defs, student, sk, hours * 1.5 * Lazy.l("res://sim/systems/training.gd").lesson_mult(world, defs, student, sk, true))   # a lesson by doing (Sim.LESSON_BY_DOING); 0.52: x a training yard's at home
	world.record("taught", [teacher.id, student.id], {"skill": sk, "hours": hours})
	Social.shift(world, student.id, teacher.id, 1.0)   # a lesson given is a kindness


# --- asked to teach (0.99) ------------------------------------------------------------------------

## 0.99 (asked_to_teach; the designer: "Friends ask you (and villagers ask each other) to teach a
## skill they want, most when their village needs it (medicine with sick and no healer, smithing
## with no smith) or it suits their leanings: an offer card; yes starts the usual lesson").
##  - Village need (`village_needs`): medicine while one of a home is sick or hurt and none of it is
##    a healer (Leanings.USEFUL in medicine), smithing while none of it is a smith. A needed skill
##    counts NEED_MULT in what a villager wants taught (`lesson_for`: the teacher's choice of lesson,
##    and the gated skill taken up though their nature alone wouldn't), and is what they ask for first.
##  - Villagers ask (`_asked_lessons`, the day's lessons): ASK_CHANCE a day a grown villager who
##    wants a skill (`wanted`: one their village needs, else one their nature leans to, Leanings.shown)
##    asks the best of it in their circle (friends, partner, housemates: `_circle`) who could teach it
##    and gave no lesson today; yes by the teacher's regard (Social.honour_chance), then the same
##    evening's lesson (`give`). Event `asked_to_teach` {skill, yes}.
##  - The player is asked (Offers, `asks_pc`): a friend beside the player who wants a skill the player
##    can teach (Tutor's rule: level TEACH_LEVEL, better than them) comes over with an offer card,
##    whenever their village needs it, and on one day in LEAN_DAYS for a skill their nature leans to.
##    Yes is the lesson the player would have offered (Tutor._begin); no costs a little regard and
##    three in a row put it to rest, as every offer.
## Ties and cost: Fellowship's lessons and circle, Leanings' wants, Offers' card and rest, Tutor's
## lesson; the need is read once a day a home (memoised), the ask a draw a person a day and, for the
## few who ask, their circle once.
const NEED_MULT := 3.0
const ASK_CHANCE := 0.1
const LEAN_DAYS := 3
const NEED_SKILLS := ["medicine", "smithing"]
const HAVE_LEVEL := 1.0   # a village "has" a healer or a smith from level 1 (Sight's healer rule), however new

static var _need_memo := {}
static var _need_day := -1

## The skills `home` needs now: {skill: "sick" | "none"} (medicine: sick or hurt and no healer;
## smithing: no smith; nobody of it at HAVE_LEVEL). Read once a day a home.
static func village_needs(world, defs, home: String) -> Dictionary:
	if home == "" or Places.is_group_home(home):
		return {}
	var day := Clock.day(world.time)
	if day != _need_day:
		_need_memo = {}
		_need_day = day
	var key := "%d|%s" % [world.get_instance_id(), home]
	if _need_memo.has(key):
		return _need_memo[key]
	var out := {}
	var folk: Array = Places.members(world, home)
	var unwell := false
	var have := {}
	for o in folk:
		if not o.alive or o.kind != "person":
			continue
		if not o.conditions.is_empty() or o.injuries.any(func(i): return not bool(i.get("treated", false))):
			unwell = true
		for sk in NEED_SKILLS:
			if float(o.skills.get(sk, 0.0)) >= HAVE_LEVEL:
				have[sk] = true
	if not folk.is_empty():
		if defs.has("skills", "medicine") and unwell and not have.has("medicine"):
			out["medicine"] = "sick"
		if defs.has("skills", "smithing") and not have.has("smithing"):
			out["smithing"] = "none"
	_need_memo[key] = out
	return out


## NEED_MULT when `e`'s village needs `sk` and they don't know it well yet, else 1.
static func need_mult(world, defs, e, sk: String) -> float:
	if not sk in NEED_SKILLS or float(e.skills.get(sk, 0.0)) >= Lazy.l("res://sim/systems/leanings.gd").USEFUL:
		return 1.0
	return NEED_MULT if village_needs(world, defs, Places.home_id(world, e)).has(sk) else 1.0


## The skill `e` would ask to be taught: [skill, why] (why "sick", "none" for their village's need,
## "lean" for their nature; `lean_ok` false leaves nature out), or [].
static func wanted(world, defs, e, lean_ok := true) -> Array:
	var next: String = Lazy.l(WISHES).to_be_taught(defs, e)   # 1.6 (second_craft): the next craft of a life's goal of several
	if next != "":
		return [next, "lean"]
	var Leanings = Lazy.l("res://sim/systems/leanings.gd")
	var needed := _needed(world, defs, e)
	if not needed.is_empty():
		return needed
	if not lean_ok:
		return []
	for sk in Leanings.shown(defs, e):
		if float(e.skills.get(sk, 0.0)) < Leanings.USEFUL and Leanings.open_to(e, sk) and (sk != Magic.SKILL or Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, e)):
			return [String(sk), "lean"]
	return []


## Whether `t` could give `s` a lesson in `sk` (a gated skill: t knows it, s hasn't it; else t has 3
## or more and is 2 or more ahead).
static func could_teach(defs, t, s, sk: String) -> bool:
	if not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
		return false   # 1.6: a gathering skill grows by doing alone
	if bool(defs.get_def("skills", sk).get("taught_gated", false)) and not s.skills.has(sk):
		return float(t.skills.get(sk, -1.0)) >= 1.0
	var mine := float(t.skills.get(sk, 0.0))
	return mine >= 3.0 and mine - float(s.skills.get(sk, 0.0)) > 2.0


## The day's asked-for lessons (from `_lessons`, after the teachers' own).
static func _asked_lessons(world, defs, people: Array, groups: Dictionary, cen: Dictionary, mine, taught: Dictionary) -> void:
	for s in people:
		if mine != null and not mine.has(s.id):
			continue
		if world.rng.randf() >= minf(0.95, ASK_CHANCE * _scale):
			continue
		if not of_an_age_to_learn(world, defs, s):
			continue
		var want := wanted(world, defs, s)
		if want.is_empty():
			continue
		var sk := String(want[0])
		var best = null
		for t in _circle(world, s, people, groups):
			if taught.has(t.id) or t.in_break or not could_teach(defs, t, s, sk):
				continue
			if best == null or float(t.skills.get(sk, 0.0)) > float(best.skills.get(sk, 0.0)):
				best = t
		if best == null:
			continue
		var yes: bool = world.rng.randf() < Social.honour_chance(world, best.id, s.id)
		world.record("asked_to_teach", [s.id, best.id], {"skill": sk, "yes": 1 if yes else 0, "why": String(want[1])})
		if yes:
			give(world, defs, best, s, {"skill": sk}, LESSON_HOURS)
			taught[best.id] = true


## What friend `e` would ask the player to teach them now, as an offer ({what: "learn", skill, key,
## why}), or {}. Tutor's rule for what the player can teach; a skill their village needs whenever,
## one they lean to on one day in LEAN_DAYS.
static func asks_pc(world, defs, e, pc) -> Dictionary:
	if e.id == world.pc or not _settled(world, e) or not of_an_age_to_learn(world, defs, e):
		return {}
	if Social.bonds_between(world, e.id, pc.id, "friend").is_empty():
		return {}
	var Tutor = Lazy.l("res://sim/systems/tutor.gd")
	# 1.6: what their own aim wants next, or else what their village has nobody for: the player may know only the second
	for want in [wanted(world, defs, e, (Clock.day(world.time) + int(e.id)) % LEAN_DAYS == 0), _needed(world, defs, e)]:
		if want.is_empty():
			continue
		var sk := String(want[0])
		if not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
			continue
		if Tutor.level_why(defs, pc, sk) != "" or float(pc.skills.get(sk, 0.0)) <= float(e.skills.get(sk, 0.0)):
			continue
		if sk == Magic.SKILL and not Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, e):
			continue
		var key: String = ("skill:" + sk) if Tutor._lacks_skill(defs, e, sk) else (Tutor.IMPROVE + sk)
		return {"what": "learn", "skill": sk, "key": key, "why": String(want[1])}
	return {}


## What their village has nobody for and they don't know: [skill, why], or [].
static func _needed(world, defs, e) -> Array:
	var needs := village_needs(world, defs, Places.home_id(world, e))
	for sk in NEED_SKILLS:
		if needs.has(sk) and float(e.skills.get(sk, 0.0)) < Lazy.l("res://sim/systems/leanings.gd").USEFUL:
			return [sk, String(needs[sk])]
	return []


## Children come of partners (design 4.11). Live, once a day; the day step calls it per
## place through Chronicle._births. 0.84 (systems/children.gd): a partner pair who live together at
## a village has `Children.chance_per_day` (falling with the elder's age, none within a year of
## their last); the child is born at home and raised there. No bed is needed: a child shares the
## household's until grown.
static func births(world, defs) -> void:
	if not defs.has("bonds", "partner"):
		return
	var Children = Lazy.l("res://sim/systems/children.gd")
	var slow: float = Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)   # 0.53: fewer as the world nears its ceiling
	for b in world.bonds.duplicate():
		if b.type != "partner":
			continue
		var a = world.entities.get(int(b.a))
		var c = world.entities.get(int(b.b))
		if a == null or c == null or not a.alive or not c.alive or a.kind != "person" or c.kind != "person":
			continue
		var home := Places.home_id(world, a)
		if home == "" or home != Places.home_id(world, c) or not Children.room_at(world, defs, home):   # 0.84: a village, and a bed free for the child
			continue
		var per_day: float = Children.chance_per_day(world, defs, a, c, slow)
		if per_day <= 0.0 or world.rng.randf() >= per_day:
			continue
		bear(world, defs, a, c, home)


static func bear(world, defs, a, b, home: String) -> void:
	Lazy.l("res://sim/systems/children.gd").bear(world, defs, a, b, home)
