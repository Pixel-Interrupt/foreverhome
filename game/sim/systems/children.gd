extends RefCounted
## 0.84: children at home (the designer: "make sure babies are a thing. I think I've played 7 years
## with [the player's character] and haven't heard of any being born"; then: "children are immortal
## until they're 18. they're essentially just cosmetic").
##
## Until 0.84 a child was a `world.pending` record, raised off the map and arriving grown at 18:
## nobody ever saw one. Now a child is born at home as an entity of its own kind, KIND ("child"),
## and lives there, seen, until it comes of age. It is cosmetic until then:
##  - **Its own kind, so every adult system passes it by.** The 440-odd `kind == "person"` tests
##    (needs, the AI, work, the tiers, the day step, friendships, sickness, asks, petitions,
##    requests, bands, exodus leaders, combat, raids, trade, Share, Priorities, Culture, Pacts...)
##    leave a child out without a line changed. A child has no needs, eats nothing, works, learns,
##    fights and is asked nothing, and **cannot die** (Needs.die refuses a child): the only things
##    simulated are its place on the map near the player (`minute`) and its day (`day`): growing
##    up, following its parents, an orphan taken in. The few places that should see a child ask
##    for them here (`all`, `of_home`, `growing`).
##  - **Stages by age** (`stage`), for the map and the sheet: a baby to `baby_years` (stays at home:
##    at its bed, else a bed of the household's, day and night; playtest: "babies stay in homes,
##    they don't walk around. children walk around"), a child to
##    `youth_years` (plays near home by day, a step a minute; sleeps with the household), a youth
##    to `come_of_age_years`. Then **grown** (`grow_up`): the entity becomes a person as a child
##    coming home grown always did (Chronicle._new_adult's making, kept on the same entity: its
##    id, parent bonds, name and story go on), and leanings, aims, a faith and a bed follow by
##    their own daily rules.
##  - **Bonds**: home and parent bonds only (no opinions until grown: then parent and child think
##    PARENT_WARMTH of each other, as a child coming home grown did).
##  - **Births** (`chance_per_day`, `bear`): a couple living together at a village, both of an
##    age (`parent_age_years`), have `offspring_chance_per_year` while the elder is under
##    `fertile_full_until`, falling straight to `fertile_least` of it at the age's end; never
##    within `spacing_years` of their last; x Exodus.slow near the world's ceiling (children
##    count toward it, as the pending did); and only with a bed free at home (`room_at`): a child
##    holds a bed from birth (`bed`, in Places.roster's taken), kept when they come of age. A
##    couple who could have one and no bed free, or a child without a bed (an old world's,
##    `retrofit`), is a household wanting room (`wants_room`: Chronicle._hut_plan; Priorities'
##    beds want counts the children), so villages build and births follow.
##  - **Old worlds** (`retrofit`, on load): every `world.pending` record becomes a child at home
##    (its home, else a living parent's), aged from its birth; one with nowhere stays pending and
##    arrives grown as before (Chronicle._arrivals).
## State: the entity's own fields (kind, name, born, people, pos, bed, tier) and on `ai` whole numbers
## and short lists only: `parents` [ids], `foster` [ids], `play` [x, y],
## `play_at`, `alone`, the drawn step (`step_from`, `step_at`, `step_pace`). The parents carry
## `last_child` (a time); the player, a moment, `newborn` (an id).
## No world format change: a new kind is a new value of a field every save has.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const KIND := "child"
const CHRONICLE := "res://sim/systems/chronicle.gd"

const PARENT_WARMTH := 40.0      # a grown child's regard for their parents and theirs for them, on coming of age (as Chronicle._arrivals gave)
const ROAM := 5                  # tiles from the household's bed a child plays within
const YOUTH_ROAM := 8
const PLAY_MINUTES := 25         # a new spot to play at every so often (by a hash: no draw on world.rng)
const DAY_FROM := 6              # hours a child is up and about (else with the household in bed)
const DAY_TO := 21
const HOUSE_ABED_FROM := 17     # 0.97: from this hour (and before HOUSE_ABED_UNTIL) a child goes to bed when its whole household has
const HOUSE_ABED_UNTIL := 9
const ALONE_DAYS := 3            # an orphan alone at an empty home this long is taken in nearby
const ASK_PC_DAYS := 9            # 0.99: ...the player's household only by their yes (Asks.ask_player_orphans), asked till then
const NO_PC := "no_pc"            # 0.99: on a child (ai, or a record's key) the player's household said it couldn't raise
const TAKE_IN_REACH := 240   # 0.84: tiles from an emptied home to a village that takes its children in; beyond, kin do

const DEFAULTS := {
	"baby_years": 2.0, "youth_years": 12.0,
	"fertile_full_until": 30.0, "fertile_least": 0.2, "spacing_years": 1.0, "roof_one": 0.0, "roof_per": 0.0,
}


static func cfg(defs) -> Dictionary:
	var c: Dictionary = defs.config.chronicle.get("children", {})
	if c.size() >= DEFAULTS.size():
		return c
	var out := DEFAULTS.duplicate()
	out.merge(c, true)
	return out


static func is_child(e) -> bool:
	return e != null and e.kind == KIND


static func years(world, defs, e) -> float:
	return float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))


## "baby", "child" or "youth" by age in years.
static func stage_at(defs, y: float) -> String:
	var c := cfg(defs)
	if y < float(c.baby_years):
		return "baby"
	if y < float(c.youth_years):
		return "child"
	return "youth"


static func stage(world, defs, e) -> String:
	return stage_at(defs, years(world, defs, e))


static func _stage_i(st: String) -> int:
	return 0 if st == "baby" else (1 if st == "child" else 2)


# --- the list ------------------------------------------------------------------------------------

## The living children in id order, kept until an entity comes or goes or anyone's kind or life
## changes (as World.living_people). Read only.
static var _list: Array = []
static var _by_home: Dictionary = {}
static var _key: Array = []

static func all(world) -> Array:
	var ids: Array = world.entity_ids()
	if _key.size() == 4 and is_same(_key[0], ids) and int(_key[1]) == Entity.roster_rev and int(_key[2]) == world.get_instance_id() and is_same(_key[3], world._home_cache):
		return _list
	_list = []
	for id in ids:
		var e = world.entities[id]
		if e.kind == KIND and e.alive:
			_list.append(e)
	_by_home = {}
	for c in _list:
		var h := Places.home_id(world, c)
		if not _by_home.has(h):
			_by_home[h] = []
		_by_home[h].append(c)
	_key = [ids, Entity.roster_rev, world.get_instance_id(), world._home_cache]
	return _list


## The living children whose home is `home_id`, in id order. Read only.
static func of_home(world, home_id: String) -> Array:
	all(world)
	return _by_home.get(home_id, [])


static func count(world) -> int:
	return all(world).size()


## Everyone still growing up: the children (entities) and, for an old world, a `world.pending`
## record whose home was gone (a Dictionary). The helpers below read either.
static func growing(world) -> Array:
	return all(world) + world.pending


static func parents_of(ch) -> Array:
	var ps: Array = ch.get("parents", []) if ch is Dictionary else ch.ai.get("parents", [])
	return ps.map(func(x): return int(x))


static func home_of(world, ch) -> String:
	return String(ch.get("home", "")) if ch is Dictionary else Places.home_id(world, ch)


static func name_of(ch) -> String:
	return String(ch.get("name", "a child")) if ch is Dictionary else String(ch.name)


static func born_of(ch) -> int:
	return int(ch.get("born", 0)) if ch is Dictionary else int(ch.born)


static func foster_of(ch) -> Array:
	return ch.get("foster", []) if ch is Dictionary else ch.ai.get("foster", [])


## 0.99: whether the player's household said it couldn't raise `ch` (Asks: "We can't", or let lapse).
static func said_no_pc(ch) -> bool:
	return int(ch.get(NO_PC, 0) if ch is Dictionary else ch.ai.get(NO_PC, 0)) > 0


static func mark_no_pc(ch) -> void:
	if ch is Dictionary:
		ch[NO_PC] = 1
	else:
		ch.ai[NO_PC] = 1


static func _ai_of(ch) -> Dictionary:
	return ch if ch is Dictionary else ch.ai


## A household takes a child in: their home is `to`, and those who raise them are `foster` (ids).
static func take_in(world, defs, ch, to: String, foster: Array) -> void:
	_ai_of(ch).erase(NO_PC)
	if ch is Dictionary:
		ch["home"] = to
		ch["foster"] = foster
		return
	ch.ai["foster"] = foster
	rehome(world, defs, ch, to)


## A child's home is now `to` (with their parents, or taken in): the home bond, and set down there.
static func rehome(world, defs, ch, to: String) -> void:
	if ch is Dictionary:
		ch["home"] = to
		return
	for b in Social.bonds_of(world, ch.id, "home").duplicate():
		_end_quietly(world, b)
	if world.place_ids.has(to):
		Social.form(world, "home", ch.id, int(world.place_ids[to]), {}, true)
	world._home_cache = {}
	ch.ai.erase("carried")
	ch.ai.erase("play")
	ch.bed = null
	var area := Places.area(world, to)
	if area.size != Vector2i.ZERO:
		var bed := Places.free_bed(world, defs, area)
		ch.bed = bed if bed.x >= 0 else null
		ch.pos = _rest_spot(world, ch, to, area)


static func _end_quietly(world, b: Dictionary) -> void:
	world.bonds.erase(b)
	world.touch_bonds()
	world._home_cache = {}


## A child leaves the world with their parents (Exodus, to the city): kept, not alive, as they are.
static func leave(world, ch, city: String, from: String) -> void:
	if ch is Dictionary:
		world.pending.erase(ch)
		return
	ch.ai["left"] = {"to": "city", "city": city, "from": from, "t": world.time}
	ch.alive = false
	ch.died = world.time
	ch.cause = "left"
	ch.pos = null
	ch.bed = null
	for b in Social.bonds_of(world, ch.id, "home").duplicate():
		_end_quietly(world, b)


# --- births --------------------------------------------------------------------------------------

## A couple's chance of a child today (0 if they can't): both of an age, living together at a
## village; full while the elder is young, falling with age; none within `spacing_years` of their
## last; x the world's slowing near its ceiling (`slow`, -1 to work it out).
static func chance_per_day(world, defs, a, b, slow := -1.0) -> float:
	var ch: Dictionary = defs.config.chronicle
	var c := cfg(defs)
	var span: Array = ch.parent_age_years
	var ya := years(world, defs, a)
	var yb := years(world, defs, b)
	if ya < float(span[0]) or yb < float(span[0]) or ya > float(span[1]) or yb > float(span[1]):
		return 0.0
	var year_s := Clock.year_seconds(defs.config.calendar)
	var last := maxi(int(a.ai.get("last_child", -(1 << 40))), int(b.ai.get("last_child", -(1 << 40))))
	if world.time - last < int(float(c.spacing_years) * year_s):
		return 0.0
	var elder := maxf(ya, yb)
	var full := float(c.fertile_full_until)
	var f := 1.0 if elder <= full else lerpf(1.0, float(c.fertile_least), clampf((elder - full) / maxf(1.0, float(span[1]) - full), 0.0, 1.0))
	if slow < 0.0:
		slow = Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)
	return float(ch.offspring_chance_per_year) / float(Clock.year_days(defs.config.calendar)) * f * slow * roof_mult(world, defs, a, b)


## 0.87 (playtest: "Make sure baby probability goes up when sleeping in hut with multiple
## partners"): a couple whose beds are under one roof (`World.dwelling_at`) has x (1 + `roof_one` +
## `roof_per` x each other partner pair under that roof that either of them is in): a couple at home
## together x1.1 (the designer: "x1.1 for one couple"), each couple of someone living with two
## partners x1.3 (so they, in two couples, have 2.6 times a lone couple's base chance, against its
## 1.1); a couple sleeping apart x1. The bed
## rule stands (a child only where a bed is free). Ties and cost: bonds (partners) and the
## household's beds (needs: rest, the dwelling); a few dict reads a couple a day, only for couples
## of an age who may have one.
static func roof_mult(world, defs, a, b) -> float:
	var one := float(cfg(defs).get("roof_one", 0.0))
	var per := float(cfg(defs).get("roof_per", 0.0))
	if (per <= 0.0 and one <= 0.0) or a.bed == null or b.bed == null:
		return 1.0
	var roof = world.dwelling_at(a.bed)
	if roof == null or not is_same(roof, world.dwelling_at(b.bed)):
		return 1.0
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	var n := -1   # a-b is met from both sides
	for p in [a, b]:
		for q in Fellowship.partners_of(world, p):
			if q.bed != null and is_same(world.dwelling_at(q.bed), roof):
				n += 1
	return 1.0 + one + per * float(maxi(1, n) - 1)


## Whether a home can raise a child: a village on the map (a band on the road raises none).
static func can_raise_at(world, home: String) -> bool:
	return home != "" and world.place_ids.has(home) and Places.area(world, home).size != Vector2i.ZERO


## Whether a child could be born at `home` today: a village with a bed free for them (the designer:
## "children cost beds though, make that a thing").
static func room_at(world, defs, home: String) -> bool:
	return can_raise_at(world, home) and Places.free_bed(world, defs, Places.area(world, home)).x >= 0


## A household wants room for a child (Chronicle._hut_plan; Priorities' beds want counts the
## children's beds itself): a child at home without a bed, or a couple who could have one (of an
## age, past their spacing) and no bed free.
static func wants_room(world, defs, home: String, members: Array) -> bool:
	if not can_raise_at(world, home):
		return false
	for c in of_home(world, home):
		if c.bed == null:
			return true
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	var couple := false
	for m in members:
		for p in Fellowship.partners_of(world, m):   # 0.85: any of their partners
			if int(p.id) > int(m.id) and p in members and chance_per_day(world, defs, m, p, 1.0) > 0.0:
				couple = true
				break
		if couple:
			break
	return couple and Places.free_bed(world, defs, Places.area(world, home)).x < 0


## A child is born to `a` and `b` at `home`. The child entity, or null when the home is no village
## (then a record raised away, as before 0.84).
static func bear(world, defs, a, b, home: String):
	var Peoples = Lazy.l("res://sim/systems/peoples.gd")
	var people: String = Peoples.of_child(world, defs, a, b)   # format 14: a parent's people
	var tongue: String = Lazy.l("res://sim/systems/tongues.gd").of_place(world, defs, home) if world.place_ids.has(home) else ""   # 0.93: the culture of the village they're born in
	var nm: String = Peoples.name_for(world, defs, people, defs.config.newcomers.names, [a.name, b.name], tongue)   # 0.45: not a parent's name
	for p in [a, b]:
		p.ai["last_child"] = world.time
	if not can_raise_at(world, home):
		var rec := {"name": nm, "born": world.time, "parents": [a.id, b.id], "home": home,
				"arrive": world.time + int(defs.config.chronicle.come_of_age_years) * Clock.year_seconds(defs.config.calendar), "people": people}
		world.pending.append(rec)
		world.record("born", [a.id, b.id], {"name": nm, "place": home}, true)
		return null
	var e = make(world, defs, nm, world.time, people, [a.id, b.id], home)
	if tongue != "":
		e.ai["tongue"] = tongue
	world.record("born", [a.id, b.id], {"name": nm, "place": home, "child": e.id}, true)
	if not world.skipping and (a.id == world.pc or b.id == world.pc):
		world.pc_entity().ai["newborn"] = e.id   # the birth card (view/birth_card.gd): the player names them
	return e


## The entity: a child of `people` at `home`, its parents bound to it (quietly: the birth is the news).
static func make(world, defs, nm: String, born: int, people: String, parents: Array, home: String):
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = KIND
	e.name = nm
	e.born = born
	e.people = people if people != "" and defs.has("peoples", people) else Lazy.l("res://sim/systems/peoples.gd").default_id(defs)
	e.colour = String(defs.config.newcomers.get("colour", ""))
	e.tier = 2   # (no needs: a child is kept by the household, and nothing about them is simulated)
	e.ai["parents"] = parents.map(func(x): return int(x))
	world.add(e)
	Social.form(world, "home", e.id, int(world.place_ids[home]), {}, true)
	for pid in e.ai.parents:
		if world.entities.has(int(pid)):
			Social.form(world, "parent", int(pid), e.id, {}, true)
	var area := Places.area(world, home)
	var bed := Places.free_bed(world, defs, area)   # their own bed at home (none free, on an old world: none, and the household wants one)
	e.bed = bed if bed.x >= 0 else null
	e.pos = _rest_spot(world, e, home, area)
	return e


## The name the player is offered for their newborn, and another for each "Suggest another" (`k`):
## from the child's people's names (else the newcomers'), one nobody living carries, picked by a
## hash of the child and `k`: no draw on world.rng.
static func suggest(world, defs, e, k: int) -> String:
	if k <= 0:
		return String(e.name)
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var names: Array = Lazy.l("res://sim/systems/tongues.gd").names(defs, Lazy.l("res://sim/systems/tongues.gd").of_person(defs, e))   # 0.93: the child's culture
	if names.is_empty():
		names = defs.config.newcomers.names
	var taken := {}
	for o in world.living_people():
		taken[Newcomer.name_key(String(o.name))] = true
	for c in all(world):
		if c != e:
			taken[Newcomer.name_key(String(c.name))] = true
	for pid in e.ai.get("parents", []):
		var p = world.entities.get(int(pid))
		if p != null:
			taken[Newcomer.name_key(String(p.name))] = true
	var free: Array = names.filter(func(n): return not taken.has(Newcomer.name_key(String(n))) and String(n) != String(e.name))
	if free.is_empty():
		return String(e.name)
	return String(free[_hash(int(e.id) * 131 + k) % free.size()])


## The player names their child (Commands `name_child`): "" or why not. The birth and the news
## of it take the name (Names._rename).
static func name_refusal(world, e, nm: String) -> String:
	if not is_child(e) or not e.alive:
		return "There is no child to name."
	var pc = world.pc_entity()
	if not pc.id in parents_of(e):
		return "Only a parent names a child."
	if clean_name(nm) == "":
		return "A name of 2 to 20 letters."
	return ""


static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if ch == " " or ch == "-" or ch == "'" or (ch.to_lower() != ch.to_upper()):
			out += ch
	var words := []
	for w in out.split(" ", false):   # tidied as a village's name is: each word capitalised
		words.append(w.left(1).to_upper() + w.substr(1))
	out = " ".join(words)
	return out if out.length() >= 2 and out.length() <= 20 else ""


static func name_child(world, e, nm: String) -> void:
	var n := clean_name(nm)
	if n != String(e.name):
		Lazy.l("res://sim/systems/names.gd")._rename(world, e, String(e.name), n)
	world.pc_entity().ai.erase("newborn")


# --- the day ------------------------------------------------------------------------------------

## Once a day (live, the night's births job; the day step): births are elsewhere (Fellowship.births,
## Chronicle._births). Each child grows up when of age, follows a parent who moved, or, orphaned
## and alone, is taken in. Nothing else: a child has no needs, eats nothing and cannot die.
static func day(world, defs) -> void:
	var kids: Array = all(world).duplicate()
	if kids.is_empty():
		return
	var come := float(defs.config.chronicle.come_of_age_years)
	var due := {}   # home -> its children left alone there, due to be taken in (siblings together)
	for e in kids:
		if not e.alive:
			continue
		if years(world, defs, e) >= come:
			grow_up(world, defs, e)
			continue
		var home := _follow(world, defs, e)
		if home == "" or Places.members(world, home).is_empty():
			# Nobody grown left at home (all died or left, the player's household too) and no parent
			# living elsewhere: Asks' orphans has the live mornings to find them a household; after
			# ALONE_DAYS (or in a skip, where nobody is asked) they are taken in (`_orphaned`).
			e.ai["alone"] = int(e.ai.get("alone", 0)) + 1
			if world.skipping or int(e.ai.alone) >= ALONE_DAYS:
				if not due.has(home):
					due[home] = []
				due[home].append(e)
		else:
			e.ai.erase("alone")
			if e.bed == null:
				var bed := Places.free_bed(world, defs, Places.area(world, home))   # (a bed come free, or built for them)
				if bed.x >= 0:
					e.bed = bed
	for home in due:
		_orphaned(world, defs, due[home], home)


## Their home, or, with no parent living there and one living elsewhere at a village, the parent's
## (Moving, Settling, a move in, a village struck out: the children go with them).
static func _follow(world, defs, e) -> String:
	var home := Places.home_id(world, e)
	var elsewhere := ""
	for pid in parents_of(e):
		var p = world.entities.get(pid)
		if p == null or p.kind != "person" or not p.alive:
			continue
		var ph := Places.home_id(world, p)
		if ph == home:
			return home
		if elsewhere == "" and can_raise_at(world, ph):
			elsewhere = ph
	if elsewhere != "":
		rehome(world, defs, e, elsewhere)
		return elsewhere
	return home


## Children left alone at an emptied home (playtest: "handle situations where villages are
## depopulated but the kids are immortal"), siblings together: the nearest village within
## TAKE_IN_REACH with people and a bed free for each takes them all in (its household their foster
## family); with none, kin from beyond the hills take them away (they leave the world, as a family
## to the city does, and no longer count toward its ceiling). Never left alone. Returns where they
## went ("" beyond the map). Event `orphans` {children, from, place | far, near}.
static func _orphaned(world, defs, kids: Array, home: String) -> String:
	var from := Vector2(Places.area(world, home).get_center()) if home != "" else Vector2(-1, -1)
	if from.x < 0 or Places.area(world, home).size == Vector2i.ZERO:
		from = Vector2(kids[0].pos) if kids[0].pos != null else Vector2.ZERO
	var best := ""
	var best_d := INF
	var near := ""   # the nearest village with people (who hear of it either way)
	var near_d := INF
	# 0.99 (playtest: "the two broadham kids are now living in isolation but as head I didn't get asked
	# if I wanted to take them in"): never the player's household without their yes. Its turn comes as an
	# ask (below); passed over once they said no, in a skip (nobody to ask), or after ASK_PC_DAYS alone.
	var pc = world.pc_entity()
	var pc_home: String = Places.home_id(world, pc) if pc != null else ""
	var no_pc: bool = world.skipping
	for e in kids:
		if said_no_pc(e) or int(_ai_of(e).get("alone", 0)) >= ASK_PC_DAYS:
			no_pc = true
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not can_raise_at(world, pid) or Places.members(world, pid).is_empty():
			continue
		if pid == pc_home and no_pc:
			continue
		var d := (Vector2(Places.area(world, pid).get_center()) - from).length()
		if d < near_d:
			near_d = d
			near = pid
		if d <= TAKE_IN_REACH and d < best_d and Places.free_beds(world, defs, Places.area(world, pid)) >= kids.size():
			best_d = d
			best = pid
	var names: Array = kids.map(func(c): return String(c.name))
	if best != "" and best == pc_home:
		Lazy.l("res://sim/systems/asks.gd").ask_player_orphans(world, defs, kids)   # (asked, if they're free to be; they wait meanwhile: a child needs nothing)
		return ""
	if best != "":
		var foster := []
		for m in Places.members(world, best):
			foster.append(int(m.id))
		for e in kids:
			e.ai.erase("alone")
			take_in(world, defs, e, best, foster)
		world.record("orphans", [int(foster[0])], {"children": names, "from": home, "place": best, "near": best})
		return best
	for e in kids:
		e.ai.erase("alone")
		_beyond(world, e, home)
	world.record("orphans", [], {"children": names, "from": home, "far": 1, "near": near})
	return ""


## Taken away by kin beyond the map: out of the world, kept (not alive), as a family to the city.
static func _beyond(world, ch, from: String) -> void:
	ch.ai["left"] = {"to": "kin", "from": from, "t": world.time}
	ch.alive = false
	ch.died = world.time
	ch.cause = "left"
	ch.pos = null
	ch.bed = null
	for b in Social.bonds_of(world, ch.id, "home").duplicate():
		_end_quietly(world, b)


## Come of age: the child becomes a person (as Chronicle._new_adult makes one), on the same entity.
static func grow_up(world, defs, e) -> void:
	var cfg_n: Dictionary = defs.config.newcomers
	var home := Places.home_id(world, e)
	var parents := parents_of(e)
	var foster: Array = e.ai.get("foster", [])
	for k in ["parents", "foster", "carried", "play", "play_at", "alone", "no_pc", "step_from", "step_at", "step_pace"]:
		e.ai.erase(k)
	e.t2 = {}
	e.kind = "person"
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg_n.get("skills", {}):
		e.skills[sk] = maxf(float(e.skills.get(sk, 0.0)), float(cfg_n.skills[sk]))
	Lazy.l("res://sim/systems/skill_split.gd").give(defs, e)   # 1.6: everyone has the gathering skills
	for s in cfg_n.get("kit", []):
		e.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		world.ledger_change(s.item, int(s.qty))
	var Peoples = Lazy.l("res://sim/systems/peoples.gd")
	var pid := String(e.people)
	e.people = ""
	e.hp_max = 0
	Peoples.become(defs, e, pid if pid != "" and defs.has("peoples", pid) else Peoples.default_id(defs))
	e.tier = 2
	world._home_cache = {}
	var area := Places.area(world, home) if home != "" else Rect2i()
	if area.size != Vector2i.ZERO:
		if e.bed == null:   # (their own bed kept, as they come of age)
			var bed := Places.free_bed(world, defs, area, e)
			e.bed = bed if bed.x >= 0 else null
		Lazy.l(CHRONICLE).come_home(world, defs, e, area)
	for p in parents:
		if world.entities.has(p) and world.entities[p].alive:
			Social.shift(world, e.id, p, PARENT_WARMTH)
			Social.shift(world, p, e.id, PARENT_WARMTH)
	Lazy.l("res://sim/systems/asks.gd").fostered(world, {"foster": foster}, e)   # 0.50: raised by another household: fond of it
	world.record("came_of_age", [e.id], {"age": defs.config.chronicle.come_of_age_years, "place": home, "home": 1}, true)
	Lazy.l("res://sim/systems/apprentice.gd").come_of_age(world, defs, e)   # 0.99: an apprenticeship, as a new character takes


# --- where they are (live, the bubble) -----------------------------------------------------------

## Once a game minute (Sim's phase 5): each child is in the bubble (tier 1) while their home is
## within sight of the player (SHOWN_WITHIN tiles of its area), else tier 2, set down in bed, and
## nothing about them is looked at again until the player comes near. In the bubble a baby stays
## at its bed at home; a child plays a step every STEP_MINUTES near home by day and lies in bed by
## night. Homes are taken a household at a time (Children.of_home's lists), so a child costs a few
## comparisons a minute. No draw on world.rng.
## 1.3 (fire_kids_safe; the designer: "when someone sets a building alight with children in it, the
## children get out and go and stand somewhere safe"): while anything burns (`world.fires`, empty almost
## always), a child within SAFE_GAP of a burning building, or whose bed is in one, makes for the nearest
## open ground SAFE_GAP clear of every fire (`ai.safe` [x, y]), a step a minute (a baby too: carried out,
## drawn as a step), and stands there until those fires are out or down; away from the player it is set
## down there at once. Ties and cost: bonds (a household's children kept out of harm, by the same burning
## its grown-ups fight); one empty-list check a minute otherwise.
const SAFE_GAP := 3
const SHOWN_WITHIN := 24
const STEP_MINUTES := 2

static func minute(world, defs) -> void:
	if all(world).is_empty():
		return
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return
	var hr := Clock.hour(world.time)
	var night: bool = hr < DAY_FROM or hr >= DAY_TO
	var step: bool = (world.time / Clock.MINUTE) % STEP_MINUTES == 0
	var c := cfg(defs)
	var year_s := Clock.year_seconds(defs.config.calendar)
	var baby_from: int = world.time - int(float(c.baby_years) * float(year_s))     # born after this: a baby
	var youth_from: int = world.time - int(float(c.youth_years) * float(year_s))   # born before this: a youth
	var pp: Vector2i = pc.pos
	var fires := _fire_rects(world, defs)   # 1.3 (fire_kids_safe): [] almost always
	for home in _by_home:
		var kids: Array = _by_home[home]
		var a := Places.area(world, home) if home != "" else Rect2i()
		var near := a.size != Vector2i.ZERO and a.grow(SHOWN_WITHIN).has_point(pp)
		if not near:
			for e in kids:
				if e.tier != 2:
					e.tier = 2
					e.ai.erase("carried")
					e.ai.erase("step_from")
					if a.size != Vector2i.ZERO:
						e.pos = _rest_spot(world, e, home, a)
				if not fires.is_empty() or e.ai.has("safe"):
					if _flee_fire(world, e, e.pos, fires):
						e.pos = Vector2i(int(e.ai.safe[0]), int(e.ai.safe[1]))   # (away: set down there at once)
			continue
		# The household's once: where a bedless child lies (a bed of the household's: in its dwelling).
		var lie := Vector2i(-1, -1)
		for m in Places.members(world, home):
			if m.bed != null:
				lie = m.bed
				break
		if lie.x < 0:
			lie = a.get_center() if world.map.walkable(a.get_center()) else a.position
		# 0.97 (playtest: "a 5 year old wandering round Sedgeham while everyone else is asleep"): of an
		# evening (or before the day), the children go to bed once all the household's grown-ups have
		var abed := night
		if not abed and (hr >= HOUSE_ABED_FROM or hr < HOUSE_ABED_UNTIL):
			var ms: Array = Places.members(world, home)
			abed = not ms.is_empty() and ms.all(func(m): return m.action != null and String(m.action.get("type", "")) == "sleep")
		for e in kids:
			if e.tier != 1:
				e.tier = 1
			var spot: Vector2i = e.bed if e.bed != null else lie
			if (not fires.is_empty() or e.ai.has("safe")) and _flee_fire(world, e, spot, fires):
				_step_to(world, e, Vector2i(int(e.ai.safe[0]), int(e.ai.safe[1])))   # 1.3: out of the fire, a step a minute
				continue
			var born := int(e.born)
			if born > baby_from:
				_stay(e, spot)
			elif step or abed:
				_play(world, e, spot, abed, YOUTH_ROAM if born <= youth_from else ROAM)


## 1.3 (fire_kids_safe): the burning buildings' rectangles ([] while nothing burns).
static func _fire_rects(world, defs) -> Array:
	var out := []
	if world.fires.is_empty():
		return out
	var Burning = Lazy.l("res://sim/systems/burning.gd")
	for s in world.fires:
		if s.has("fire"):
			out.append(Burning._rect(defs, s))
	return out


static func _gap(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


static func _clear_of(fires: Array, p: Vector2i) -> bool:
	for r in fires:
		if _gap(r, p) < SAFE_GAP:
			return false
	return true


## Whether child `e` (its bed or play spot `spot`) is to keep out of the fires now: within SAFE_GAP of
## one, or its spot in one; then `ai.safe` holds where it stands (found once, the nearest open ground
## clear of every fire, ring by ring). Once nothing burns near, `ai.safe` goes and it carries on. True
## while it keeps out.
static func _flee_fire(world, e, spot: Vector2i, fires: Array) -> bool:
	if e.pos == null:
		return false
	var danger := not _clear_of(fires, e.pos)
	for r in fires:
		if r.has_point(spot):
			danger = true
	if not danger and (not e.ai.has("safe") or _clear_of(fires, spot)):
		e.ai.erase("safe")
		return false
	var at = e.ai.get("safe")
	if at is Array and _clear_of(fires, Vector2i(int(at[0]), int(at[1]))):
		return true
	var to := _safe_spot(world, fires, e.pos)
	e.ai["safe"] = [to.x, to.y]
	return true


static func _safe_spot(world, fires: Array, from: Vector2i) -> Vector2i:
	for r in range(1, SHOWN_WITHIN + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if world.map.in_bounds(p) and world.map.walkable(p) and not world.map.walled(p) and world.structure_at(p) == null and _clear_of(fires, p):
					return p
	return from


## A step toward `to` (as play steps: four ways, never over a wall); set down there if no step gets nearer.
static func _step_to(world, e, to: Vector2i) -> void:
	if e.pos == to:
		return
	var best: Vector2i = e.pos
	var best_d := maxi(absi(to.x - e.pos.x), absi(to.y - e.pos.y)) * 4 + absi(to.x - e.pos.x) + absi(to.y - e.pos.y)
	for d in STEPS:
		var q: Vector2i = e.pos + d
		var dd := maxi(absi(to.x - q.x), absi(to.y - q.y)) * 4 + absi(to.x - q.x) + absi(to.y - q.y)
		if dd < best_d and world.map.walkable(q) and not world.map.walled(q):
			best = q
			best_d = dd
	if best == e.pos:
		e.pos = to
		e.ai.erase("step_from")
		return
	e.ai["step_from"] = [e.pos.x, e.pos.y]
	e.ai["step_at"] = world.time
	e.ai["step_pace"] = Clock.MINUTE
	e.pos = best


## A baby stays at home, at its bed (else the household's), day and night.
static func _stay(e, spot: Vector2i) -> void:
	if e.ai.has("carried"):
		e.ai.erase("carried")   # (a world from the first 0.84 builds: babies were carried then)
	if e.ai.has("step_from"):
		e.ai.erase("step_from")
	if e.pos != spot:
		e.pos = spot


static func _play(world, e, spot: Vector2i, night: bool, roam: int) -> void:
	if night or e.pos == null:
		if e.pos != spot:
			e.pos = spot
			e.ai.erase("step_from")
		return
	if maxi(absi(e.pos.x - spot.x), absi(e.pos.y - spot.y)) > roam + 4:
		e.pos = spot
		e.ai.erase("step_from")
		return
	var slot := int(world.time / (PLAY_MINUTES * Clock.MINUTE))
	var tgt = e.ai.get("play")
	if not (tgt is Array) or int(e.ai.get("play_at", -1)) != slot:
		var h := _hash(int(e.id) * 7919 + slot)
		var t := spot + Vector2i(h % (2 * roam + 1) - roam, (h / 97) % (2 * roam + 1) - roam)
		if not world.map.walkable(t):
			t = spot
		tgt = [t.x, t.y]
		e.ai["play"] = tgt
		e.ai["play_at"] = slot
	var to := Vector2i(int(tgt[0]), int(tgt[1]))
	if to == e.pos:
		return
	var best: Vector2i = e.pos
	var best_d := maxi(absi(to.x - e.pos.x), absi(to.y - e.pos.y)) * 4 + absi(to.x - e.pos.x) + absi(to.y - e.pos.y)
	for d in STEPS:
		var q: Vector2i = e.pos + d
		var dd := maxi(absi(to.x - q.x), absi(to.y - q.y)) * 4 + absi(to.x - q.x) + absi(to.y - q.y)
		if dd < best_d and world.map.walkable(q) and not world.map.walled(q):   # (0.95: not over a wall)
			best = q
			best_d = dd
	if best == e.pos:
		e.ai["play"] = [e.pos.x, e.pos.y]   # (stuck: stay put until the next spot)
		return
	e.ai["step_from"] = [e.pos.x, e.pos.y]
	e.ai["step_at"] = world.time
	e.ai["step_pace"] = STEP_MINUTES * Clock.MINUTE
	e.pos = best


const STEPS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]   # 0.91.1: four ways


## Where a child sleeps: a parent's bed at home, else anyone's at home, else the middle of home.
static func _rest_spot(world, e, home: String, area: Rect2i) -> Vector2i:
	if e.bed != null:
		return e.bed
	for pid in parents_of(e):
		var p = world.entities.get(pid)
		if p != null and p.alive and p.kind == "person" and p.bed != null and Places.home_id(world, p) == home:
			return p.bed
	for m in Places.members(world, home):
		if m.bed != null:
			return m.bed
	var c := area.get_center()
	if world.map.walkable(c):
		return c
	return area.position


static func _hash(x: int) -> int:
	var h: int = (x * 2654435761 + 40503) & 0x7fffffff
	h = ((h >> 13) ^ h) * 1274126177 & 0x7fffffff
	return h


# --- an old world --------------------------------------------------------------------------------

## On load, once there is anything to do: every child of `world.pending` raised away becomes a child
## at home (theirs, else a living parent's), aged from their birth, their parents bound to them. One
## with no home to go to stays pending (and arrives grown, as before). Returns how many came home.
static func retrofit(world, defs) -> int:
	if world.pending.is_empty():
		return 0
	var n := 0
	for rec in world.pending.duplicate():
		var home := String(rec.get("home", ""))
		if not can_raise_at(world, home):
			home = ""
			for pid in rec.get("parents", []):
				var p = world.entities.get(int(pid))
				if p != null and p.kind == "person" and p.alive and can_raise_at(world, Places.home_id(world, p)):
					home = Places.home_id(world, p)
					break
		if home == "":
			continue
		var e = make(world, defs, String(rec.get("name", "a child")), int(rec.get("born", world.time)), String(rec.get("people", "")), rec.get("parents", []), home)
		if rec.has("foster"):
			e.ai["foster"] = rec.foster.map(func(x): return int(x))
		for pid in e.ai.parents:
			var p = world.entities.get(int(pid))
			if p != null and p.alive:
				p.ai["last_child"] = maxi(int(p.ai.get("last_child", -(1 << 40))), int(e.born))
		world.pending.erase(rec)
		n += 1
	return n
