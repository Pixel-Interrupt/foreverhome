extends RefCounted
## 0.49: doors (the player, playtesting 0.48.0: "I shouldn't be able to sleep in huts at villages
## unless they let me, atm I think I just can. Maybe stop me walking inside at all unless they
## specifically open the hut and/or regard.")
##
## A dwelling (a structure that sleeps people: `capacity` > 0, a hut, a stone house, a
## lean-to) is its household's: the home of whoever beds in it, else of the map place it
## stands in (or on the outskirts of) while anyone lives there. A dwelling nobody lives in (a
## deserted village, an empty lean-to in the wilds) is open to all. To everyone else it is
## **shut**, unless
##   1. they live there (that home, or their bed is in it);
##   2. it is left open to guests (`guests`, 0.45 hospitality) and they come in peace;
##   3. they have been let in: "Could I stay the night?" (`ask_stay`, Requests) puts
##      `ai.let_in = {place, until, by}` on the asker, the household's doors open until noon;
##   4. the household's door is open to them: one of it thinks DOOR_REGARD of them or more,
##      or is their friend or partner.
## The rule is everyone's (player and villagers alike): nobody steps into a shut dwelling
## from outside (`step_refusal`, checked by `walk_dir` and on every step of a walk in
## Movement), routes go round them (`route`), nobody sleeps in one (`sleep_refusal`), and
## walking out is always allowed (a permission that ran out, a world loaded with someone
## inside). Taking from a hut's store from outside is still theft's business.
##
## Nothing new is saved but `let_in` and `asked_stay` on the entities' `ai` (whole numbers
## and a place id: the codec carries them; no format change).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")

const DOOR_REGARD := 30.0       # one of the household thinking this much of you: their door is open to you
const STAY_REGARD := 10.0       # under this, "Could I stay the night?" is refused out of hand
const STAY_REST := Clock.DAY    # after a "not tonight", not asked again for this long
const NOON := 12                # a night's stay ends at noon...
const NIGHT_ENDS := 6           # ...today's if asked before this hour (the night under way), else tomorrow's
const ROUTE_TRIES := 4          # a route re-planned round this many rounds of shut doors at most

const BED := "bed:"             # the household of a lone sleeper with no home: "bed:<id>"


# --- what a dwelling is, and whose --------------------------------------------------------------

static func is_dwelling(defs, s) -> bool:
	if s == null:
		return false
	var d: Dictionary = defs.get_def("structures", s.type)
	return int(d.get("capacity", 0)) > 0 or d.has("tent")   # 0.62: a tent is its pitcher's household's (systems/tents.gd)


## 0.62: a pitched tent (systems/tents.gd): its pitcher's, never its place's.
static func _tent(defs, s: Dictionary) -> bool:
	return defs.get_def("structures", s.type).has("tent")


static func rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## The living who bed in a dwelling, in id order.
static func sleepers(world, defs, s: Dictionary) -> Array:
	var r := rect(defs, s)
	var out := []
	var taken: Dictionary = Places.roster(world).taken   # 0.49 (speed, with phone049): nobody's bed in it, no look at everyone
	var any := false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if taken.has(Vector2i(x, y)):
				any = true
	if not any:
		return out
	for o in world.living_people():
		if o.kind == "person" and o.alive and o.bed != null and r.has_point(o.bed):
			out.append(o)
	return out


## Whose a dwelling is, as a home id ("brackenford", "group:17", "bed:<id>" for a homeless
## sleeper), or "" for nobody's (no one lives in it or in its place).
static func household(world, defs, s: Dictionary) -> String:
	if _tent(defs, s):
		return Lazy.l("res://sim/systems/tents.gd").household(world, s)
	for o in sleepers(world, defs, s):
		var h := Places.home_id(world, o)
		return h if h != "" else BED + str(o.id)
	var place := Hospitality.place_of(world, s)
	if place != "" and _lived_in(world, place):
		return place
	return ""


static func _lived_in(world, place: String) -> bool:
	return not Places.members(world, place).is_empty()


## The living of a household (`household`'s id).
static func members(world, home: String) -> Array:
	if home.begins_with(BED):
		var o = world.entities.get(int(home.substr(BED.length())))
		return [o] if o != null and o.alive else []
	return Places.members(world, home).duplicate()   # (the kept roster, in id order; a copy, since a caller may move them)


## Whether `e` lives in a dwelling: its place is their home, or their bed is in it.
static func lives_in(world, defs, s: Dictionary, e) -> bool:
	return _at_home(world, defs, s, e) or (Places.home_id(world, e) != "" and household(world, defs, s) == Places.home_id(world, e))


## lives_in's quick half (no look at who beds there): their bed is in it, or it stands in their home place.
static func _at_home(world, defs, s: Dictionary, e) -> bool:
	if _tent(defs, s):   # 0.62: the pitcher's (their household's: `door` asks it)
		return int(s.get("pitched_by", -1)) == int(e.id)
	if e.bed != null and rect(defs, s).has_point(e.bed):
		return true
	var mine := Places.home_id(world, e)
	return mine != "" and Hospitality.place_of(world, s) == mine


# --- the door ------------------------------------------------------------------------------------

## The door of a dwelling to `e`: {open: bool, why: String (a key), by: the person it's
## open through, or null}. why: "home", "nobody", "band" (0.83.2), "guests", "let_in", "partner",
## "friend", "regard", "shut".
static func door(world, defs, s: Dictionary, e) -> Dictionary:
	if e.ai.has("restless"):
		return Lazy.l("res://sim/systems/restless.gd").door(world, defs, s, e)   # 1.6: shut to the dead till it gives
	if _at_home(world, defs, s, e):
		return {"open": true, "why": "home", "by": null}
	var home := household(world, defs, s)
	if home != "" and home == Places.home_id(world, e):
		return {"open": true, "why": "home", "by": null}   # (their household's, standing outside its place)
	if home == "":
		return {"open": true, "why": "nobody", "by": null}
	if (e.ai.has("camp_bed") or e.ai.has("follow") or e.ai.has("sally")) and Lazy.l("res://sim/systems/orders.gd").band_door(world, defs, s, e):
		return {"open": true, "why": "band", "by": null}   # 0.83.2: a bed of the band's camp tonight (systems/orders.gd)
	var Repute = Lazy.l("res://sim/systems/repute.gd")
	if Repute.bad_name(defs, e) and Repute.shut_out(world, defs, members(world, home), e):
		return {"open": false, "why": "shunned", "by": null}   # 0.59: strangers who have heard ill of them (repute.gd), guests or not
	if Hospitality.is_on(s, Hospitality.GUESTS) and not home.begins_with(BED) and Hospitality.guest_of(world, e, home):
		return {"open": true, "why": "guests", "by": null}
	var let = e.ai.get("let_in")
	if let is Dictionary and String(let.get("place", "")) == home and world.time < int(let.get("until", 0)):
		return {"open": true, "why": "let_in", "by": world.entities.get(int(let.get("by", -1)))}
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	if Bent.banned_from(world, e, home):
		return {"open": false, "why": "banned", "by": null}   # 0.54: driven out (or a caster told to go): shut, whoever they know
	var ms := members(world, home)
	for kind in ["partner", "friend"]:
		for m in ms:
			if m.id != e.id and not Social.bonds_between(world, m.id, e.id, kind).is_empty():
				return {"open": true, "why": kind, "by": m}
	var best = null
	var best_r := -INF
	for m in ms:
		if m.id == e.id:
			continue
		var r := Social.opinion(world, m.id, e.id)
		if r > best_r:
			best_r = r
			best = m
	# 0.54 (systems/bent.gd): a caring village opens its door at less regard (the `welcome` effect)
	var welcome: float = maxf(0.0, Bent.effect(world, defs, home, "welcome")) * float(Bent.cfg(defs).get("welcome_regard", 0.0))
	if best != null and best_r >= DOOR_REGARD - welcome:
		return {"open": true, "why": "regard", "by": best}
	return {"open": false, "why": "shut", "by": best}


static func is_shut(world, defs, s, e) -> bool:
	return s != null and not bool(door(world, defs, s, e).open)


## Whether stepping from `from` onto `to` takes `e` into a dwelling shut to them: "" or the
## words. Walking about inside one, or out of it, is never refused.
static func step_refusal(world, defs, e, from: Vector2i, to: Vector2i) -> String:
	var wall := wall_refusal(world, defs, e, from, to)   # 0.95: walls block everyone; a gate bars only hostiles
	if wall != "":
		return wall
	var s = world.dwelling_at(to)
	if s == null or e.kind != "person":
		return ""
	if from == to or world.dwelling_at(from) == s:
		return ""
	if not is_shut(world, defs, s, e):
		return ""
	return shut_words(world, defs, s)


## 0.95 (the designer: "palisades and stone walls now block everyone's walking"): a step onto a wall
## tile with no gate on it is refused to anyone (off a wall, as a climber steps down, is not); a step
## onto a gate is refused to hostiles (raiders, hostile beasts, the restless dead, and hostile bands:
## `hostile_walker`), who treat it as wall. "" if the step is free of walls.
static func wall_refusal(world, defs, e, from: Vector2i, to: Vector2i) -> String:
	if from == to or world.map.walled(from):
		return ""
	if world.map.walled(to):
		var s = world.structure_at(to)
		var label := String(defs.get_def("structures", s.type).get("label", "wall")).to_lower() if s != null and defs != null else "wall"
		return "A %s is in the way: go round by a gate." % label
	if world.gate_at(to) != null and hostile_walker(e) \
			and not (e.ai.has("restless") and Lazy.l("res://sim/systems/restless.gd").gave(world, e, world.gate_at(to))):   # (1.6: till it gives)
		return "The gate is barred."
	return ""


## Whether walls and gates bar `e` alike: someone or something hostile (a raider going for a place,
## a hostile beast, the restless dead, a hostile band's people).
static func hostile_walker(e) -> bool:
	if e == null:
		return false
	if e.hostile or e.ai.has("restless"):   # (1.6: come in love or not)
		return true
	var raid: Dictionary = e.ai.get("raid", {})
	return not raid.is_empty() and String(raid.get("stage", "")) == "going"


## "The door's shut: that's Bree's hut."
static func shut_words(world, defs, s: Dictionary) -> String:
	return "The door's shut: that's %s." % whose_words(world, defs, s)


## "Bree's hut", "Bree and Orrin's hut", "Brackenford's stone house", "the Hollowoak band's lean-to".
static func whose_words(world, defs, s: Dictionary) -> String:
	if _tent(defs, s):   # 0.62: "Bree's tent"
		return Lazy.l("res://sim/systems/tents.gd").whose_words(world, defs, s)
	var label := String(defs.get_def("structures", s.type).label).to_lower()
	var names: Array = sleepers(world, defs, s).map(func(o): return String(o.name))
	if names.size() == 1:
		return "%s's %s" % [names[0], label]
	if names.size() == 2:
		return "%s and %s's %s" % [names[0], names[1], label]
	var home := household(world, defs, s)
	if home == "" or home.begins_with(BED):
		return "someone's %s" % label
	return "%s's %s" % [Places.mid(world, home), label]


## The door in words for the screen (the inspector, the hut's board): "" for one's own home.
static func door_words(world, defs, s: Dictionary, e) -> String:
	var d := door(world, defs, s, e)
	var by: String = String(d.by.name) if d.by != null else ""
	match String(d.why):
		"home":
			return ""
		"nobody":
			return "Nobody lives here: the door is open."
		"guests":
			return "Open to you: left open to travellers."
		"let_in":
			var let: Dictionary = e.ai.get("let_in", {})
			return "Open to you: %s asked you in, until %s." % [by if by != "" else "they", _until_words(world, int(let.get("until", 0)))]
		"partner":
			return "Open to you: %s is your partner." % by
		"friend":
			return "Open to you: %s is your friend." % by
		"regard":
			return "Open to you: %s thinks well of you." % by
		"band":   # 0.83.2
			return "Open to you: a bed of your band's camp tonight."
		"banned":
			return "Shut to you: %s has driven you out." % Places.mid(world, household(world, defs, s))
		"shunned":   # 0.59 (systems/repute.gd)
			return "Shut to you: it's %s, and they've heard about you." % whose_words(world, defs, s)
	return "Shut to you: it's %s. Ask one of them if you could stay the night." % whose_words(world, defs, s)


static func _until_words(world, until: int) -> String:
	return "noon today" if Clock.day(until) == Clock.day(world.time) else "noon tomorrow" if Clock.day(until) == Clock.day(world.time) + 1 else "noon"


## Why `e` can't sleep (or rest) where they stand: "" or the words.
static func sleep_refusal(world, defs, e) -> String:
	if e.pos == null:
		return ""
	var s = world.dwelling_at(e.pos)
	if s != null and is_shut(world, defs, s, e):
		return "You'd need to be asked in to sleep here: it's %s." % whose_words(world, defs, s)
	return ""


# --- routes ----------------------------------------------------------------------------------------

## A route for `e` from `from` to `to` that steps into no dwelling shut to them: the shared
## route's tiles (Pathing.find), re-planned with those dwellings' tiles closed for this one
## search (the route grid is shared, so they are opened again at once). [] if there's no way;
## the plain route if no way round could be found (the door stops them at it). 0.62.1: beyond
## `Roads.REACH` it is the first stage of the way (`Roads.stage`), each round's search as short.
static func route(world, defs, e, from: Vector2i, to: Vector2i) -> Array:
	var Roads = Lazy.l("res://sim/systems/roads.gd")   # 0.62.1: a long way a stage at a time (systems/roads.gd)
	var path: Array = Roads.stage(world.map, from, to)
	# 0.95: walls are closed to everyone in the route grid itself (Pathing); a hostile walker finds the
	# gates barred too, so their route goes round them (none round: the plain way, and the gate stops
	# them at it; in a fight they climb, Combat._over_wall)
	var wall_tiles := []
	if not world._gate_at.is_empty() and hostile_walker(e) and path.any(func(p): return world._gate_at.has(p)):
		var round: Array = Roads.stage(world.map, from, to, world._gate_at.keys())
		if not round.is_empty():
			path = round
			wall_tiles = world._gate_at.keys()
	if path.is_empty() or world._dwelling_at.is_empty():
		return path
	var start = world.dwelling_at(from)
	var avoid := {}
	var checked := {}
	for i in ROUTE_TRIES:
		var found := _shut_on(world, defs, e, from, path, start, checked)
		if found.is_empty():
			return path
		for s in found:
			avoid[int(s.id)] = s
		var tiles := []
		for id in avoid:
			var r := rect(defs, avoid[id])
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					tiles.append(Vector2i(x, y))
		var again: Array = Roads.stage(world.map, from, to, tiles + wall_tiles)
		if again.is_empty():
			return path
		path = again
	return path


## The dwellings shut to `e` that a route steps into from outside (not `start`, the one
## they stand in). `checked` remembers each dwelling's answer for this search.
static func _shut_on(world, defs, e, from: Vector2i, path: Array, start, checked: Dictionary) -> Array:
	var out := []
	var prev = start
	for p in path:
		var s = world.dwelling_at(p)
		if s != null and s != prev and s != start:
			var id := int(s.id)
			if not checked.has(id):
				checked[id] = is_shut(world, defs, s, e)
			if bool(checked[id]) and not out.has(s):
				out.append(s)
		prev = s
	return out


# --- "Could I stay the night?" ---------------------------------------------------------------------

## The noon a night's stay asked for now lasts until: today's if the night is still under way
## (before NIGHT_ENDS), else tomorrow's.
static func stay_until(t: int) -> int:
	var noon := Clock.day(t) * Clock.DAY + NOON * Clock.HOUR
	return noon if Clock.hour(t) < NIGHT_ENDS else noon + Clock.DAY


## Whether `target` has a household `asker` could ask to stay with: their home id, or "".
static func stay_home(world, asker, target) -> String:
	var home := Places.home_id(world, target)
	if home == "" or Places.is_group_home(home) or bool(target.hostile) or home == Places.home_id(world, asker):
		return ""   # (a band's camp isn't asked into: it is where raiders sleep, as 0.45's "stay")
	return home


## Why `target` wouldn't take `asker` in tonight ("" if they might: a roll on their regard).
static func stay_refusal(world, defs, asker, target) -> String:
	var home := stay_home(world, asker, target)
	if home == "":
		return "%s has no home to ask you into." % target.name
	var area := Places.area(world, home)
	var any = null
	for s in Places.in_area(world, area):
		if is_dwelling(defs, s) and not _tent(defs, s):   # (0.62: a tent pitched there is its pitcher's, not the household's)
			any = s
			break
	if any == null:
		return "%s has no roof to offer." % target.name
	var d := door(world, defs, any, asker)
	if bool(d.open) and String(d.why) == "let_in":
		return "You're asked in already, until %s." % _until_words(world, int(asker.ai.let_in.get("until", 0)))
	if bool(d.open) and String(d.why) != "nobody":
		return "No need to ask: %s" % door_words(world, defs, any, asker).trim_prefix("Open to you: ")
	if world.time - int(target.ai.get("asked_stay", {}).get(str(asker.id), -STAY_REST)) < STAY_REST:
		return "%s has said not tonight. Ask again tomorrow." % target.name
	var regard := Social.opinion(world, target.id, asker.id)
	if regard > Lazy.l("res://sim/systems/cold.gd").ILL and Lazy.l("res://sim/systems/cold.gd").through(defs, asker):
		return ""   # 1.3.2 (cold_shelter): nobody freezes on a doorstep, bed or no bed
	if regard < STAY_REGARD:
		return "%s doesn't know you well enough to take you in (regard %d, needs %d)." % [target.name, roundi(regard), int(STAY_REGARD)]
	if Places.free_bed(world, defs, area).x < 0:
		return "There's no bed free at %s." % Places.mid(world, home)
	return ""


## The `ask_stay` request: "" when answered (the reply is an event), else why it couldn't be asked.
static func ask_stay(world, defs, asker, target) -> String:
	var why := stay_refusal(world, defs, asker, target)
	if why != "":
		return why
	var home := stay_home(world, asker, target)
	var cold: bool = Lazy.l("res://sim/systems/cold.gd").through(defs, asker)
	if not cold and world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
		var asked: Dictionary = target.ai.get("asked_stay", {})
		asked[str(asker.id)] = world.time
		target.ai["asked_stay"] = asked
		world.record("reply", [target.id, asker.id], {"kind": "declined", "text": "%s: \"Not tonight.\" (Ask again tomorrow.)" % target.name})
		return ""
	var until := stay_until(world.time)
	asker.ai["let_in"] = {"place": home, "until": until, "by": int(target.id)}
	world.record("let_in", [target.id, asker.id], {"place": home, "until": until}, asker.id == world.pc)
	world.record("reply", [target.id, asker.id], {"kind": "agreed", "text": "%s: \"%s\" (%s's doors are open to you until %s.)" % [
			target.name, "Come in out of the cold." if cold else "There's a bed for you. Come in.", Places.label(world, home), _until_words(world, until)]})
	return ""
