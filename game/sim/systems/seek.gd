extends RefCounted
## 0.96: Seek a teacher (the designer: "I want to be able to go off looking for someone to teach me
## medicine and oaksinging and leave Mabel in charge, and the band mechanic lets me do that"). One
## more trip kind for any band (trip.gd KINDS), its `to` a taught-gated skill, not a place:
##   - **Finding** (`targets`, `told_of`, `heard`): the band heads for the nearest village anyone at
##     home (and the leader) has heard has a teacher of it. Heard is what the game already records:
##     a bond with the teacher, regard enough to know what they do (ACQUAINTED, the Talk sheet's
##     insight), or their name for the deed (a `repute` news piece: healer for medicine, caster for
##     magic). Nobody at home has heard of one: the band asks at the nearest village, and at each
##     village it reaches with no teacher, that village's people are read the same way: one heard of
##     (not asked already) and they send the band on there; none, and the band goes on to the next
##     nearest village not asked (`asked`). Nowhere left to ask: home (`not_found`). No draws.
##   - **There** (`arrive`, `there`, `day`): only the leader learns, by the existing paths: the player
##     asks the teacher in Talk (Requests' teach: a friend's lesson, hours toward unlocking, the
##     practice rounds); an NPC leader is given a Fellowship lesson of LESSON_HOURS a day by the
##     teacher once the teacher thinks TEACH_AT of them (a friend, as the player must be: the bond
##     formed then). Meanwhile the others work for the host: they gather (WORK: berries, mushrooms,
##     roots, firewood) near the leader, as a foraging band does, and hand it to the host's stores
##     (`hand_over`: hourly in the bubble, a day's WORK_HOURS by the numbers away); each worker of the
##     day is thanked as a hand lent (Kindness.lent_a_hand: regard from each of the household, the
##     helper's name), and the leader is warmed WARM_PER a worker (an NPC leader counting as one for
##     their own talk: the player chats by hand; WARM_MOST a day) by each of them,
##     the teacher too, so the lessons come sooner. They camp outside by the band's own camping.
##   - **Home**: the skill learned (`learned`), the teacher refusing for good (shunning, or thinking
##     REFUSE_AT of the leader: `refused`), or SEEK_DAYS out (`long`). A leader home with the skill is
##     marked (`ai.brought`): while nobody else of their home knows it, they teach it LORE_MULT as
##     often (Fellowship._lore_mult, at any age). Not the player (1.1, no_sleep_lessons): they teach it
##     by offering or being asked, from Tutor.TEACH_LEVEL like any skill.
##   - **NPC villages** (`npc_day`, from Bands.day, live and in a skip): a village badly needing a
##     taught skill (NEEDS: medicine with someone sick or hurt and no healer; smithing with no smith
##     and no iron tool, not under the no-iron covenant; Oaksinging under it with no oaksinger) may
##     send a seeker on a day's hashed chance, at most one every NPC_GAP_DAYS across the map, one out
##     at a time. In the bubble or the hourly tier a real band (`start_npc`); a seeker of a tier-3
##     village, or in a skip, is settled by the numbers (`settle_far`, `reckon`), its result landing `back` days on
##     (`ai.seek_far`, the abroad pattern; at once in a skip).
##
## State, whole numbers and words only (no format change): the trip's `ai.trip` adds `pl` (the
## village headed for or at), `tch` (the teacher), `hd` (1 when heard of), `asked` [place ids], `from`
## (the place that sent them on), `wk` [worker ids today], `gv` (goods handed over today); the
## leader's `ai.brought` [skills]; `ai.seek_far` {sk, back, ok, tch, pl, warm}; the homestead entity's
## `seek_npc` (the day the last NPC seeker set out) and `seek_far` (ids). Ties and cost: CLAUDE.md
## "0.96: knowledge-seeking bands".

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const TRIP := "res://sim/systems/trip.gd"
const WHERE := "res://sim/systems/whereabouts.gd"
const NEWS := "res://sim/systems/news.gd"
const GROUPS := "res://sim/systems/groups.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const FELLOWSHIP := "res://sim/systems/fellowship.gd"
const KINDNESS := "res://sim/systems/kindness.gd"
const REPUTE := "res://sim/systems/repute.gd"
const AI := "res://sim/systems/ai.gd"
const COMBAT := "res://sim/systems/combat.gd"
const KNOWLEDGE := "res://sim/systems/knowledge.gd"

const KIND := "seek"
const SEEK_DAYS := 20          # out this long at most (the designer: "a time limit, e.g. 20 days")
const ARRIVE := 4              # tiles from the spot at the village: there
const ACQUAINTED := 10.0       # regard either way: they know what the other does (main.KNOW_ACQUAINTED), for a seeker of Social 0
const ACQUAINTED_BEST := 4.0   # 1.3 (social_information): ...falling evenly to this for a seeker of the best Social (Social.knack 1): they ask around well, so word of a teacher reaches them from people who barely know the teacher
const TEACH_AT := 30.0         # an NPC leader is taught once the teacher thinks this of them (Requests.FRIEND_OPINION), at Social 0
const TEACH_AT_BEST := 20.0    # 1.3: ...falling evenly to this at the best Social: a teacher takes them on sooner
const REFUSE_AT := -30.0       # the teacher thinking this little of the leader: refused for good
const LESSON_HOURS := 6.0      # an NPC leader's lessons a day (an evening's and a morning's)
const WORK := ["forage_berries", "forage_mushrooms", "dig_roots", "chop_firewood"]   # the band's work for the host, in the order tried
const WORK_HOURS := 4          # away: a worker's day for the host
const WORK_NEAR := 18          # tiles: in the bubble the band works this near the leader (Trip.STAY_NEAR for a gathering band)
const KEEP_FOOD := 4           # of the food they gather, a worker keeps this much for themself
const WARM_PER := 3.0          # each of the host household's regard for the leader, a worker-day
const WARM_MOST := 8.0         # ...at most a day
const DEEDS := {"medicine": "healer", "magic": "caster"}   # a name for the deed that says the craft (Repute)
const NPC_GAP_DAYS := 20       # across the map, an NPC seeker sets out at most this often (a year is 60 days)
const NPC_CHANCE := 0.25       # a needing village's day, hashed
const NPC_KEEP := 2            # a village keeps this many at home: followers only beyond them
const NPC_MOST := 2            # followers of an NPC seeker
const IRON_TOOLS := ["axe", "pickaxe", "hoe", "sickle", "hammer", "knife"]
const NONE := {}
const NO_LIST := []


# --- who teaches, and who has heard -------------------------------------------------------------

## The skills a band may seek: the taught-gated ones, in listed order.
static func seekable(defs) -> Array:
	var out := []
	for sk in defs.listed("skills"):
		if bool(defs.get_def("skills", sk).get("taught_gated", false)):
			out.append(String(sk))
	return out


# --- 1.0 (village_projects): any skill, or a building's plan ---------------------------------------
## What a band seeks is a key: a skill (taught-gated: learned once taught; any other: learned at
## GOAL_LEVEL, a teacher GOAL_LEVEL + TEACH_ABOVE or more, as Fellowship.could_teach has it), or
## "plan:<building>" (Knowledge's lesson). The rest of the trip is as it was.
const PLAN_KEY := "plan:"
const GOAL_LEVEL := 5.0        # an ungated skill sought is learned at this level (Surplus' `has_level`)
const TEACH_ABOVE := 2.0       # ...from a teacher more than this above it (Fellowship.could_teach)

static func is_plan(key: String) -> bool:
	return key.begins_with(PLAN_KEY)


static func plan_of(key: String) -> String:
	return key.substr(PLAN_KEY.length()) if is_plan(key) else ""


static func gated(defs, key: String) -> bool:
	return not is_plan(key) and bool(defs.get_def("skills", key).get("taught_gated", false))


## Whether `e` knows `key` as a band seeking it would have it learned.
static func knows(world, defs, e, key: String) -> bool:
	if is_plan(key):
		return Lazy.l(KNOWLEDGE).knows(world, defs, e, plan_of(key))
	if gated(defs, key):
		return e.skills.has(key)
	return float(e.skills.get(key, 0.0)) >= GOAL_LEVEL


## The lesson Fellowship.give is handed for `key`.
static func lesson_what(key: String) -> Dictionary:
	return {"plan": plan_of(key)} if is_plan(key) else {"skill": key}


## The lesson hours `l` still wants for `key`, as given (Fellowship.give's own multipliers left out
## but the leanings', which every kind of lesson feels: the reckoning's estimate).
static func need_hours(world, defs, l, key: String) -> float:
	if is_plan(key):
		var K = Lazy.l(KNOWLEDGE)
		return maxf(0.0, float(K.LESSON_HOURS) * (1.0 - float(K.lesson_progress(l, plan_of(key)))))
	var mult: float = maxf(0.1, Lazy.l("res://sim/systems/leanings.gd").mult(l, key))
	if gated(defs, key):
		return maxf(0.0, float(defs.get_def("skills", key).get("teaching_hours_to_unlock", 24)) - float(l.learning.get(key, 0.0))) / mult
	var per: float = float(defs.config.skills.xp_per_hour) * 1.5 * mult
	return maxf(0.0, GOAL_LEVEL - float(l.skills.get(key, 0.0))) / maxf(0.001, per)


## Whether `t` could teach `sk`: grown, settled in a village, and knows it (Requests._can_teach's floor).
static func teaches(world, defs, t, sk: String) -> bool:
	if t == null or not t.alive or t.kind != "person" or t.id == world.pc or t.ai.has("undead") or t.ai.has("trader"):
		return false
	if is_plan(sk):
		if not Lazy.l(KNOWLEDGE).knows(world, defs, t, plan_of(sk)):
			return false
	elif not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk) or float(t.skills.get(sk, 0.0)) < (1.0 if gated(defs, sk) else GOAL_LEVEL + TEACH_ABOVE):   # (1.0: any skill)
		return false
	var home := Places.home_id(world, t)
	return home != "" and not Places.is_group_home(home) and world.place_ids.has(home) and Lazy.l(TROUBLE)._grown(world, defs, t)


## Everyone who could teach `sk`, not of `but` (a place id), in id order.
static func teachers(world, defs, sk: String, but := "") -> Array:
	var out := []
	for t in world.living_people():
		if teaches(world, defs, t, sk) and Places.home_id(world, t) != but:
			out.append(t)
	return out


## 1.3 (social_information; the designer: "similar adjustments to other information gathering stuff -
## finding teachers"): the regard either way at which someone has heard what a teacher does, for
## `asker`'s asking: ACQUAINTED at Social 0, falling evenly to ACQUAINTED_BEST at the best.
static func acquainted_at(defs, asker) -> float:
	return lerpf(ACQUAINTED, ACQUAINTED_BEST, Social.knack(defs, asker))


## 1.3: the regard at which a teacher takes `l` (an NPC leader) on: TEACH_AT, falling evenly to
## TEACH_AT_BEST with their Social. (The player is taken on by Requests' teach: Requests.teach_chance.)
static func teach_at(defs, l) -> float:
	return lerpf(TEACH_AT, TEACH_AT_BEST, Social.knack(defs, l))


## Whether anyone of `folk` has heard that `t` knows their craft: a bond, regard enough to know what
## they do (less with `asker`'s Social: acquainted_at), or a name for a deed that says it.
static func heard(world, defs, folk: Array, t, sk: String, asker = null) -> bool:
	var ops: Dictionary = world.opinions
	var deed := String(DEEDS.get(sk, ""))
	var known := acquainted_at(defs, asker)
	for f in folk:
		if f == null or f == t:
			continue
		var k := Vector2i(f.id, t.id)
		if ops.has(k) and absf(float(ops[k])) >= known:
			return true
		if not Social.bonds_between(world, f.id, t.id).is_empty():
			return true
		if deed != "":
			for it in f.ai.get("news", NO_LIST):
				if String(it.get("k", "")) == "repute" and int(it.get("a", -1)) == t.id and String(it.get("s", "")) == deed:
					return true
	return false


## The nearest village to `from` with a teacher of `sk` that `folk` have heard of (asked by `asker`,
## the seeker: heard), not in `skip` (place ids) nor `but`: {pl, tch} or {}.
static func told_of(world, defs, folk: Array, sk: String, from: Vector2i, skip: Dictionary, but := "", asker = null) -> Dictionary:
	var best := {}
	var bd := 1 << 30
	for t in teachers(world, defs, sk, but):
		var pl := Places.home_id(world, t)
		if skip.has(pl):
			continue
		var d: int = Lazy.l(COMBAT).dist(from, Places.area(world, pl).get_center())
		if d > bd or (d == bd and not best.is_empty() and int(best.tch) < t.id):
			continue
		if heard(world, defs, folk, t, sk, asker):
			best = {"pl": pl, "tch": t.id}
			bd = d
	return best


## 1.6 (whereabouts.gd): the places neither `e`'s lot nor `asked` know the way to: {place id: true}.
static func no_way(world, defs, e, asked := []) -> Dictionary:
	var Where = Lazy.l(WHERE)
	var ok: Dictionary = Where.reachable(world, defs, e)
	if ok.size() < world.map.places.size():
		for m in asked:
			for pid in Where.ways_of(world, m):
				ok[pid] = true
	var out := {}
	for p in world.map.places:
		if not ok.has(String(p.id)):
			out[String(p.id)] = true
	return out


## The nearest village to `from` not in `skip` nor `but`, with people: "" for none.
static func nearest_unasked(world, from: Vector2i, skip: Dictionary, but := "") -> String:
	var best := ""
	var bd := 1 << 30
	for p in world.map.places:
		var pid := String(p.id)
		if pid == but or skip.has(pid) or not world.place_ids.has(pid) or Places.members(world, pid).is_empty():
			continue
		var d: int = Lazy.l(COMBAT).dist(from, Places.area(world, pid).get_center())
		if d < bd or (d == bd and pid < best):
			best = pid
			bd = d
	return best


## The teacher of `sk` at `place` for `leader`: the one who thinks best of them, then the most skilled.
static func teacher_at(world, defs, place: String, sk: String, leader):
	var best = null
	for t in Places.members(world, place):
		if not teaches(world, defs, t, sk) or t == leader:
			continue
		if best == null:
			best = t
			continue
		var a := Social.opinion(world, t.id, leader.id)
		var b := Social.opinion(world, best.id, leader.id)
		if a > b or (a == b and float(t.skills.get(sk, 0.0)) > float(best.skills.get(sk, 0.0))):
			best = t
	return best


## A spot beside the middle of `place` for a band coming from `from`.
static func spot(world, place: String, from: Vector2i) -> Vector2i:
	var c: Vector2i = Places.area(world, place).get_center()
	var at: Vector2i = Places.free_beside(world, Rect2i(c, Vector2i.ONE), from)
	return at if at.x >= 0 else c


## Those whose knowledge counts at home: the leader and everyone of their home.
static func home_folk(world, e) -> Array:
	var folk: Array = [e]
	var home := Places.home_id(world, e)
	if home != "" and not Places.is_group_home(home):
		for m in Places.members(world, home):
			if m != e:
				folk.append(m)
	return folk


# --- where to (Trip.targets) ----------------------------------------------------------------------

## Trip.targets for `seek`: one row a taught skill `e` lacks that someone of another village knows and
## nobody of their home does: {to: skill, nm: the village first headed for, x, y, d, pl, tch?, hd}.
## Heard of: the nearest such village; else the nearest village, to ask there.
static func targets(world, defs, e) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	var folk := home_folk(world, e)
	for sk in defs.listed("skills"):   # 1.0: any skill (an ungated one learned to GOAL_LEVEL)
		if knows(world, defs, e, sk):
			continue
		if folk.any(func(m): return m != e and knows(world, defs, m, sk)):
			continue   # (someone at home knows it: ask them)
		if teachers(world, defs, sk, home).is_empty():
			continue
		var row := target_for(world, defs, e, sk, folk)
		if not row.is_empty():
			out.append(row)
	return out


## 1.0: a building's plan as a seeking trip's target (a village's project): as a skill's row, when
## `e` and their home don't know it and someone of another village teaches it.
static func plan_target(world, defs, e, key: String) -> Dictionary:
	if e == null or e.pos == null or not is_plan(key) or not defs.has("structures", plan_of(key)):
		return NONE
	var folk := home_folk(world, e)
	if folk.any(func(m): return knows(world, defs, m, key)) or teachers(world, defs, key, Places.home_id(world, e)).is_empty():
		return NONE
	return target_for(world, defs, e, key, folk)


static func target_for(world, defs, e, sk: String, folk := []) -> Dictionary:
	if folk.is_empty():
		folk = home_folk(world, e)
	var home := Places.home_id(world, e)
	var lost := no_way(world, defs, e)
	var t := told_of(world, defs, folk, sk, e.pos, lost, home, e)
	var pl := String(t.get("pl", ""))
	if pl == "":
		pl = nearest_unasked(world, e.pos, lost, home)
	if pl == "":
		return NONE
	var at := spot(world, pl, e.pos)
	var row := {"to": sk, "nm": Places.label(world, pl), "x": at.x, "y": at.y, "d": Lazy.l(COMBAT).dist(e.pos, at), "pl": pl, "hd": 1 if not t.is_empty() else 0}
	if not t.is_empty():
		row["tch"] = int(t.tch)
	return row


# --- there ------------------------------------------------------------------------------------------

## Trip.arrive for `seek` (and away, `resolve_away`): a teacher here, the band stays; none, the village
## is asked and the band goes on (or home with nowhere left to ask).
static func arrive(world, defs, g, leader) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var sk := String(tr.to)
	var pl := String(tr.get("pl", ""))
	var t = teacher_at(world, defs, pl, sk, leader)
	if t != null:
		tr["stage"] = "there"
		tr["at"] = world.time
		tr["tch"] = t.id
		var fs: Array = Trip._following(world, leader)
		world.record("trip_there", [leader.id] + fs.map(func(f): return int(f.id)), {"k": KIND, "nm": String(tr.nm), "n": fs.size(), "sk": sk, "tch": t.id,
				"place": String(tr.get("p", ""))}, leader.id == world.pc)
		return
	go_on(world, defs, g, leader, pl)


## The band asks at `pl` (no teacher there, or theirs gone): sent on to a village they've heard of, or
## on to the nearest not asked; nowhere left, home. Event `seek_on` {from, to, nm, how: sent | on, sk}.
static func go_on(world, defs, g, leader, pl: String) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var sk := String(tr.to)
	var asked: Array = tr.get("asked", []).duplicate()
	if pl != "" and not pl in asked:
		asked.append(pl)
	tr["asked"] = asked
	var skip := {}
	for a in asked:
		skip[String(a)] = true
	skip.merge(no_way(world, defs, leader, Places.members(world, pl) if pl != "" else []))   # 1.6: those asked say the way to the places they know
	var home := String(tr.get("p", ""))
	var from: Vector2i = leader.pos if leader.pos != null else Places.area(world, pl).get_center()
	var folk: Array = Places.members(world, pl) if pl != "" else []
	var t := told_of(world, defs, folk, sk, from, skip, home, leader) if not folk.is_empty() else {}
	var how := "sent"
	var nxt := String(t.get("pl", ""))
	if nxt == "":
		how = "on"
		nxt = nearest_unasked(world, from, skip, home)
	if nxt == "":
		Trip.finish(world, defs, g, "not_found", {"sk": sk})
		return
	var at := spot(world, nxt, from)
	for m in folk:
		if leader.id == world.pc and Lazy.l(WHERE).knows_way(world, m, nxt) and not Lazy.l(WHERE).known(world, defs, nxt):
			Lazy.l(NEWS).learn(world, leader, Lazy.l(WHERE).piece(world, nxt), m.id)
	tr["stage"] = "out"
	tr["pl"] = nxt
	tr["nm"] = Places.label(world, nxt)
	tr["x"] = at.x
	tr["y"] = at.y
	tr["from"] = pl
	tr["hd"] = 1 if how == "sent" else 0
	tr.erase("tch")
	tr.erase("at")
	if how == "sent":
		tr["tch"] = int(t.tch)
	var s: Dictionary = leader.ai.get("sally", NONE)
	if not s.is_empty():
		s["x"] = at.x
		s["y"] = at.y
		s["nm"] = String(tr.nm)
	world.record("seek_on", [leader.id], {"from": pl, "fnm": Places.label(world, pl), "to": nxt, "nm": String(tr.nm), "how": how, "sk": sk,
			"place": home}, leader.id == world.pc)


## Trip._there for `seek`, a minute in the bubble: true while it goes on.
static func there(world, defs, g, leader) -> bool:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	return _still(world, defs, g, leader, tr)


## Whether the trip goes on: over when learned, refused, or too long; a teacher gone is looked for again.
static func _still(world, defs, g, leader, tr: Dictionary) -> bool:
	var Trip = Lazy.l(TRIP)
	var sk := String(tr.to)
	if knows(world, defs, leader, sk):
		learned(world, defs, g, leader)
		return false
	if world.time - int(tr.get("out", world.time)) > SEEK_DAYS * Clock.DAY:
		Trip.finish(world, defs, g, "long", {"sk": sk})
		return false
	if String(tr.get("stage", "")) != "there":
		return true
	var pl := String(tr.get("pl", ""))
	var t = world.entities.get(int(tr.get("tch", -1)))
	if t == null or not teaches(world, defs, t, sk) or Places.home_id(world, t) != pl:
		var other = teacher_at(world, defs, pl, sk, leader)
		if other == null:
			go_on(world, defs, g, leader, pl)
			return leader.ai.has("sally") and Trip.is_trip(g) and g.alive
		tr["tch"] = other.id
		t = other
	if Social.opinion(world, t.id, leader.id) <= REFUSE_AT or Lazy.l(REPUTE).shuns(world, defs, t, leader):
		Trip.finish(world, defs, g, "refused", {"sk": sk, "tch": t.id})
		return false
	return true


## Over with the skill: the leader brings it home (`ai.brought`).
static func learned(world, defs, g, leader) -> void:
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	var sk := String(tr.to)
	bring(leader, sk)
	Lazy.l(TRIP).finish(world, defs, g, "learned", {"sk": sk, "tch": int(tr.get("tch", -1))})


static func bring(e, sk: String) -> void:
	var b: Array = e.ai.get("brought", []).duplicate()
	if not sk in b:
		b.append(sk)
	e.ai["brought"] = b


## The band's work handed to the host: what each worker gathered of WORK (food beyond KEEP_FOOD) into
## the host's stores. Counted on the trip (`gv`, `wk`) for the day's thanks.
static func hand_over(world, defs, g) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var pl := String(tr.get("pl", ""))
	var l = Trip.leader(world, g)
	if pl == "" or l == null:
		return
	var items := _work_items(defs)
	var wk: Array = tr.get("wk", []).duplicate()
	var gv := int(tr.get("gv", 0))
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	for m in Trip._following(world, l):
		if m.id == world.pc:
			continue
		var given := 0
		for item in items:
			var n := Inventory.count(m.inventory, item)
			if float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0)) > 0.0:
				n -= KEEP_FOOD
			if n <= 0:
				continue
			var got := Inventory.take(m.inventory, item, n)
			Pacts._into_stores(world, defs, pl, item, got)
			given += int(got.get("qty", 0))
		if given > 0:
			gv += given
			if not int(m.id) in wk:
				wk.append(int(m.id))
	tr["wk"] = wk
	tr["gv"] = gv


static var _items_defs = null
static var _items := []

static func _work_items(defs) -> Array:
	if _items_defs != defs:
		_items = []
		for pid in WORK:
			if defs.has("processes", pid):
				for o in defs.get_def("processes", pid).get("outputs", NO_LIST):
					if not String(o.item) in _items:
						_items.append(String(o.item))
		_items_defs = defs
	return _items


## Trip.hour for a seeking band there, in the bubble: the gathering handed over.
static func hour(world, defs, g) -> void:
	var l = Lazy.l(TRIP).leader(world, g)
	if l != null and l.tier == 1:
		hand_over(world, defs, g)


## A worker's day for the host by the numbers (away): WORK_HOURS of the first of WORK they could do,
## at the ground nearest the host's middle.
static func _work_away(world, defs, m, pl: String) -> void:
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	var ai = Lazy.l(AI)
	var c: Vector2i = Places.area(world, pl).get_center()
	for pid in WORK:
		if not defs.has("processes", pid) or not ai.could_do(world, defs, m, pid):
			continue
		var tag: String = defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", "forest")
		var at: Vector2i = ai._nearest_tag_spot(world, defs, c, tag, pid)
		if at.x < 0:
			continue
		var was = m.pos
		for h in WORK_HOURS:
			Tiers._work_hour(world, defs, m, pid, at, false)
		m.pos = was
		m.t2.erase("work")
		m.t2.erase("spot")
		return


## The day's thanks for the band's work: each worker a hand lent, the leader warmed by each of the host.
static func _thanks(world, defs, g, l) -> void:
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	var pl := String(tr.get("pl", ""))
	var wk: Array = tr.get("wk", NO_LIST)
	var n := float(wk.size()) + (1.0 if l.id != world.pc else 0.0)   # (an NPC leader's own talk at their hearths: the player chats by hand)
	if pl != "" and n > 0.0:
		var Kindness = Lazy.l(KINDNESS)
		for id in wk:
			var w = world.entities.get(int(id))
			if w != null and w.alive:
				Kindness.lent_a_hand(world, w, pl, true)
		var add := minf(WARM_MOST, WARM_PER * n)
		for m in Places.members(world, pl):
			if m != l and m.alive:
				Social.shift(world, m.id, l.id, add)
	tr.erase("wk")
	tr.erase("gv")


## An NPC leader's lesson of the day: the teacher, thinking TEACH_AT of them, befriends them (once) and
## gives an evening's lesson (Fellowship.give: the hours toward unlocking).
static func _lesson(world, defs, g, l) -> void:
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	var t = world.entities.get(int(tr.get("tch", -1)))
	if t == null or l.id == world.pc or Social.opinion(world, t.id, l.id) < teach_at(defs, l):
		return
	if defs.has("bonds", "friend") and Social.bonds_between(world, t.id, l.id, "friend").is_empty():
		Social.form(world, "friend", t.id, l.id)
	Lazy.l(FELLOWSHIP).give(world, defs, t, l, lesson_what(String(tr.to)), LESSON_HOURS)


## Once a day (Bands.day): every seeking band out (the work by the numbers away, the thanks, an NPC
## leader's lesson, the limits); NPC seekers' results that are due; then perhaps a new NPC seeker.
static func day(world, defs) -> void:
	var Trip = Lazy.l(TRIP)
	if not world.skipping:
		for g in Trip.trips(world):
			var tr: Dictionary = Trip.state(g)
			if String(tr.get("k", "")) != KIND:
				continue
			var l = Trip.leader(world, g)
			if l == null or not l.alive or String(tr.get("stage", "")) == "set":
				continue
			if not _still(world, defs, g, l, tr) or String(tr.get("stage", "")) != "there":
				continue
			if l.tier != 1:
				for m in Trip._following(world, l):
					if m.id != world.pc:
						_work_away(world, defs, m, String(tr.get("pl", "")))
			hand_over(world, defs, g)
			_thanks(world, defs, g, l)
			_lesson(world, defs, g, l)
			_still(world, defs, g, l, tr)
	far_due(world, defs)
	npc_day(world, defs)


# --- NPC villages -------------------------------------------------------------------------------------

## The taught skill `pid` badly needs now, or "": medicine with someone sick or hurt and no healer;
## smithing with no smith and no iron tool (not under the no-iron covenant); Oaksinging under it with
## no oaksinger. Only a skill someone of another village could teach.
static func need_of(world, defs, pid: String) -> String:
	var folk: Array = Places.members(world, pid)
	if folk.size() < 2:
		return ""
	var knows := func(sk: String) -> bool: return folk.any(func(m): return float(m.skills.get(sk, 0.0)) >= 1.0)
	var cov: String = Lazy.l("res://sim/systems/covenant.gd").of(world, pid)
	var out := ""
	if defs.has("skills", "medicine") and not knows.call("medicine") and not Lazy.l("res://sim/systems/tend.gd").patients(world, defs, pid).is_empty():
		out = "medicine"
	elif cov == "no_iron" and defs.has("skills", "oaksinging") and not knows.call("oaksinging"):
		out = "oaksinging"
	elif cov != "no_iron" and defs.has("skills", "smithing") and not knows.call("smithing") and _iron_tools(world, defs, pid, folk) == 0:
		out = "smithing"
	if out != "" and teachers(world, defs, out, pid).is_empty():
		return ""
	return out


static func _iron_tools(world, defs, pid: String, folk: Array) -> int:
	var n := 0
	for st in Places.stores(world, defs, Places.area(world, pid)):
		for item in IRON_TOOLS:
			n += Inventory.count(st.storage, item)
	for m in folk:
		for item in IRON_TOOLS:
			n += Inventory.count(m.inventory, item)
	return n


## Who `pid` sends: grown, well, free, not the player, not of a band; the steadiest and most curious
## first (Trip.steadiness, the curious +2). Null for none.
static func seeker_of(world, defs, pid: String):
	var Trip = Lazy.l(TRIP)
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var best = null
	var bv := -1e9
	for e in Places.members(world, pid):
		if e.id == world.pc or not e.alive or e.in_break or e.hostile or not e.conditions.is_empty() or not e.combat.is_empty() or e.pos == null:
			continue
		if not Lazy.l(TROUBLE)._grown(world, defs, e) or Lazy.l(GROUPS).group_of(world, e) != null:
			continue
		var busy := false
		for k in ["sally", "follow", "raid", "calling", "commit", "visit", "trader", "undead", "wandering", "summon", "seek_far", "round", "escort", "cure", "tithe", "prospect_far"]:
			if e.ai.has(k):
				busy = true
		if busy:
			continue
		var v: float = Trip.steadiness(world, defs, e) + (2.0 if Traits.has(defs, e, "curious") else 0.0)
		if best == null or v > bv or (v == bv and e.id < best.id):
			best = e
			bv = v
	return best


## Once a day: perhaps one village sends a seeker (NPC_GAP_DAYS since the last across the map, none out).
## Returns the leader sent, or null.
static func npc_day(world, defs):
	if not defs.has("groups", "trip"):
		return null
	var Trip = Lazy.l(TRIP)
	var h = Trip._home(world)
	if h == null:
		return null
	var d := Clock.day(world.time)
	if h.ai.has("seek_npc") and d - int(h.ai.seek_npc) < NPC_GAP_DAYS:
		return null
	for g in Trip.trips(world):
		if String(Trip.state(g).get("k", "")) == KIND and Trip.leader(world, g) != null and Trip.leader(world, g).id != world.pc:
			return null
	if not h.ai.get("seek_far", NO_LIST).is_empty():
		return null
	var pc_home := Places.home_id(world, world.pc_entity()) if world.entities.has(int(world.pc)) else ""
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home or not world.place_ids.has(pid):
			continue
		if absi(hash([pid, d, KIND])) % 1000 >= roundi(NPC_CHANCE * 1000.0):
			continue   # (not today: the cheap test first)
		var sk := need_of(world, defs, pid)
		if sk == "":
			continue
		var l = seeker_of(world, defs, pid)
		if l == null:
			continue
		var ok := false
		if world.skipping or l.tier == 3:
			ok = settle_far(world, defs, l, sk)
		else:
			ok = start_npc(world, defs, l, sk)
		if ok:
			h.ai["seek_npc"] = d
			return l
	return null


## A real band (the bubble, the hourly tier): the seeker sets the trip, asks up to NPC_MOST of home who
## would come (Trip.answer) beyond NPC_KEEP kept home, and sets out. True when out.
static func start_npc(world, defs, l, sk: String) -> bool:
	var Trip = Lazy.l(TRIP)
	if Trip.set_trip(world, defs, l, KIND, sk) != "":
		return false
	var g = Trip.band_of(world, l)
	var pid := Places.home_id(world, l)
	var folk: Array = Places.members(world, pid)
	var spare: int = folk.size() - 1 - NPC_KEEP
	for m in folk:
		if spare <= 0 or Trip.people(world, g).size() > NPC_MOST:
			break
		if m == l or m.id == world.pc or m.tier != l.tier:
			continue
		if bool(Trip.answer(world, defs, l, m).yes):
			Trip.add_member(world, defs, g, m)
			spare -= 1
	if Trip.set_out(world, defs, l) != "":
		Trip.finish(world, defs, g, "called_off")
		return false
	return true


# --- by the numbers -----------------------------------------------------------------------------------

## The trip settled where nobody sees it: the teacher found by the same asking (heard at home, else
## village to village from the nearest), the days on the road, the days of work until the teacher
## thinks TEACH_AT of the leader (WARM_PER a worker a day, WARM_MOST), the days of lessons; all within
## SEEK_DAYS or not. {ok, pl, tch, days, warm, why}. No draws, nothing changed.
static func reckon(world, defs, l, sk: String, workers: int, from_pl := "") -> Dictionary:
	var home := Places.home_id(world, l)
	var from: Vector2i = l.pos if l.pos != null else Places.area(world, home).get_center()
	var tiles: int = 0
	var pace: float = maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, l)))
	var skip := {}
	var t := told_of(world, defs, home_folk(world, l), sk, from, skip, home, l)
	var at := from_pl   # (a village already headed for is asked first)
	var hops := 0
	while t.is_empty() and hops < 12:
		var nxt := at if at != "" and not skip.has(at) else nearest_unasked(world, from, skip, home)
		at = ""
		if nxt == "":
			return {"ok": false, "why": "not_found", "days": ceili(float(tiles) / pace / 10.0)}
		tiles += Lazy.l(COMBAT).dist(from, Places.area(world, nxt).get_center())
		from = Places.area(world, nxt).get_center()
		skip[nxt] = true
		var here = teacher_at(world, defs, nxt, sk, l)
		if here != null:
			t = {"pl": nxt, "tch": here.id}
			break
		t = told_of(world, defs, Places.members(world, nxt), sk, from, skip, home, l)
		hops += 1
	if t.is_empty():
		return {"ok": false, "why": "not_found", "days": ceili(float(tiles) / pace / 10.0)}
	var pl := String(t.pl)
	tiles += Lazy.l(COMBAT).dist(from, Places.area(world, pl).get_center())
	var road := ceili(float(tiles) / pace / 10.0)   # (ten hours' walking a day)
	var tch = world.entities.get(int(t.tch))
	var regard := Social.opinion(world, tch.id, l.id)
	if regard <= REFUSE_AT:
		return {"ok": false, "why": "refused", "pl": pl, "tch": tch.id, "days": road}
	var per := minf(WARM_MOST, WARM_PER * float(workers + 1))   # (the leader's own talk too, as `_thanks`)
	var warm_days := 0
	var at_ := teach_at(defs, l)
	if regard < at_:
		if per <= 0.0:
			return {"ok": false, "why": "refused", "pl": pl, "tch": tch.id, "days": road + SEEK_DAYS}
		warm_days = ceili((at_ - regard) / per)
	var lesson_days := ceili(need_hours(world, defs, l, sk) / LESSON_HOURS)
	var days: int = road + warm_days + lesson_days
	return {"ok": days <= SEEK_DAYS, "why": "learned" if days <= SEEK_DAYS else "long", "pl": pl, "tch": tch.id, "days": mini(days, SEEK_DAYS),
			"warm": per * float(mini(warm_days, SEEK_DAYS)), "road": road}


## An NPC seeker settled by the numbers (a tier-3 village, or a skip): reckoned now, its result landing
## `back` days on (at once in a skip). True when sent.
static func settle_far(world, defs, l, sk: String) -> bool:
	var r := reckon(world, defs, l, sk, 0 if Places.members(world, Places.home_id(world, l)).size() <= NPC_KEEP + 1 else 1)
	var pid := Places.home_id(world, l)
	world.record("seek_far", [l.id], {"sk": sk, "place": pid, "to": String(r.get("pl", "")), "nm": Places.label(world, String(r.get("pl", ""))) if r.has("pl") else ""}, false)
	l.ai["seek_far"] = {"sk": sk, "back": world.time + maxi(1, int(r.get("days", 1))) * Clock.DAY, "ok": 1 if bool(r.ok) else 0, "why": String(r.why),
			"tch": int(r.get("tch", -1)), "pl": String(r.get("pl", "")), "warm": roundi(float(r.get("warm", 0.0)))}   # (whole: a float read back from a save differs)
	var h = Lazy.l(TRIP)._home(world)
	var l_ids: Array = h.ai.get("seek_far", []).duplicate()
	l_ids.append(int(l.id))
	h.ai["seek_far"] = l_ids
	if world.skipping:
		_land(world, defs, l)
	return true


## Seekers settled by the numbers whose time has come: their result lands.
static func far_due(world, defs) -> void:
	var h = Lazy.l(TRIP)._home(world)
	if h == null or not h.ai.has("seek_far"):
		return
	for id in h.ai.seek_far.duplicate():
		var l = world.entities.get(int(id))
		if l == null or not l.alive or not l.ai.has("seek_far"):
			_drop_far(world, int(id))
			continue
		if world.time >= int(l.ai.seek_far.get("back", 0)):
			_land(world, defs, l)


static func _drop_far(world, id: int) -> void:
	var h = Lazy.l(TRIP)._home(world)
	var l_ids: Array = h.ai.get("seek_far", []).duplicate()
	l_ids.erase(id)
	if l_ids.is_empty():
		h.ai.erase("seek_far")
	else:
		h.ai["seek_far"] = l_ids


## A reckoned seeker's result: the regard earned, the skill taught (the teacher's lessons all at once,
## Fellowship.give), the word of it (`trip_over`, as a band's).
static func _land(world, defs, l) -> void:
	var f: Dictionary = l.ai.get("seek_far", NONE)
	l.ai.erase("seek_far")
	_drop_far(world, int(l.id))
	var sk := String(f.get("sk", ""))
	var t = world.entities.get(int(f.get("tch", -1)))
	var outcome := String(f.get("why", "not_found"))
	if t != null and t.alive and float(f.get("warm", 0.0)) > 0.0:
		Social.shift(world, t.id, l.id, float(f.warm))
	if int(f.get("ok", 0)) == 1 and t != null and t.alive and not knows(world, defs, l, sk):
		if defs.has("bonds", "friend") and Social.bonds_between(world, t.id, l.id, "friend").is_empty():
			Social.form(world, "friend", t.id, l.id)
		_teach_all(world, defs, t, l, sk)
	if int(f.get("ok", 0)) == 1 and not knows(world, defs, l, sk):
		outcome = "refused"
	if knows(world, defs, l, sk):
		outcome = "learned"
		bring(l, sk)
	var pl := String(f.get("pl", ""))
	world.record("trip_over", [l.id], {"k": KIND, "nm": Places.label(world, pl) if pl != "" else "", "outcome": outcome, "n": 0, "lost": 0,
			"place": Places.home_id(world, l), "sk": sk, "tch": int(f.get("tch", -1)), "away": 1}, false)


## Trip.resolve_away for `seek`: reaching the village away from the eyes is the bubble's arrival; in a
## skip (`now`) the whole of it by the numbers, the band home.
static func resolve_away(world, defs, g, now: bool) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var l = Trip.leader(world, g)
	if l == null:
		Trip.finish(world, defs, g, "fell")
		return
	if not now:
		if String(tr.get("stage", "")) != "there":
			arrive(world, defs, g, l)
		return
	var sk := String(tr.to)
	if l.id == world.pc:
		Trip.finish(world, defs, g, "away", {"sk": sk, "away": 1})   # (the player learns by asking: a skip doesn't teach them)
		return
	var fs: Array = Trip._following(world, l)
	var r := reckon(world, defs, l, sk, fs.size(), String(tr.get("pl", "")))
	var t = world.entities.get(int(r.get("tch", -1)))
	if t != null and float(r.get("warm", 0.0)) > 0.0:
		Social.shift(world, t.id, l.id, float(r.warm))
	if bool(r.ok) and t != null:
		_teach_all(world, defs, t, l, sk)
	if r.has("pl"):
		tr["pl"] = String(r.pl)
		tr["nm"] = Places.label(world, String(r.pl))
	if knows(world, defs, l, sk):
		tr["tch"] = int(r.get("tch", -1))
		learned(world, defs, g, l)
	else:
		Trip.finish(world, defs, g, String(r.why) if String(r.why) != "learned" else "refused", {"sk": sk, "away": 1})


# --- the player's view -------------------------------------------------------------------------------

## For the screens: the leader's hours toward `sk` so far and needed: [so far, needed].
static func hours(defs, e, sk: String) -> Array:
	if is_plan(sk):   # 1.0: a plan's lesson
		var K = Lazy.l(KNOWLEDGE)
		return [float(K.LESSON_HOURS) * float(K.lesson_progress(e, plan_of(sk))), float(K.LESSON_HOURS)]
	if not gated(defs, sk):   # 1.0: an ungated skill: its level against the goal
		return [float(e.skills.get(sk, 0.0)), GOAL_LEVEL]
	return [float(e.learning.get(sk, 0.0)), float(defs.get_def("skills", sk).get("teaching_hours_to_unlock", 0))]


## 1.0: the lessons a reckoned trip gives at once (the teacher's all, Fellowship.give), until known.
static func _teach_all(world, defs, t, l, sk: String) -> void:
	var tries := 0
	while not knows(world, defs, l, sk) and tries < 4:
		Lazy.l(FELLOWSHIP).give(world, defs, t, l, lesson_what(sk), need_hours(world, defs, l, sk) + 0.01)
		tries += 1
