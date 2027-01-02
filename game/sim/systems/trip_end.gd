extends RefCounted
## 1.2 (band_disband_told; the designer's 1.1 playtest: on an exploring trip with Ghrask the player
## slept, and woke to find the band broken up "with no word and no choice"). A band with the player
## in it never ends unseen: when its errand is done (`ASK`: the ground worked, the ruin searched,
## the trading done, the days out run, nobody to fight), Trip.finish asks `hold` first, and the band
## waits where it is while the player is asked, as a petition (systems/petitions.gd, kind `KIND`,
## brought by the leader, or the first of the band when the player leads; it opens on waking too):
##   - **Home together**: the trip ends as it would have (its outcome and what came of it kept).
##   - **Stay on**: another stay where they are (`Trip.stay_hours`, the ruin's ExploreTrip.HOURS,
##     a patrol's watch), or a day more out when the days ran out; offered while there is anything
##     left to do there (a ruin not picked over).
##   - **Go on**: on to the next place of the same kind from where the band stands (the next ruin or
##     site, other woods or water at least `ON_NEAR` tiles off, another village to trade with), never
##     beyond a gate.
## Each stay or going on gives the trip a day more (`ext`, Trip.most_days). Unanswered, it lapses as
## Home together after `HOURS`. Only one petition waits at a time: a band whose word waits behind
## another is asked once that one is answered (`hour`, from Trip.hour), and let go home if the
## player has left it. Outcomes of a fight, a death, a skip, or the player's own Go home end it as
## before. A band without the player ends as before, with a line in the history (Trip.on_end).
##
## State: the trip's `ai.trip.end` {o: outcome, d: its data, t, asked}, `ai.trip.ext` (days added);
## whole numbers and words (`d` is the trip's data as finish already keeps it). No format change.
## Cost: a dictionary look in Trip.finish; the waiting band's minute is skipped (Trip._there).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const TRIP := "res://sim/systems/trip.gd"
const PETITIONS := "res://sim/systems/petitions.gd"
const KEY := "end"
const GO := "go"               # set as the trip is let go (finish then ends it)
const KIND := "trip_end"
const ASK := ["hunted", "searched", "long", "traded", "no_deal", "quiet", "explored", "found", "nothing", "nothing_there", "tended", "not_found", "bridged", "unbridged"]
const HOURS := 12              # the petition waits this long; then home
const BEHIND_HOURS := 24       # a band whose word waits behind another petition waits this long at most
const ON_NEAR := 12            # tiles: other ground to go on to is at least this far from where they are
const ON_KINDS := ["hunt", "forage", "fish", "quarry", "explore", "trade", "patrol", "prospect"]
const NO_STAY := ["trade", "tend", "seek", "prospect"]   # kinds whose errand, done, leaves nothing to stay for
const NONE := {}


static func owns(kind: String) -> bool:
	return kind == KIND


static func _trip():
	return Lazy.l(TRIP)


## Whether the player is of band `g` with someone else (a band of one has nobody to break up).
static func _with_pc(world, g) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or _trip().band_of(world, pc) != g:
		return false
	return _trip().people(world, g).filter(func(m): return m.alive and m.id != world.pc).size() > 0


## Trip.finish's first word: true when the band waits for the player instead of ending now.
static func hold(world, defs, g, outcome: String, data: Dictionary) -> bool:
	var tr: Dictionary = _trip().state(g)
	if tr.has(GO):
		return false
	if tr.has(KEY):
		if outcome in ASK:
			return true   # (still waiting: the minute's check asks again)
		tr.erase(KEY)   # (a death, a fight, the player's Go home: it ends now, as before)
		return false
	if world.skipping or not outcome in ASK or not String(tr.get("stage", "")) in ["out", "there"] or not _with_pc(world, g):
		return false
	tr[KEY] = {"o": outcome, "d": data.duplicate(true), "t": world.time}
	_ask(world, defs, g)
	return true


## Once an hour (Trip.hour) for a waiting band: let go if the player has left it, or it waited behind
## another petition too long; else asked once nothing else waits.
static func hour(world, defs, g) -> void:
	var tr: Dictionary = _trip().state(g)
	var e: Dictionary = tr.get(KEY, NONE)
	if e.is_empty():
		return
	if not _with_pc(world, g) or (not e.has("asked") and world.time - int(e.get("t", world.time)) > BEHIND_HOURS * Clock.HOUR):
		release(world, defs, g)
		return
	var p: Dictionary = Lazy.l(PETITIONS).pending(world)
	if p.is_empty():
		_ask(world, defs, g)
	elif not (owns(String(p.get("kind", ""))) and int(p.get("g", -1)) == int(g.id)) and e.has("asked"):
		release(world, defs, g)   # (asked, and the petition is gone: answered or lapsed elsewhere)


## The band goes home: the trip ends with what it had when it was done.
static func release(world, defs, g) -> void:
	var tr: Dictionary = _trip().state(g)
	var e: Dictionary = tr.get(KEY, NONE)
	tr.erase(KEY)
	tr[GO] = 1
	_trip().finish(world, defs, g, String(e.get("o", "away")), e.get("d", NONE))


static func _ask(world, defs, g) -> void:
	var tr: Dictionary = _trip().state(g)
	var Petitions = Lazy.l(PETITIONS)
	if not Petitions.pending(world).is_empty():
		return
	var from = _trip().leader(world, g)
	if from == null or from.id == world.pc:
		from = null
		for m in _trip().people(world, g):
			if m.alive and m.id != world.pc:
				from = m
				break
	if from == null:
		return
	if Petitions.arrive(world, defs, {"kind": KIND, "from": int(from.id), "nm": String(from.name), "g": int(g.id), "hours": HOURS}):
		tr[KEY]["asked"] = 1


# --- the petition ------------------------------------------------------------------------------------

static func _band(world, p: Dictionary):
	var g = world.entities.get(int(p.get("g", -1)))
	return g if _trip().is_trip(g) and g.alive else null


## Why it has gone stale ("" while it stands).
static func stale(world, _defs, p: Dictionary) -> String:
	var g = _band(world, p)
	if g == null or not _trip().state(g).has(KEY):
		return "The band has gone home."
	if not _with_pc(world, g):
		return "You're no longer with the band."
	return ""


## The next place of the band's kind from where it stands ({} none): not where it is, never beyond a
## gate; other ground at least ON_NEAR tiles off.
static func next_target(world, defs, g) -> Dictionary:
	var tr: Dictionary = _trip().state(g)
	var k := String(tr.get("k", ""))
	var l = _trip().leader(world, g)
	if not k in ON_KINDS or l == null or l.pos == null:
		return NONE
	var here := Vector2i(int(tr.get("x", -1)), int(tr.get("y", -1)))
	for t in _trip().targets(world, defs, l, k):
		if t.has("far") or String(t.to).begins_with("far:"):
			continue
		var at := Vector2i(int(t.x), int(t.y))
		if maxi(absi(at.x - here.x), absi(at.y - here.y)) < ON_NEAR:
			continue
		if String(t.to) == String(tr.get("to", "")) and not String(t.to) in ["woods", "deep", "home"]:
			continue
		return t
	return NONE


## Whether staying on has anything to do: a ruin not picked over; else any stay.
static func _can_stay(world, defs, g) -> bool:
	var tr: Dictionary = _trip().state(g)
	var e: Dictionary = tr.get(KEY, NONE)
	if String(e.get("o", "")) == "long":
		return true
	if String(e.get("o", "")) in ["bridged", "nothing"]:   # 1.5: it stands; 1.7: there is nothing there
		return false
	match String(tr.get("k", "")):
		"explore":
			var r = Lazy.l("res://sim/systems/explore_trip.gd").ruin_of(world, tr)
			return r != null and not Lazy.l("res://sim/systems/ruins.gd").picked_over(defs, r)
	return not String(tr.get("k", "")) in NO_STAY


static func _stay_hours(tr: Dictionary) -> int:
	var k := String(tr.get("k", ""))
	if k == "explore":
		return int(Lazy.l("res://sim/systems/explore_trip.gd").HOURS)
	if k == "patrol":
		return int(_trip().PATROL_HOURS)
	return int(_trip().stay_hours(k))


static func options(world, defs, p: Dictionary) -> Array:
	var g = _band(world, p)
	var out := [{"id": "home", "label": "Home together", "can": true, "sub": "The band heads home with what it has."}]
	if g == null:
		return out
	var tr: Dictionary = _trip().state(g)
	var long: bool = String(tr.get(KEY, NONE).get("o", "")) == "long"
	var stay := _can_stay(world, defs, g)
	if stay or not String(tr.get("k", "")) in NO_STAY:   # 1.7: never offered where there is never any staying
		out.append({"id": "stay", "label": "Keep on" if long else "Stay on", "can": stay,
			"sub": ("A day more before they turn for home." if long else "Another %d hours here." % _stay_hours(tr)) if stay else "Nothing more to do here."})
	var t := next_target(world, defs, g)
	out.append({"id": "on", "label": "Go on", "can": not t.is_empty(), "sub": ("On to %s." % String(t.nm)) if not t.is_empty() else "Nowhere else to go from here."})
	return out


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var g = _band(world, p)
	if g == null or not _trip().state(g).has(KEY):
		return
	var tr: Dictionary = _trip().state(g)
	match choice:
		"stay":
			if not _can_stay(world, defs, g):
				release(world, defs, g)
				return
			tr.erase(KEY)
			tr["ext"] = int(tr.get("ext", 0)) + 1
			if String(tr.get("stage", "")) == "there":
				tr["at"] = world.time
			_said(world, g, "stay")
		"on":
			var t := next_target(world, defs, g)
			if t.is_empty():
				release(world, defs, g)
				return
			tr.erase(KEY)
			tr["ext"] = int(tr.get("ext", 0)) + 1
			tr["to"] = String(t.to)
			tr["nm"] = String(t.nm)
			tr["x"] = int(t.x)
			tr["y"] = int(t.y)
			tr["stage"] = "out"
			tr.erase("at")
			var l = _trip().leader(world, g)
			if l != null and l.ai.has("sally"):
				l.ai.sally["x"] = int(t.x)
				l.ai.sally["y"] = int(t.y)
				l.ai.sally["nm"] = String(t.nm)
			_said(world, g, "on")
		_:
			var e: Dictionary = tr.get(KEY, NONE)
			if _trip().head_home(world, defs, g, String(e.get("o", "away")), e.get("d", NONE)):   # 1.7: a caravan keeps together till it is home, its guards too
				tr.erase(KEY)
				tr["ext"] = int(tr.get("ext", 0)) + 1
				_said(world, g, "home")
				return
			release(world, defs, g)


static func _said(world, g, how: String) -> void:
	var tr: Dictionary = _trip().state(g)
	var who := [world.pc]
	for m in _trip().people(world, g):
		if m.id != world.pc:
			who.append(int(m.id))
	world.record("trip_on", who, {"k": String(tr.get("k", "")), "nm": String(tr.get("nm", "")), "how": how})


## The petition in words: what the band has done, and the question.
static func words(world, defs, p: Dictionary) -> String:
	var g = _band(world, p)
	if g == null:
		return "The band has gone home."
	var tr: Dictionary = _trip().state(g)
	var e: Dictionary = tr.get(KEY, NONE)
	var d: Dictionary = e.get("d", NONE)
	var nm := String(tr.get("nm", "there"))
	if nm.begins_with("The "):
		nm = "the " + nm.substr(4)
	var done := ""
	match String(e.get("o", "")):
		"hunted":
			done = "The band is done at %s: %s." % [nm, _got(defs, d.get("got", NONE), "nothing to show for it")]
		"searched":
			done = "The band has searched %s: %s." % [nm, _got(defs, d.get("got", NONE), "nothing found")]
		"long":
			done = "The band has been out %d days." % maxi(1, (world.time - int(tr.get("out", world.time))) / Clock.DAY)
		"traded":
			done = "The trading at %s is done." % nm
		"no_deal":   # 1.3.2 (caravan_alone)
			done = "Nothing was traded at %s." % nm
		"quiet":
			done = "Nobody to fight at %s." % nm
		"nothing":   # 1.7 (explore_rumours)
			done = "The band found no %s here: the tale was only a tale." % nm if String(tr.get("k", "")) != "prospect" else "The band found no ore here: the tale was only a tale."
		"explored":
			done = "The band has seen %s." % nm
		_:
			done = "The band's errand at %s is done." % nm
	return done + (" Home together, or go on?" if String(tr.get("k", "")) in NO_STAY and not _can_stay(world, defs, g) else " Home together, stay on, or go on?")


static func _got(defs, got, none: String) -> String:
	if not got is Dictionary:
		return none
	var items: Dictionary = (got as Dictionary).duplicate()
	items.erase("hurt")
	if items.is_empty():
		return none
	return Lazy.l("res://sim/systems/trade.gd").items_words(defs, items)


static func lapse_words(_p: Dictionary) -> String:
	return "Leave it unanswered and the band heads home."
